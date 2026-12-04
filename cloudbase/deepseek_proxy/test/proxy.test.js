const test = require('node:test');
const assert = require('node:assert/strict');
const { createHandler, createMemoryCounterStore } = require('../index');

const VALID_UUID_1 = '550e8400-e29b-41d4-a716-446655440000';
const VALID_UUID_2 = '6ba7b810-9dad-41d1-80b4-00c04fd430c8';
const baseEnv = {
  APP_SECRET: 'test-only-client-secret',
  DEEPSEEK_API_KEY: 'test-only-provider-key',
};

const makeEvent = (body, extraHeaders = {}) => ({
  httpMethod: 'POST',
  headers: {
    'X-App-Secret': baseEnv.APP_SECRET,
    'X-Install-Id': VALID_UUID_1,
    'X-Forwarded-For': '198.51.100.10',
    ...extraHeaders,
  },
  body: JSON.stringify(body),
});

test('health probes report configuration without calling the model or exposing credentials', async () => {
  const handler = createHandler({
    env: baseEnv,
    counterStore: createMemoryCounterStore(),
    provider: () => {
      throw new Error('must not call model');
    },
  });
  const response = await handler({ httpMethod: 'GET' });
  assert.equal(response.statusCode, 200);
  assert.deepEqual(JSON.parse(response.body), {
    ok: true,
    service: 'lingfer-reading-proxy',
    version: 2,
    modelReady: true,
  });
  assert.ok(!response.body.includes(baseEnv.DEEPSEEK_API_KEY));
  assert.equal(
    JSON.parse(
      (await createHandler({ env: {}, counterStore: createMemoryCounterStore() })({ httpMethod: 'GET' })).body,
    ).modelReady,
    false,
  );
});

test('unauthorized, missing X-Install-Id, and invalid reading requests never reach the provider', async () => {
  let calls = 0;
  const handler = createHandler({
    env: baseEnv,
    counterStore: createMemoryCounterStore(),
    provider: async () => {
      calls++;
    },
  });
  assert.equal((await handler({ ...makeEvent({ messages: [{ role: 'user', content: 'hi' }] }), headers: {} })).statusCode, 401);
  assert.equal((await handler(makeEvent({ messages: [{ role: 'user', content: 'hi' }] }, { 'X-Install-Id': '' }))).statusCode, 400);
  assert.equal((await handler(makeEvent({ messages: [{ role: 'user', content: 'hi' }] }, { 'X-Install-Id': 'not-a-uuid' }))).statusCode, 400);
  assert.equal((await handler(makeEvent({ messages: [] }))).statusCode, 400);
  assert.equal((await handler(makeEvent({ messages: [{ role: 'user', content: 'x'.repeat(25000) }] }))).statusCode, 400);
  assert.equal(calls, 0);
});

test('forces deepseek-chat model and caps max_tokens to 800', async () => {
  let received;
  const handler = createHandler({
    env: { ...baseEnv, DEEPSEEK_MODEL: 'deepseek-reasoner' },
    counterStore: createMemoryCounterStore(),
    provider: async (payload, key) => {
      received = payload;
      assert.equal(key, baseEnv.DEEPSEEK_API_KEY);
      return { statusCode: 200, body: JSON.stringify({ choices: [{ message: { content: '维护；保持' } }] }) };
    },
  });
  const response = await handler(
    makeEvent({
      model: 'untrusted-client-model',
      messages: [{ role: 'user', content: 'Explain maintain' }],
      temperature: 99,
      max_tokens: 99999,
    }),
  );
  assert.equal(response.statusCode, 200);
  assert.equal(received.model, 'deepseek-chat');
  assert.equal(received.temperature, 1);
  assert.equal(received.max_tokens, 800);
  assert.equal(JSON.parse(response.body).choices[0].message.content, '维护；保持');
});

test('enforces RATE_LIMIT_PER_DAY (429) and GLOBAL_DAILY_CAP (503)', async () => {
  const handler = createHandler({
    env: { ...baseEnv, RATE_LIMIT_PER_DAY: '2', GLOBAL_DAILY_CAP: '3' },
    counterStore: createMemoryCounterStore(),
    provider: async () => ({ statusCode: 200, body: '{"ok":true}' }),
  });

  // Device 1: 2 allowed, 3rd hits 429
  assert.equal((await handler(makeEvent({ messages: [{ role: 'user', content: '1' }] }))).statusCode, 200);
  assert.equal((await handler(makeEvent({ messages: [{ role: 'user', content: '2' }] }))).statusCode, 200);
  assert.equal((await handler(makeEvent({ messages: [{ role: 'user', content: '3' }] }))).statusCode, 429);

  // Device 2 on different IP: 1 allowed (global=3), next hits 503 global cap
  assert.equal(
    (await handler(
      makeEvent(
        { messages: [{ role: 'user', content: '4' }] },
        { 'X-Install-Id': VALID_UUID_2, 'X-Forwarded-For': '203.0.113.55' },
      ),
    )).statusCode,
    200,
  );
  assert.equal(
    (await handler(
      makeEvent(
        { messages: [{ role: 'user', content: '5' }] },
        { 'X-Install-Id': VALID_UUID_2, 'X-Forwarded-For': '203.0.113.55' },
      ),
    )).statusCode,
    503,
  );
});

test('provider failures return a recoverable 502 without private exception details', async () => {
  const handler = createHandler({
    env: baseEnv,
    counterStore: createMemoryCounterStore(),
    provider: async () => {
      throw new Error('private-key-and-screen-content');
    },
  });
  const response = await handler(makeEvent({ messages: [{ role: 'user', content: 'hello' }] }));
  assert.equal(response.statusCode, 502);
  assert.ok(!response.body.includes('private-key'));
});
