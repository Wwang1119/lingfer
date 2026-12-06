/**
 * Lingfer v2 CloudBase DeepSeek Proxy (`T0.2` + `T3.1`).
 *
 * - Enforces `X-App-Secret`, `X-Install-Id` UUID, per-device/IP daily limit,
 *   and global daily budget cap.
 * - Supports v2 structured `{task, promptVersion, input}` tasks (`sense`,
 *   `translate`, `ocr_cleanup`) with server-side prompts and JSON schema
 *   validation, while preserving v1 `{messages}` compatibility.
 */

'use strict';

const fs = require('node:fs');
const path = require('node:path');
const https = require('node:https');
const crypto = require('node:crypto');

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const ALLOWED_TASKS = new Set(['sense', 'paragraph_sense', 'translate', 'ocr_cleanup']);

function loadPrompt(task, version = 'v1') {
  const safeVersion = /^[a-z0-9_.-]+$/i.test(version) ? version : 'v1';
  const promptPath = path.join(__dirname, 'prompts', `${task}.${safeVersion}.txt`);
  return fs.readFileSync(promptPath, 'utf8').trim();
}

function headerValue(headers, key) {
  if (!headers) return '';
  const lower = key.toLowerCase();
  for (const k of Object.keys(headers)) {
    if (k.toLowerCase() === lower) return String(headers[k] ?? '');
  }
  return '';
}

function extractClientIp(event, headers) {
  const xff = headerValue(headers, 'x-forwarded-for');
  if (xff && xff.split(',')[0].trim()) return xff.split(',')[0].trim();
  const realIp = headerValue(headers, 'x-real-ip').trim();
  if (realIp) return realIp;
  return (event && event.requestContext && event.requestContext.sourceIp) || 'unknown';
}

function parseJsonBody(event) {
  const raw = event && (event.body ?? event.data);
  if (raw == null) return null;
  if (typeof raw === 'object') return raw;
  if (typeof raw !== 'string') return null;
  try {
    return JSON.parse(raw);
  } catch (_) {
    return null;
  }
}

function createMemoryCounterStore() {
  const counts = new Map();
  return {
    async get(key) {
      return counts.get(key) || 0;
    },
    async increment(key) {
      const next = (counts.get(key) || 0) + 1;
      counts.set(key, next);
      return next;
    },
  };
}

function validateTaskInput(task, input) {
  if (!input || typeof input !== 'object') return false;
  if (task === 'sense') {
    return typeof input.word === 'string'
      && input.word.trim().length > 0
      && input.word.length <= 80
      && typeof input.sentence === 'string'
      && input.sentence.trim().length > 0
      && input.sentence.length <= 1200;
  }
  if (task === 'paragraph_sense') {
    return typeof input.paragraph === 'string'
      && input.paragraph.trim().length > 0
      && input.paragraph.length <= 2400
      && Array.isArray(input.words)
      && input.words.length >= 1
      && input.words.length <= 8
      && input.words.every((w) => typeof w === 'string' && w.trim().length > 0 && w.length <= 64);
  }
  if (task === 'translate') {
    return typeof input.text === 'string'
      && input.text.trim().length > 0
      && input.text.length <= 2000;
  }
  if (task === 'ocr_cleanup') {
    return typeof input.text === 'string'
      && input.text.trim().length > 0
      && input.text.length <= 6000;
  }
  return false;
}

function validateAndExtractModelJson(task, rawUpstreamBody) {
  let parsedUpstream;
  try {
    parsedUpstream = JSON.parse(rawUpstreamBody);
  } catch (_) {
    return null;
  }
  const content = parsedUpstream
    && parsedUpstream.choices
    && parsedUpstream.choices[0]
    && parsedUpstream.choices[0].message
    && parsedUpstream.choices[0].message.content;
  if (typeof content !== 'string') return null;

  let obj;
  try {
    obj = JSON.parse(content);
  } catch (_) {
    return null;
  }
  if (!obj || typeof obj !== 'object') return null;

  if (task === 'sense') {
    if (typeof obj.sense_zh !== 'string' || !obj.sense_zh.trim() || [...obj.sense_zh.trim()].length > 20) {
      return null;
    }
    if (typeof obj.pos !== 'string' || obj.pos.length > 24) return null;
    const out = { sense_zh: obj.sense_zh.trim(), pos: obj.pos.trim() };
    if (typeof obj.note === 'string' && obj.note.trim()) {
      out.note = [...obj.note.trim()].slice(0, 25).join('');
    }
    return out;
  }

  if (task === 'paragraph_sense') {
    const mapCandidate = (obj.senses && typeof obj.senses === 'object' && !Array.isArray(obj.senses))
      ? obj.senses
      : obj;
    const cleaned = {};
    let count = 0;
    for (const [k, v] of Object.entries(mapCandidate)) {
      if (typeof v !== 'string' || !v.trim()) continue;
      const trimmed = [...v.trim()].slice(0, 5).join('');
      if (trimmed) {
        cleaned[k.toLowerCase().trim()] = trimmed;
        count += 1;
      }
    }
    return count > 0 ? cleaned : null;
  }

  if (task === 'translate') {
    if (typeof obj.translation_zh !== 'string' || !obj.translation_zh.trim() || obj.translation_zh.length > 6000) {
      return null;
    }
    return { translation_zh: obj.translation_zh.trim() };
  }

  if (task === 'ocr_cleanup') {
    if (typeof obj.text !== 'string' || !obj.text.trim() || obj.text.length > 10000) {
      return null;
    }
    return { text: obj.text.trim() };
  }

  return null;
}

function deepSeekRequest(bodyObj, apiKey) {
  return new Promise((resolve, reject) => {
    const postData = JSON.stringify(bodyObj ?? {});
    const req = https.request(
      'https://api.deepseek.com/chat/completions',
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${apiKey}`,
          'Content-Length': Buffer.byteLength(postData),
        },
        timeout: 25_000,
      },
      (res) => {
        let data = '';
        res.setEncoding('utf8');
        res.on('data', (chunk) => (data += chunk));
        res.on('end', () => resolve({ statusCode: res.statusCode || 500, body: data }));
      },
    );
    req.on('timeout', () => req.destroy(new Error('Upstream timeout')));
    req.on('error', reject);
    req.write(postData);
    req.end();
  });
}

function createHandler({
  env = process.env,
  provider = deepSeekRequest,
  counterStore = null,
  now = () => new Date(),
} = {}) {
  const store = counterStore || createMemoryCounterStore();

  return async (event) => {
    const headers = (event && (event.headers || event.header)) || {};
    const method = String((event && (event.httpMethod || event.method)) || 'POST').toUpperCase();
    const corsHeaders = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type, X-App-Secret, X-Install-Id',
      'Access-Control-Allow-Methods': 'GET, HEAD, POST, OPTIONS',
      'Content-Type': 'application/json; charset=utf-8',
    };

    if (method === 'OPTIONS') return { statusCode: 204, headers: corsHeaders, body: '' };
    if (method === 'GET' || method === 'HEAD') {
      return {
        statusCode: 200,
        headers: corsHeaders,
        body: method === 'HEAD'
          ? ''
          : JSON.stringify({
              ok: true,
              service: 'lingfer-reading-proxy',
              version: 2,
              modelReady: Boolean(env.DEEPSEEK_API_KEY && env.APP_SECRET),
            }),
      };
    }
    if (method !== 'POST') {
      return { statusCode: 405, headers: corsHeaders, body: JSON.stringify({ error: 'Method not allowed' }) };
    }
    if (!env.DEEPSEEK_API_KEY) {
      return { statusCode: 500, headers: corsHeaders, body: JSON.stringify({ error: 'Missing DEEPSEEK_API_KEY' }) };
    }

    const provided = headerValue(headers, 'X-App-Secret');
    const expected = env.APP_SECRET || '';
    const secretOk = expected
      && provided
      && Buffer.byteLength(expected) === Buffer.byteLength(provided)
      && crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(provided));
    if (!secretOk) {
      return { statusCode: 401, headers: corsHeaders, body: JSON.stringify({ error: 'Unauthorized' }) };
    }

    const installId = headerValue(headers, 'X-Install-Id').trim();
    if (!installId || !UUID_REGEX.test(installId)) {
      return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid X-Install-Id' }) };
    }

    const bodyObj = parseJsonBody(event);
    if (!bodyObj || typeof bodyObj !== 'object') {
      return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid JSON body' }) };
    }

    const isV2Task = Object.prototype.hasOwnProperty.call(bodyObj, 'task');
    let systemPrompt = '';
    if (isV2Task) {
      if (!ALLOWED_TASKS.has(bodyObj.task) || !validateTaskInput(bodyObj.task, bodyObj.input)) {
        return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid task or input' }) };
      }
      try {
        systemPrompt = loadPrompt(bodyObj.task, bodyObj.promptVersion || 'v1');
      } catch (_) {
        return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Unsupported promptVersion' }) };
      }
    } else if (
      !Array.isArray(bodyObj.messages)
      || bodyObj.messages.length === 0
      || bodyObj.messages.length > 12
      || JSON.stringify(bodyObj).length > 24000
    ) {
      return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid legacy messages' }) };
    }

    // Rate limiting (`T0.2`)
    const rateLimit = Math.max(1, Number(env.RATE_LIMIT_PER_DAY) || 300);
    const globalCap = Math.max(1, Number(env.GLOBAL_DAILY_CAP) || 5000);
    const dateKey = now().toISOString().slice(0, 10);
    const ip = extractClientIp(event, headers);
    const globalKey = `${dateKey}:global`;
    const installKey = `${dateKey}:install:${installId.toLowerCase()}`;
    const ipKey = `${dateKey}:ip:${ip}`;

    if ((await store.get(globalKey)) >= globalCap) {
      return { statusCode: 503, headers: corsHeaders, body: JSON.stringify({ error: 'Daily budget cap reached' }) };
    }
    if ((await store.get(installKey)) >= rateLimit || (await store.get(ipKey)) >= rateLimit) {
      return { statusCode: 429, headers: corsHeaders, body: JSON.stringify({ error: 'Rate limit exceeded' }) };
    }
    if ((await store.increment(globalKey)) > globalCap) {
      return { statusCode: 503, headers: corsHeaders, body: JSON.stringify({ error: 'Daily budget cap reached' }) };
    }
    const [nextInstall, nextIp] = await Promise.all([store.increment(installKey), store.increment(ipKey)]);
    if (nextInstall > rateLimit || nextIp > rateLimit) {
      return { statusCode: 429, headers: corsHeaders, body: JSON.stringify({ error: 'Rate limit exceeded' }) };
    }

    try {
      const payload = isV2Task
        ? {
            model: 'deepseek-chat',
            messages: [
              { role: 'system', content: systemPrompt },
              { role: 'user', content: JSON.stringify(bodyObj.input) },
            ],
            response_format: { type: 'json_object' },
            temperature: 0.2,
            max_tokens: 800,
          }
        : {
            model: 'deepseek-chat',
            messages: bodyObj.messages,
            temperature: 0.2,
            max_tokens: Math.max(1, Math.min(800, Number(bodyObj.max_tokens) || 800)),
          };

      const upstream = await provider(payload, env.DEEPSEEK_API_KEY);
      if (upstream.statusCode < 200 || upstream.statusCode >= 300) {
        return { statusCode: 502, headers: corsHeaders, body: JSON.stringify({ error: 'Upstream failure' }) };
      }

      if (!isV2Task) {
        return { statusCode: upstream.statusCode, headers: corsHeaders, body: upstream.body };
      }

      const validated = validateAndExtractModelJson(bodyObj.task, upstream.body);
      if (!validated) {
        return { statusCode: 502, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid model JSON output' }) };
      }
      return { statusCode: 200, headers: corsHeaders, body: JSON.stringify(validated) };
    } catch (_) {
      return { statusCode: 502, headers: corsHeaders, body: JSON.stringify({ error: 'AI service unavailable' }) };
    }
  };
}

exports.createHandler = createHandler;
exports.createMemoryCounterStore = createMemoryCounterStore;
exports.main_handler = createHandler();
