'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { once } = require('node:events');
const http = require('node:http');
const { createServer } = require('../http');

const env = {
  APP_SECRET: 'synthetic-app', DEEPSEEK_API_KEY: 'synthetic-upstream',
  DEEPSEEK_MODEL: 'deepseek-fixture',
};
const auth = {
  'X-App-Secret': env.APP_SECRET, 'X-Install-Id': '550e8400-e29b-41d4-a716-446655440000',
  'Content-Type': 'application/json; charset=utf-8',
};
const translation = { task: 'translate', promptVersion: 'v1', input: { text: 'synthetic input' } };
const stream = {
  task: 'contextual_translate', stream: true,
  input: { targetPassage: 'An example.', style: 'literary', lang: 'fr' },
};
const model = data => JSON.stringify({ choices: [{ message: { content: JSON.stringify(data) } }] });
const sse = data => 'data: ' + JSON.stringify(data) + '\r\n\r\n';
const delta = content => sse({ choices: [{ delta: { content } }] });

async function listen(t, server) {
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => {
    server.closeAllConnections?.();
    server.close();
  });
  return 'http://127.0.0.1:' + server.address().port;
}

// Both HTTP hops are confined to loopback. No environment secrets or DNS.
async function fixture(t, respond, overrides = {}, options = {}) {
  const calls = [];
  const upstream = await listen(t, http.createServer(async (req, res) => {
    let data = '';
    req.setEncoding('utf8');
    for await (const part of req) data += part;
    const payload = JSON.parse(data);
    calls.push({ headers: req.headers, payload });
    if (respond) respond(res, payload);
    else res.end(model({ translation_zh: '测试' }));
  }));
  const proxy = await listen(t, createServer({
    ...options, env: { ...env, ...overrides },
    request(url, opts, callback) {
      assert.equal(url, 'https://api.deepseek.com/chat/completions');
      return http.request(upstream, { ...opts, agent: false }, callback);
    },
  }));
  function send({
    method = 'POST', path = '/v1/ai', body = translation,
    headers = {}, onData, chunked = false,
  } = {}) {
    return new Promise((resolve, reject) => {
      const req = http.request(proxy + path, {
        method, headers: { ...auth, ...headers }, agent: false,
      }, res => {
        res.setEncoding('utf8');
        let data = '';
        res.on('data', chunk => {
          data += chunk;
          if (onData) onData(chunk, res);
        });
        res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, data }));
        res.on('error', reject);
      });
      req.on('error', reject);
      req.setTimeout(2500, () => req.destroy(new Error('Test timeout')));
      const data = typeof body === 'string' ? body : JSON.stringify(body);
      if (method !== 'POST') return req.end();
      if (chunked) req.write(data.slice(0, 500));
      req.end(chunked ? data.slice(500) : data);
    });
  }
  return { send, calls };
}

test('health is local and fails closed for missing configuration or retired aliases', async t => {
  for (const missing of [
    { APP_SECRET: '' }, { DEEPSEEK_API_KEY: '' }, { DEEPSEEK_MODEL: '' },
    { DEEPSEEK_MODEL: 'deepseek-chat' }, { DEEPSEEK_MODEL: 'deepseek-reasoner' },
    { DEEPSEEK_API_KEY: env.APP_SECRET },
  ]) {
    const { send, calls } = await fixture(t, null, missing);
    const health = await send({ method: 'GET', path: '/healthz' });
    assert.equal(health.status, 503);
    assert.equal((await send()).status, 503);
    assert.equal(calls.length, 0);
  }
});

test('only the client token, never its stored SHA-256 digest, grants access', async t => {
  const hash = s => require('node:crypto').createHash('sha256').update(s).digest('hex');
  const digest = hash(env.APP_SECRET);
  const { send, calls } = await fixture(t, null, { APP_SECRET: '', APP_SECRET_SHA256: digest });
  assert.equal((await send()).status, 200);
  assert.equal((await send({ headers: { 'X-App-Secret': digest } })).status, 401);
  assert.equal(calls.length, 1);
  for (const overrides of [
    { APP_SECRET: '', APP_SECRET_SHA256: 'malformed' },
    { APP_SECRET: '', APP_SECRET_SHA256: hash(env.DEEPSEEK_API_KEY) },
    { APP_SECRET_SHA256: digest },
  ]) {
    const invalid = await fixture(t, null, overrides);
    assert.equal((await invalid.send()).status, 503);
    assert.equal(invalid.calls.length, 0);
  }
});

test('all six v2 JSON tasks use the configured model, server prompts and schema filtering', async t => {
  const cases = [
    ['sense', { word: 'book', sentence: 'Read a book.' }, { sense_zh: '书', pos: 'n.' }],
    ['paragraph_sense', { words: ['book'], paragraph: 'A book.' }, { book: '书' }],
    ['translate', translation.input, { translation_zh: '测试' }],
    ['ocr_cleanup', { text: 'Book' }, { text: 'Book' }],
    ['contextual_translate', stream.input, { translation_zh: '举例' }],
    ['passage_explain', stream.input, { core_meaning: '举例', role_in_context: '衔接', key_points: [] }],
  ];
  let output;
  const { send, calls } = await fixture(t, res => res.end(model(output)));
  const health = await send({ method: 'GET', path: '/healthz' });
  assert.deepEqual(JSON.parse(health.data), { ok: true, modelReady: true });
  assert.equal(calls.length, 0);
  for (const [task, input, expected] of cases) {
    output = { ...expected, ignored: false };
    const result = await send({ body: { task, input, promptVersion: 'v1' } });
    assert.equal(result.status, 200);
    assert.deepEqual(JSON.parse(result.data), expected);
    const { payload, headers } = calls.at(-1);
    assert.equal(payload.messages[0].role, 'system');
    assert.ok(payload.messages[0].content);
    assert.equal(payload.model, env.DEEPSEEK_MODEL);
    assert.deepEqual(payload.thinking, { type: 'disabled' });
    assert.equal(headers.authorization, 'Bearer ' + env.DEEPSEEK_API_KEY);
    assert.equal(headers['x-install-id'], undefined);
    assert.equal(headers['x-app-secret'], undefined);
  }
});

test('bad auth, malformed bodies, arbitrary messages, oversized and chunked input stay local', async t => {
  const { send, calls } = await fixture(t);
  for (const [expected, options] of [
    [404, { path: '/other' }], [405, { method: 'GET' }],
    [401, { headers: { 'X-App-Secret': 'wrong' } }],
    [400, { headers: { 'X-Install-Id': 'invalid' } }],
    [415, { headers: { 'Content-Type': 'text/plain' } }],
    [400, { body: JSON.stringify(JSON.stringify(translation)) }],
    [400, { body: { ...stream, input: { ...stream.input, lang: 'en" other="' } } }],
    [400, { body: '{' }], [400, { body: { messages: [{}] } }],
    [400, { body: { ...translation, promptVersion: '../' } }],
    [400, { body: { ...translation, model: 'arbitrary' } }],
    [400, { body: { ...translation, stream: true } }],
    [400, { body: { ...translation, input: { text: 'a'.repeat(2001) } } }],
    [400, { body: { ...translation, input: { text: 'a', messages: [{}] } } }],
    [413, { body: 'a'.repeat(65537) }], [413, { body: 'a'.repeat(65537), chunked: true }],
  ]) {
    const result = await send(options);
    assert.equal(result.status, expected);
    assert.doesNotMatch(result.data, /synthetic/);
  }
  assert.equal(calls.length, 0);
});

test('SSE arrives before upstream ends, preserves split UTF-8, filters usage and emits DONE once', async t => {
  let finish;
  const first = '{"translation_zh":"例';
  const last = '子"}';
  const { send, calls } = await fixture(t, res => {
    res.write(':keep-alive\n\n');
    const bytes = Buffer.from(delta(first));
    const split = bytes.indexOf(Buffer.from('例')) + 1;
    res.write(bytes.subarray(0, split));
    setImmediate(() => res.write(bytes.subarray(split)));
    finish = () => res.end(delta(last) + sse({ usage: {
      prompt_cache_hit_tokens: 7, details: 'private', prompt_tokens: 20,
    } }) + 'data: [DONE]\n\n');
  });
  let firstSeen = '';
  const result = await send({ body: stream, onData(chunk) {
    if (!firstSeen) {
      firstSeen = chunk;
      finish();
    }
  } });
  assert.equal(result.status, 200);
  assert.match(result.headers['content-type'], /^text\/event-stream/);
  assert.equal(result.headers['x-accel-buffering'], 'no');
  assert.equal(calls[0].payload.stream_options.include_usage, true);
  assert.match(calls[0].payload.messages[1].content, /<target_passage style="literary" lang="fr">/);
  assert.match(firstSeen, /例/);
  const frames = result.data.trim().split('\n\n');
  assert.equal(frames.pop(), 'data: [DONE]');
  assert.deepEqual(frames.map(line => JSON.parse(line.slice(6))), [
    { delta: first }, { delta: last }, { usage: { prompt_tokens: 20, prompt_cache_hit_tokens: 7 } },
  ]);
});

test('provider errors, invalid JSON, oversized responses and broken SSE stay private', async t => {
  let mode = 'status';
  const { send } = await fixture(t, res => {
    if (mode === 'status') res.statusCode = 403;
    if (mode === 'big') return res.end('x'.repeat(512 * 1024 + 1));
    if (mode === 'sse') return res.end(sse({ error: 'synthetic-upstream' }));
    res.end('synthetic-upstream synthetic input');
  });
  for (mode of ['status', 'bad JSON', 'big', 'sse']) {
    const reply = await send({ body: mode === 'sse' ? stream : translation });
    assert.equal(reply.status, 502);
    assert.doesNotMatch(reply.data, /synthetic/);
    assert.ok(reply.data.length < 128);
  }
});

test('IP and device limits are independent, X-Forwarded-For cannot bypass them, UTC rollover resets', async t => {
  let date = new Date('2026-01-01T23:59:59Z');
  const { send, calls } = await fixture(t, null, { RATE_LIMIT_PER_DAY: 1 }, { now: () => date });
  assert.equal((await send()).status, 200);
  assert.equal((await send({ headers: { 'X-Real-IP': '192.0.2.1' } })).status, 429);
  assert.equal((await send({ headers: {
    'X-Install-Id': '550e8400-e29b-41d4-a716-446655440001',
    'X-Forwarded-For': '192.0.2.2',
  } })).status, 429);
  date = new Date('2026-01-02T00:00:00Z');
  assert.equal((await send()).status, 200);
  assert.equal(calls.length, 2);
});

test('global and minute caps reject excess traffic', async t => {
  for (const [settings, status] of [[{ GLOBAL_DAILY_CAP: 1 }, 503], [{ RATE_LIMIT_PER_MINUTE: 1 }, 429]]) {
    const { send, calls } = await fixture(t, null, settings);
    const results = await Promise.all([send(), send()]);
    assert.deepEqual(results.map(r => r.status).sort(), [200, status]);
    assert.equal(calls.length, 1);
  }
});

test('concurrency gate and deadline cancel the upstream request and release the slot', { timeout: 4000 }, async t => {
  let signal, closed;
  const started = new Promise(resolve => { signal = resolve; });
  const ended = new Promise(resolve => { closed = resolve; });
  let first = true;
  const { send, calls } = await fixture(t, res => {
    if (!first) return res.end(model({ translation_zh: '测试' }));
    first = false;
    res.on('close', closed);
    signal();
  }, { MAX_CONCURRENCY: 1 }, { jsonTimeoutMs: 160 });
  const pending = send();
  await started;
  assert.equal((await send()).status, 503);
  assert.equal((await pending).status, 504);
  await ended;
  assert.equal((await send()).status, 200);
  assert.equal(calls.length, 2);
});

test('an interrupted reader cancels an active stream upstream', { timeout: 4000 }, async t => {
  let closed;
  const ended = new Promise(resolve => { closed = resolve; });
  const { send } = await fixture(t, res => {
    res.once('close', closed);
    res.write(delta('{"translation_zh":"'));
  });
  await assert.rejects(send({ body: stream, onData(_, res) {
    res.destroy(new Error('Reader closed'));
  } }), /Reader closed/);
  await ended;
});

test('truncated or malformed streamed output never gets a success marker', { timeout: 4000 }, async t => {
  for (const tail of ['', 'data: [DONE]\n\n']) {
    let finish;
    const { send } = await fixture(t, res => {
      finish = () => res.end(tail);
      res.write(delta('{"translation_zh":"'));
    });
    let accumulated = '';
    await assert.rejects(send({ body: stream, onData(chunk) {
      accumulated += chunk;
      finish();
    } }), /aborted|reset/);
    assert.match(accumulated, /translation_zh/);
    assert.doesNotMatch(accumulated, /DONE/);
  }
});

test('completion budget follows actual input and incomplete JSON is not accepted', async t => {
  let incomplete = false;
  const { calls, send } = await fixture(t, res => {
    const choice = { finish_reason: incomplete ? 'length' : 'stop',
      message: { content: JSON.stringify({ text: 'clean', translation_zh: '译文' }) } };
    res.end(JSON.stringify({ choices: [choice] }));
  });
  for (const [task, length] of [['translate', 5], ['translate', 2000], ['ocr_cleanup', 6000]]) {
    assert.equal((await send({body: { task, input: { text: 'a'.repeat(length) } }})).status, 200);
  }
  assert.deepEqual(calls.map(c => c.payload.max_tokens), [800, 3128, 8192]);
  incomplete = true;
  assert.equal((await send()).status, 502);
});

test('a complete validated SSE does not wait for the model socket to close', { timeout: 4000 }, async t => {
  const { send } = await fixture(t, res => {
    res.writeHead(200, { 'Content-Type': 'text/event-stream' });
    res.write(delta('{"translation_zh":"实验"}') + 'data: [DONE]\n\n');
  });
  const result = await send({body:stream});
  assert.equal(result.status,200);
  assert.equal(result.data.split('[DONE]').length,2);
});
