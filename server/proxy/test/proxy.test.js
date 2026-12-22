const test = require('node:test');
const assert = require('node:assert/strict');
const { createHandler, createMemoryCounterStore, buildTaskUserContent } = require('../index');

const UUID_1 = '550e8400-e29b-41d4-a716-446655440000';
const env = { APP_SECRET: 'secret-1', DEEPSEEK_API_KEY: 'key-1', DEEPSEEK_MODEL: 'deepseek-local-test' };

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
      assert.equal(payload.model, env.DEEPSEEK_MODEL);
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

test('Stage G3: validates contextual_translate, passage_explain, byte-identical prefix, and SSE stream', async () => {
  const sharedL1 = 'Attention Is All You Need.\nWe propose the Transformer based solely on attention mechanisms.';
  const sharedL2 = '3.2 Multi-Head Attention';

  const userMsg1 = buildTaskUserContent('passage_explain', {
    bookPrefix: sharedL1,
    chapterPath: sharedL2,
    surroundingContext: 'Prev para 1.',
    targetPassage: 'Target 1.',
    style: 'academic',
  });
  const userMsg2 = buildTaskUserContent('passage_explain', {
    bookPrefix: sharedL1,
    chapterPath: sharedL2,
    surroundingContext: 'Prev para 2.',
    targetPassage: 'Target 2.',
    style: 'academic',
  });
  const expectedPrefix = `<document_context>\n<book_overview>\n${sharedL1}\n</book_overview>\n<chapter_path>${sharedL2}</chapter_path>`;
  assert.ok(userMsg1.startsWith(expectedPrefix));
  assert.ok(userMsg2.startsWith(expectedPrefix));

  // Non-streaming JSON mode for passage_explain (empty key_points preserved cleanly)
  const explainHandler = createHandler({
    env,
    counterStore: createMemoryCounterStore(),
    provider: async (payload) => {
      assert.ok(payload.messages[1].content.includes('<target_passage style="academic">'));
      return {
        statusCode: 200,
        body: JSON.stringify({
          choices: [{
            message: {
              content: JSON.stringify({
                core_meaning: '将延迟反常归因于 KV 缓存带宽饱和。',
                role_in_context: '承接前文实验对比，结合图 3 给出核心机理解释。',
                key_points: [
                  {
                    span: 'this discrepancy',
                    explanation: '指前文编码器降低方差与解码器束搜索放大延迟之间的反差',
                  },
                ],
              }),
            },
          }],
        }),
      };
    },
  });

  const explainRes = await explainHandler(req({
    task: 'passage_explain',
    promptVersion: 'v1',
    input: {
      bookPrefix: sharedL1,
      chapterPath: sharedL2,
      targetPassage: 'We attribute this discrepancy to KV-cache bandwidth saturation.',
      style: 'academic',
    },
  }));
  assert.equal(explainRes.statusCode, 200);
  const parsedExplain = JSON.parse(explainRes.body);
  assert.equal(parsedExplain.key_points.length, 1);
  assert.equal(parsedExplain.key_points[0].span, 'this discrepancy');

  // SSE streaming mode (`stream: true`)
  const liveChunks = [];
  const sseHandler = createHandler({
    env,
    counterStore: createMemoryCounterStore(),
    streamProvider: async (_payload, _apiKey, onChunk) => {
      const f1 = 'data: {"delta":"{\\"translation_zh\\":\\"多头注意力 (multi-head attention)"}\n\n';
      const f2 = 'data: {"delta":" 允许模型联合关注不同子空间。\\"}"}\n\n';
      const f3 = 'data: {"usage":{"prompt_tokens":480,"prompt_cache_hit_tokens":384,"completion_tokens":28}}\n\n';
      const f4 = 'data: [DONE]\n\n';
      [f1, f2, f3, f4].forEach((f) => onChunk && onChunk(f));
      return { statusCode: 200, body: f1 + f2 + f3 + f4 };
    },
  });

  const sseRes = await sseHandler(
    req({
      task: 'contextual_translate',
      promptVersion: 'v1',
      stream: true,
      input: {
        bookPrefix: sharedL1,
        chapterPath: sharedL2,
        targetPassage: 'Multi-head attention allows the model to jointly attend.',
        style: 'academic',
      },
    }),
    { onChunk: (c) => liveChunks.push(c) },
  );
  assert.equal(sseRes.statusCode, 200);
  assert.ok(sseRes.headers['Content-Type'].startsWith('text/event-stream'));
  assert.equal(liveChunks.length, 4);
  assert.ok(sseRes.body.includes('prompt_cache_hit_tokens'));
});
