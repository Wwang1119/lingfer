const test = require('node:test');
const assert = require('node:assert/strict');
const { createHandler, createMemoryCounterStore } = require('../index');

const UUID_1 = '550e8400-e29b-41d4-a716-446655440000';
const env = { APP_SECRET: 'secret-1', DEEPSEEK_API_KEY: 'key-1' };

const req = (body, headers = {}) => ({
  httpMethod: 'POST',
  headers: { 'X-App-Secret': env.APP_SECRET, 'X-Install-Id': UUID_1, ...headers },
  body: JSON.stringify(body),
});

test('validates v2 tasks and rejects unknown tasks or malformed model outputs', async () => {
  const handler = createHandler({
    env,
    counterStore: createMemoryCounterStore(),
    provider: async (payload) => {
      assert.equal(payload.model, 'deepseek-chat');
      assert.deepEqual(payload.response_format, { type: 'json_object' });
      return {
        statusCode: 200,
        body: JSON.stringify({
          choices: [{ message: { content: JSON.stringify({ sense_zh: '着手解决', pos: 'v.' }) } }],
        }),
      };
    },
  });

  const okRes = await handler(req({ task: 'sense', promptVersion: 'v1', input: { word: 'address', sentence: 'Address the issue.' } }));
  assert.equal(okRes.statusCode, 200);
  assert.deepEqual(JSON.parse(okRes.body), { sense_zh: '着手解决', pos: 'v.' });

  const badTask = await handler(req({ task: 'chat', promptVersion: 'v1', input: {} }));
  assert.equal(badTask.statusCode, 400);

  const badJsonHandler = createHandler({
    env,
    counterStore: createMemoryCounterStore(),
    provider: async () => ({
      statusCode: 200,
      body: JSON.stringify({ choices: [{ message: { content: 'not-json' } }] }),
    }),
  });
  const badOut = await badJsonHandler(req({ task: 'translate', promptVersion: 'v1', input: { text: 'Hello world.' } }));
  assert.equal(badOut.statusCode, 502);

  const paraHandler = createHandler({
    env,
    counterStore: createMemoryCounterStore(),
    provider: async () => ({
      statusCode: 200,
      body: JSON.stringify({
        choices: [{ message: { content: JSON.stringify({ illuminate: '阐明', discipline: '学科领域分支' }) } }],
      }),
    }),
  });
  const paraRes = await paraHandler(req({
    task: 'paragraph_sense',
    promptVersion: 'v1',
    input: {
      paragraph: 'Hypotheses illuminate contemporary disciplines.',
      words: ['illuminate', 'discipline'],
    },
  }));
  assert.equal(paraRes.statusCode, 200);
  assert.deepEqual(JSON.parse(paraRes.body), {
    illuminate: '阐明',
    discipline: '学科领域分',
  });
});
