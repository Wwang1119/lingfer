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
const ALLOWED_TASKS = new Set([
  'sense',
  'paragraph_sense',
  'translate',
  'ocr_cleanup',
  'contextual_translate',
  'passage_explain',
]);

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
  if (task === 'contextual_translate' || task === 'passage_explain') {
    if (typeof input.targetPassage !== 'string'
      || input.targetPassage.trim().length === 0
      || input.targetPassage.length > 3600) {
      return false;
    }
    const optStr = (v, max) => v == null || (typeof v === 'string' && v.length <= max);
    const validStyle = input.style == null || input.style === 'academic' || input.style === 'literary';
    return validStyle
      && optStr(input.bookPrefix, 2600)
      && optStr(input.chapterPath, 400)
      && optStr(input.figureCaptions, 1000)
      && optStr(input.termDefinitions, 1000)
      && optStr(input.surroundingContext, 2600);
  }
  return false;
}

function buildTaskUserContent(task, input) {
  if (task !== 'contextual_translate' && task !== 'passage_explain') {
    return JSON.stringify(input);
  }
  const style = input.style === 'literary' ? 'literary' : 'academic';
  const parts = [
    '<document_context>',
    `<book_overview>\n${input.bookPrefix || ''}\n</book_overview>`,
    `<chapter_path>${input.chapterPath || ''}</chapter_path>`,
  ];
  if (input.figureCaptions && input.figureCaptions.trim()) {
    parts.push(`<figure_captions>\n${input.figureCaptions.trim()}\n</figure_captions>`);
  }
  if (input.termDefinitions && input.termDefinitions.trim()) {
    parts.push(`<term_definitions>\n${input.termDefinitions.trim()}\n</term_definitions>`);
  }
  if (input.surroundingContext && input.surroundingContext.trim()) {
    parts.push(`<surrounding_paragraphs>\n${input.surroundingContext.trim()}\n</surrounding_paragraphs>`);
  }
  parts.push('</document_context>', '', `<target_passage style="${style}">`, input.targetPassage.trim(), '</target_passage>');
  return parts.join('\n');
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

  if (task === 'contextual_translate') {
    if (typeof obj.translation_zh !== 'string' || !obj.translation_zh.trim() || obj.translation_zh.length > 8000) {
      return null;
    }
    return { translation_zh: obj.translation_zh.trim() };
  }

  if (task === 'passage_explain') {
    if (typeof obj.core_meaning !== 'string' || !obj.core_meaning.trim()) return null;
    if (typeof obj.role_in_context !== 'string' || !obj.role_in_context.trim()) return null;
    const core = [...obj.core_meaning.trim()].slice(0, 44).join('');
    const role = [...obj.role_in_context.trim()].slice(0, 56).join('');
    const rawPts = Array.isArray(obj.key_points) ? obj.key_points : [];
    const keyPoints = [];
    for (const item of rawPts) {
      if (!item || typeof item !== 'object') continue;
      const span = typeof item.span === 'string' ? item.span.trim() : '';
      const explanation = typeof item.explanation === 'string' ? item.explanation.trim() : '';
      if (!span || !explanation) continue;
      keyPoints.push({
        span: span.slice(0, 120),
        explanation: [...explanation].slice(0, 80).join(''),
      });
      if (keyPoints.length >= 2) break;
    }
    return { core_meaning: core, role_in_context: role, key_points: keyPoints };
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

function deepSeekStreamRequest(bodyObj, apiKey, onSseChunk) {
  return new Promise((resolve, reject) => {
    const postData = JSON.stringify({
      ...(bodyObj ?? {}),
      stream: true,
      stream_options: { include_usage: true },
    });
    const req = https.request(
      'https://api.deepseek.com/chat/completions',
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': `Bearer ${apiKey}`,
          'Content-Length': Buffer.byteLength(postData),
        },
        timeout: 30_000,
      },
      (res) => {
        const statusCode = res.statusCode || 500;
        if (statusCode < 200 || statusCode >= 300) {
          let errBody = '';
          res.setEncoding('utf8');
          res.on('data', (c) => (errBody += c));
          res.on('end', () => resolve({ statusCode, body: errBody }));
          return;
        }
        res.setEncoding('utf8');
        let buffer = '';
        let sseOut = '';
        const emitFrame = (frame) => {
          sseOut += frame;
          if (typeof onSseChunk === 'function') onSseChunk(frame);
        };
        res.on('data', (chunk) => {
          buffer += chunk;
          const lines = buffer.split('\n');
          buffer = lines.pop() || '';
          for (const rawLine of lines) {
            const line = rawLine.trim();
            if (!line.startsWith('data:')) continue;
            const payloadStr = line.slice(5).trim();
            if (payloadStr === '[DONE]') {
              emitFrame('data: [DONE]\n\n');
              continue;
            }
            try {
              const parsed = JSON.parse(payloadStr);
              const delta = parsed?.choices?.[0]?.delta?.content;
              if (typeof delta === 'string' && delta.length > 0) {
                emitFrame(`data: ${JSON.stringify({ delta })}\n\n`);
              }
              if (parsed?.usage) {
                emitFrame(`data: ${JSON.stringify({ usage: parsed.usage })}\n\n`);
              }
            } catch (_) {
              // Ignore partial/keepalive comments
            }
          }
        });
        res.on('end', () => resolve({ statusCode: 200, body: sseOut }));
      },
    );
    req.on('timeout', () => req.destroy(new Error('Upstream stream timeout')));
    req.on('error', reject);
    req.write(postData);
    req.end();
  });
}

function createHandler({
  env = process.env,
  provider = deepSeekRequest,
  streamProvider = deepSeekStreamRequest,
  counterStore = null,
  now = () => new Date(),
} = {}) {
  const store = counterStore || createMemoryCounterStore();

  return async (event, context = {}) => {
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
              { role: 'user', content: buildTaskUserContent(bodyObj.task, bodyObj.input) },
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

      const wantsStream = isV2Task
        && Boolean(bodyObj.stream)
        && (bodyObj.task === 'contextual_translate' || bodyObj.task === 'passage_explain');
      if (wantsStream) {
        const sseHeaders = {
          ...corsHeaders,
          'Content-Type': 'text/event-stream; charset=utf-8',
          'Cache-Control': 'no-cache',
          'X-Accel-Buffering': 'no',
        };
        const streamRes = await streamProvider(payload, env.DEEPSEEK_API_KEY, context?.onChunk);
        if (streamRes.statusCode < 200 || streamRes.statusCode >= 300) {
          return { statusCode: 502, headers: corsHeaders, body: JSON.stringify({ error: 'Upstream failure' }) };
        }
        return { statusCode: 200, headers: sseHeaders, body: streamRes.body };
      }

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
exports.buildTaskUserContent = buildTaskUserContent;
exports.main_handler = createHandler();
