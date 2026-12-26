'use strict';

// Exercise AiClient, real HTTP, server/proxy and a synthetic upstream.
// Only the two ephemeral loopback ports below can receive requests.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const { once } = require('node:events');
const { spawn } = require('node:child_process');
const { createServer } = require('../../server/proxy/http');
const contract = require('../../server/proxy/test/ai1_contract_cases.json');
const prompts = new Map();
for (const task of ['sense', 'translate', 'paragraph_sense', 'ocr_cleanup', 'contextual_translate', 'passage_explain']) {
  prompts.set(fs.readFileSync(path.join(__dirname, '../../server/proxy/prompts', task + '.v1.txt'), 'utf8').trim(), task);
}
const seen = [];
const env = {
  APP_SECRET: 'loopback-only', DEEPSEEK_API_KEY: 'synthetic-model',
  DEEPSEEK_MODEL: 'deepseek-fixture',
};
const model = http.createServer(async (req, res) => {
  try {
    let data = '';
    req.setEncoding('utf8');
    for await (const part of req) data += part;
    const payload = JSON.parse(data);
    assert.equal(payload.model, env.DEEPSEEK_MODEL);
    assert.equal(req.headers.authorization, 'Bearer ' + env.DEEPSEEK_API_KEY);
    assert.equal(req.headers['x-app-secret'], undefined);
    assert.equal(req.headers['x-install-id'], undefined);
    assert.ok(!data.includes('never-send-this-book-id'));
    const task = prompts.get(payload.messages[0].content);
    assert.ok(task);
    seen.push(task);
    const input = payload.messages[1].content;
    const fixture = contract.river_bank_comprehension;
    if (payload.stream) {
      const lines = fixture[task + '_sse'];
      res.writeHead(200, { 'Content-Type': 'text/event-stream' });
      for (const line of lines) {
        if (line.includes('[DONE]')) { res.end('data: [DONE]\n\n'); return; }
        const frame = JSON.parse(line.slice(5));
        const message = frame.delta ? { choices: [{delta: {content:frame.delta}}] } : frame;
        res.write('data: ' + JSON.stringify(message) + '\n\n');
        await new Promise(resolve => setTimeout(resolve, 10));
      }
      return;
    }
    const decoded = JSON.parse(input);
    let value;
    if (task === 'sense') {
      value = contract.bank_polysemy.find(c => c.request.input.sentence === decoded.sentence).response;
    } else if (task === 'paragraph_sense') {
      value = {bank:'河岸'};
    } else if (task === 'translate') {
      value = {translation_zh:fixture.expected_translation_zh};
    } else {
      assert.equal(task, 'ocr_cleanup');
      value = {text:decoded.text.replace('-\n', '')};
    }
    res.end(JSON.stringify({choices:[{finish_reason:'stop',message:{content:JSON.stringify(value)}}]}));
  } catch (error) {
    process.exitCode = 1;
    console.error(error.name, 'Unexpected fixture input');
    res.writeHead(500);
    res.end();
  }
});
const listen = async server => {
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  return 'http://127.0.0.1:' + server.address().port;
};
async function main() {
  const upstream = await listen(model);
  const proxy = createServer({env, request: (_, options, callback) =>
    http.request(upstream, {...options, agent:false}, callback)});
  try {
    await listen(proxy);
    const proc = spawn('flutter', [
      'test', '--no-pub', '--reporter', 'expanded',
      '--dart-define=LOOPBACK_PORT=' + proxy.address().port,
      '--dart-define=DEEPSEEK_PROXY_URL=http://127.0.0.1:' + proxy.address().port + '/v1/ai',
      '--dart-define=APP_SECRET=loopback-only',
      'tool/ai_contract/loopback_test.dart',
    ], {cwd:path.resolve(__dirname,'../..'),stdio:'inherit',timeout:120000});
    const [code] = await once(proc, 'exit');
    assert.equal(code,0);
    assert.deepEqual(seen, ['sense','sense','paragraph_sense','translate','ocr_cleanup','contextual_translate','passage_explain']);
    console.log('Loopback OK. Six tasks, seven upstream calls, cache replay made no new requests.');
  } finally {
    for (const server of [proxy, model]) {
      server.closeAllConnections();
      server.close();
    }
  }
}
main().catch(error=>{ console.error(error); process.exitCode=1; });
