'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { createCompatHandler } = require('../scf_compat');

const contract = JSON.parse(
  fs.readFileSync(path.join(__dirname, 'ai1_contract_cases.json'), 'utf8'),
);

const env = {
  APP_SECRET: 'compat-secret',
  DEEPSEEK_API_KEY: 'upstream-key',
  DEEPSEEK_MODEL: 'deepseek-flash',
};

test('AI1 compat handler serves both v2 river/loan bank sense tasks and legacy v1.2.9 messages without X-Install-Id', async () => {
  const upstreamPayloads = [];
  const handler = createCompatHandler({
    env,
    provider: async (payload) => {
      upstreamPayloads.push(payload);
      const userContent = payload.messages[1].content;
      if (userContent.includes('river bank')) {
        return {
          statusCode: 200,
          body: JSON.stringify({
            choices: [{ message: { content: JSON.stringify(contract.bank_polysemy[0].response) } }],
          }),
        };
      }
      if (userContent.includes('bank loan')) {
        return {
          statusCode: 200,
          body: JSON.stringify({
            choices: [{ message: { content: JSON.stringify(contract.bank_polysemy[1].response) } }],
          }),
        };
      }
      return {
        statusCode: 200,
        body: JSON.stringify({
          choices: [{ message: { content: '旧版客户端讲解：他们坐在河岸边。' } }],
        }),
      };
    },
  });

  // 1. v2 client polysemy requests (`river bank` vs `bank loan`)
  for (const item of contract.bank_polysemy) {
    const res = await handler({
      httpMethod: 'POST',
      headers: {
        'X-App-Secret': env.APP_SECRET,
        'X-Install-Id': '550e8400-e29b-41d4-a716-446655440000',
      },
      body: JSON.stringify(item.request),
    });
    assert.equal(res.statusCode, 200);
    assert.deepEqual(JSON.parse(res.body), item.response);
  }

  // 2. Legacy 1.2.9 client request (`model + messages`, NO `X-Install-Id`)
  const legacyRes = await handler({
    httpMethod: 'POST',
    headers: { 'X-App-Secret': env.APP_SECRET },
    body: JSON.stringify({
      model: 'deepseek-chat',
      temperature: 0.2,
      messages: [
        { role: 'system', content: '你是语渡的多语言阅读助手。' },
        { role: 'user', content: '原文：They sat on the river bank.' },
      ],
    }),
  });
  assert.equal(legacyRes.statusCode, 200);
  const legacyDecoded = JSON.parse(legacyRes.body);
  assert.match(legacyDecoded.choices[0].message.content, /河岸/);
  assert.equal(upstreamPayloads.length, 3);
  assert.equal(upstreamPayloads[2].model, 'deepseek-flash');
});
