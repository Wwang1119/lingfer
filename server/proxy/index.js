// Lingfer v2 ECS proxy. Keep the v2 prompt files and task wire format in sync
// with the Flutter client. Only the HTTP adapter in http.js is exposed.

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

const INPUT_FIELDS = {
  sense: ['word', 'sentence'],
  paragraph_sense: ['paragraph', 'words'],
  translate: ['text'],
  ocr_cleanup: ['text'],
};
const ENVELOPE_FIELDS = [
  'bookPrefix', 'chapterPath', 'figureCaptions', 'termDefinitions', 'surroundingContext',
  'targetPassage', 'style', 'lang',
];
const prompts = new Map([...ALLOWED_TASKS].map(task => [
  task, fs.readFileSync(path.join(__dirname, 'prompts', task + '.v1.txt'), 'utf8').trim(),
]));

const digest = s => crypto.createHash('sha256').update(s).digest('hex');
function clientDigest(env) {
  if (env.APP_SECRET_SHA256) return env.APP_SECRET ? null : env.APP_SECRET_SHA256;
  return typeof env.APP_SECRET === 'string' && /^[\x21-\x7e]{1,512}$/.test(env.APP_SECRET)
    ? digest(env.APP_SECRET) : null;
}

function configured(env) {
  const token = s => typeof s === 'string' && /^[\x21-\x7e]{1,512}$/.test(s);
  const expected = clientDigest(env);
  return /^[0-9a-f]{64}$/.test(expected) && token(env.DEEPSEEK_API_KEY)
    && expected !== digest(env.DEEPSEEK_API_KEY)
    && typeof env.DEEPSEEK_MODEL === 'string'
    && /^deepseek-[a-z0-9.-]{1,64}$/.test(env.DEEPSEEK_MODEL)
    && !['deepseek-chat', 'deepseek-reasoner'].includes(env.DEEPSEEK_MODEL);
}

function positiveInt(value, fallback) {
  if (value == null || value === '') return fallback;
  if (!/^[1-9][0-9]*$/.test(value) || !Number.isSafeInteger(Number(value))) {
    throw new Error('Invalid limit');
  }
  return Number(value);
}

function headerValue(headers, key) {
  if (!headers) return '';
  const lower = key.toLowerCase();
  for (const k of Object.keys(headers)) {
    if (k.toLowerCase() === lower) return String(headers[k] ?? '');
  }
  return '';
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

// Reserve all three buckets atomically in this process before starting a request.
function createMemoryCounterStore() {
  const counts = new Map();
  let day;
  return {
    reserve(date, installId, ip, rateLimit, globalCap) {
      if (day !== date) {
        counts.clear();
        day = date;
      }
      const clientKeys = ['install:' + installId.toLowerCase(), 'ip:' + ip];
      const used = key => counts.get(key) || 0;
      if (used('global') >= globalCap) return 503;
      if (clientKeys.some(key => used(key) >= rateLimit)) return 429;
      for (const key of ['global', ...clientKeys]) counts.set(key, used(key) + 1);
      return 200;
    },
  };
}

function validateTaskInput(task, input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) return false;
  const allowed = INPUT_FIELDS[task] || ENVELOPE_FIELDS;
  if (!Object.keys(input).every(k => allowed.includes(k))) return false;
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
      && (input.lang == null || (optStr(input.lang, 32)
          && /^[a-z]{2,8}(?:-[a-z0-9]{1,8})*$/i.test(input.lang)))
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
  const lang = input.lang && input.lang !== 'en' ? ' lang="' + input.lang + '"' : '';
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
  parts.push('</document_context>', '', `<target_passage style="${style}"${lang}>`, input.targetPassage.trim(), '</target_passage>');
  return parts.join('\n');
}

function validateAndExtractModelJson(task, rawUpstreamBody) {
  let parsedUpstream;
  try {
    parsedUpstream = JSON.parse(rawUpstreamBody);
  } catch (_) {
    return null;
  }
  const finish = parsedUpstream?.choices?.[0]?.finish_reason;
  if (parsedUpstream?.error || (finish && finish !== 'stop')) return null;
  const content = parsedUpstream
    && parsedUpstream.choices
    && parsedUpstream.choices[0]
    && parsedUpstream.choices[0].message
    && parsedUpstream.choices[0].message.content;
  return validateModelContent(task, content);
}

function validateModelContent(task, content) {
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

const MAX_UPSTREAM_BYTES = 512 * 1024;
const TOKEN_COUNTS = [
  'prompt_tokens', 'completion_tokens', 'total_tokens',
  'prompt_cache_hit_tokens', 'prompt_cache_miss_tokens',
];

// The transport is replaceable in local tests. Endpoints never come from the client.
function createProviders(request = https.request) {
  function send(payload, key, signal, onChunk, task) {
    const streaming = payload.stream === true;
    return new Promise((resolve, reject) => {
      const data = JSON.stringify(payload);
      const req = request('https://api.deepseek.com/chat/completions', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ' + key,
          'Content-Length': Buffer.byteLength(data),
        },
        signal,
        timeout: streaming ? 25_000 : 13_000,
      }, async res => {
        const statusCode = res.statusCode || 500;
        if (statusCode < 200 || statusCode >= 300) {
          res.destroy();
          resolve({ statusCode, body: '' });
          return;
        }
        let bytes = 0;
        let buffer = '';
        let body = '';
        let done = false;
        let streamedText = '';
        const emit = frame => {
          if (onChunk) onChunk(frame);
          else body += frame;
        };
        const consume = rawLine => {
          const line = rawLine.trim();
          if (!line.startsWith('data:') || done) return;
          const data = line.slice(5).trim();
          if (data === '[DONE]') {
            done = true;
            return;
          }
          const frame = JSON.parse(data);
          const choice = frame?.choices?.[0];
          if (frame?.error || (choice?.finish_reason && choice.finish_reason !== 'stop')) {
            throw new Error('Incomplete stream');
          }
          const delta = choice?.delta?.content;
          if (typeof delta === 'string' && delta) {
            streamedText += delta;
            emit('data: ' + JSON.stringify({ delta }) + '\n\n');
          }
          if (frame?.usage) {
            const usage = {};
            for (const name of TOKEN_COUNTS) {
              const value = frame.usage[name];
              if (Number.isSafeInteger(value) && value >= 0) usage[name] = value;
            }
            if (Object.keys(usage).length) emit('data: ' + JSON.stringify({ usage }) + '\n\n');
          }
        };
        try {
          res.setEncoding('utf8');
          for await (const chunk of res) {
            bytes += Buffer.byteLength(chunk);
            if (bytes > MAX_UPSTREAM_BYTES) throw new Error('Response too large');
            buffer += chunk;
            if (streaming) {
              const lines = buffer.split('\n');
              buffer = lines.pop();
              for (const line of lines) consume(line);
              if (done) break;
            }
          }
          if (streaming) {
            if (buffer) consume(buffer);
            // Preserve incremental display, but only signal success for usable JSON.
            if (!done || !validateModelContent(task, streamedText)) {
              throw new Error('Invalid or truncated stream');
            }
            emit('data: [DONE]\n\n');
          } else {
            body = buffer;
          }
          resolve({ statusCode, body });
        } catch (error) {
          res.destroy();
          reject(error);
        }
      });
      req.once('timeout', () => req.destroy(new Error('Upstream timeout')));
      req.once('error', reject);
      req.end(data);
    });
  }
  return {
    provider: (payload, key, signal) => send(payload, key, signal),
    streamProvider: (payload, key, onChunk, signal, task) => send(
      { ...payload, stream: true, stream_options: { include_usage: true } },
      key, signal, onChunk, task,
    ),
  };
}

const defaults = createProviders();

// A single short sense and a 6,000-character OCR cleanup have different
// response sizes. Keep the small default for short requests and cap long ones.
function completionBudget(task, input) {
  const source = task === 'contextual_translate' ? input.targetPassage
    : (task === 'translate' || task === 'ocr_cleanup') ? input.text : '';
  return Math.max(800, Math.min(8192, Math.ceil(source.length * 1.5) + 128));
}

function createHandler({
  env = process.env,
  provider = defaults.provider,
  streamProvider = defaults.streamProvider,
  counterStore = null,
  now = () => new Date(),
} = {}) {
  const store = counterStore || createMemoryCounterStore();

  const rateLimit = positiveInt(env.RATE_LIMIT_PER_DAY, 300);
  const globalCap = positiveInt(env.GLOBAL_DAILY_CAP, 5000);

  return async (event, context = {}) => {
    const headers = event.headers || {};
    const jsonHeaders = { 'Content-Type': 'application/json; charset=utf-8' };
    const fail = (statusCode, error) => ({
      statusCode, headers: jsonHeaders, body: JSON.stringify({ error }),
    });
    if (!configured(env)) return fail(503, 'Service unavailable');

    const provided = headerValue(headers, 'X-App-Secret');
    const expected = clientDigest(env);
    const secretOk = typeof provided === 'string' && provided.length > 0 && provided.length <= 512
      && crypto.timingSafeEqual(Buffer.from(expected, 'hex'), Buffer.from(digest(provided), 'hex'));
    if (!secretOk) {
      return fail(401, 'Unauthorized');
    }

    const installId = headerValue(headers, 'X-Install-Id').trim();
    if (!installId || !UUID_REGEX.test(installId)) {
      return fail(400, 'Invalid X-Install-Id');
    }

    const bodyObj = parseJsonBody(event);
    if (!bodyObj || typeof bodyObj !== 'object') {
      return fail(400, 'Invalid JSON body');
    }

    if (!ALLOWED_TASKS.has(bodyObj.task)
        || !validateTaskInput(bodyObj.task, bodyObj.input)
        || !Object.keys(bodyObj).every(k => ['task', 'promptVersion', 'input', 'stream'].includes(k))
        || (bodyObj.promptVersion !== undefined && bodyObj.promptVersion !== 'v1')
        || (bodyObj.stream !== undefined && typeof bodyObj.stream !== 'boolean')) {
      return fail(400, 'Invalid task or input');
    }
    const wantsStream = bodyObj.stream === true;
    if (wantsStream && !['contextual_translate', 'passage_explain'].includes(bodyObj.task)) {
      return fail(400, 'Unsupported stream');
    }

    const date = now().toISOString().slice(0, 10);
    const ip = event.requestContext?.sourceIp || 'unknown';
    const status = store.reserve(date, installId, ip, rateLimit, globalCap);
    if (status === 503) return fail(503, 'Daily budget cap reached');
    if (status === 429) return fail(429, 'Rate limit exceeded');

    try {
      const payload = {
        model: env.DEEPSEEK_MODEL,
        messages: [
          { role: 'system', content: prompts.get(bodyObj.task) },
          { role: 'user', content: buildTaskUserContent(bodyObj.task, bodyObj.input) },
        ],
        response_format: { type: 'json_object' },
        thinking: { type: 'disabled' },
        temperature: 0.2,
        max_tokens: completionBudget(bodyObj.task, bodyObj.input),
      };
      if (wantsStream) {
        const sseHeaders = {
          ...jsonHeaders,
          'Content-Type': 'text/event-stream; charset=utf-8',
          'Cache-Control': 'no-cache',
          'X-Accel-Buffering': 'no',
        };
        const streamRes = await streamProvider(
          payload, env.DEEPSEEK_API_KEY, context.onChunk, context.signal, bodyObj.task,
        );
        if (streamRes.statusCode < 200 || streamRes.statusCode >= 300) {
          return fail(502, 'Upstream failure');
        }
        return { statusCode: 200, headers: sseHeaders, body: streamRes.body };
      }

      const upstream = await provider(payload, env.DEEPSEEK_API_KEY, context.signal);
      if (upstream.statusCode < 200 || upstream.statusCode >= 300) {
        return fail(502, 'Upstream failure');
      }

      const validated = validateAndExtractModelJson(bodyObj.task, upstream.body);
      if (!validated) {
        return fail(502, 'Invalid model JSON output');
      }
      return { statusCode: 200, headers: jsonHeaders, body: JSON.stringify(validated) };
    } catch (_) {
      return fail(502, 'AI service unavailable');
    }
  };
}

exports.createHandler = createHandler;
exports.createMemoryCounterStore = createMemoryCounterStore;
exports.buildTaskUserContent = buildTaskUserContent;
exports.configured = configured;
exports.positiveInt = positiveInt;
exports.createProviders = createProviders;
