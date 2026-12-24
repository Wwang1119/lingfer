// Dual-protocol Cloud Function compatibility adapter (`AI1 · 核对入口和兼容性`):
// - Routes v2 structured tasks (`{task, promptVersion, input, stream}`) through
//   `server/proxy/index.js` (`createHandler`), synthesizing a fallback install UUID
//   ONLY when an older transitional client omitted `X-Install-Id`;
// - Preserves existing 1.2.9 legacy client requests (`{model, messages}` without
//   `X-Install-Id`) on the legacy SCF entrypoint while keeping ECS `/v1/ai` (`http.js`)
//   strictly v2-only.

'use strict';

const crypto = require('node:crypto');
const {
  createHandler: createV2Handler,
  createMemoryCounterStore,
  createProviders,
  configured,
} = require('./index');

const LEGACY_FALLBACK_INSTALL_ID = '00000000-0000-4000-8000-000000000001';

function headerValue(headers, key) {
  if (!headers) return '';
  const lower = key.toLowerCase();
  for (const k of Object.keys(headers)) {
    if (k.toLowerCase() === lower) return String(headers[k] ?? '');
  }
  return '';
}

function parseBody(event) {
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

function verifyClientSecret(headers, env) {
  const digest = s => crypto.createHash('sha256').update(s).digest('hex');
  const expected = env.APP_SECRET_SHA256
    ? (env.APP_SECRET ? null : env.APP_SECRET_SHA256)
    : (typeof env.APP_SECRET === 'string' && env.APP_SECRET.length > 0
        ? digest(env.APP_SECRET)
        : null);
  const provided = headerValue(headers, 'X-App-Secret');
  if (!expected || !/^[0-9a-f]{64}$/.test(expected) || !provided || provided.length > 512) {
    return false;
  }
  return crypto.timingSafeEqual(
    Buffer.from(expected, 'hex'),
    Buffer.from(digest(provided), 'hex'),
  );
}

function createCompatHandler({
  env = process.env,
  provider,
  streamProvider,
  counterStore,
  now = () => new Date(),
} = {}) {
  const defaults = createProviders();
  const activeProvider = provider || defaults.provider;
  const activeStreamProvider = streamProvider || defaults.streamProvider;
  const store = counterStore || createMemoryCounterStore();

  const v2Handler = createV2Handler({
    env,
    provider: activeProvider,
    streamProvider: activeStreamProvider,
    counterStore: store,
    now,
  });

  const corsHeaders = {
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, X-App-Secret, X-Install-Id',
    'Access-Control-Allow-Methods': 'GET, HEAD, POST, OPTIONS',
    'Content-Type': 'application/json; charset=utf-8',
  };

  return async (event, context = {}) => {
    const headers = (event && (event.headers || event.header)) || {};
    const method = String((event && (event.httpMethod || event.method)) || 'POST').toUpperCase();

    if (method === 'OPTIONS') {
      return { statusCode: 204, headers: corsHeaders, body: '' };
    }
    if (method === 'GET' || method === 'HEAD') {
      const ready = configured(env) || Boolean(env.DEEPSEEK_API_KEY && (env.APP_SECRET || env.APP_SECRET_SHA256));
      return {
        statusCode: ready ? 200 : 503,
        headers: corsHeaders,
        body: method === 'HEAD' ? '' : JSON.stringify({
          ok: ready,
          service: 'lingfer-reading-proxy',
          version: 2,
          compatLegacyMessages: true,
          modelReady: ready,
        }),
      };
    }
    if (method !== 'POST') {
      return { statusCode: 405, headers: corsHeaders, body: JSON.stringify({ error: 'Method not allowed' }) };
    }

    const bodyObj = parseBody(event);
    if (!bodyObj || typeof bodyObj !== 'object' || Array.isArray(bodyObj)) {
      return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid JSON body' }) };
    }

    // 1. v2 structured task (`{task, input}`) -> delegate to strict v2 task handler
    if (typeof bodyObj.task === 'string') {
      const installId = headerValue(headers, 'X-Install-Id').trim() || LEGACY_FALLBACK_INSTALL_ID;
      return v2Handler(
        {
          ...event,
          headers: { ...headers, 'X-Install-Id': installId },
          body: bodyObj,
        },
        context,
      );
    }

    // 2. Legacy 1.2.9 client (`{model, messages}`, no `X-Install-Id`)
    if (!verifyClientSecret(headers, env)) {
      return { statusCode: 401, headers: corsHeaders, body: JSON.stringify({ error: 'Unauthorized' }) };
    }
    if (!env.DEEPSEEK_API_KEY) {
      return { statusCode: 503, headers: corsHeaders, body: JSON.stringify({ error: 'Service unavailable' }) };
    }
    if (!Array.isArray(bodyObj.messages)
        || bodyObj.messages.length === 0
        || bodyObj.messages.length > 12
        || bodyObj.messages.some(m => !m || !['system', 'user', 'assistant'].includes(m.role) || typeof m.content !== 'string')
        || JSON.stringify(bodyObj).length > 24_000) {
      return { statusCode: 400, headers: corsHeaders, body: JSON.stringify({ error: 'Invalid legacy messages payload' }) };
    }

    try {
      const payload = {
        model: env.DEEPSEEK_MODEL || 'deepseek-chat',
        messages: bodyObj.messages,
        ...(bodyObj.response_format && bodyObj.response_format.type === 'json_object'
          ? { response_format: { type: 'json_object' } }
          : {}),
        temperature: typeof bodyObj.temperature === 'number'
          ? Math.max(0, Math.min(1, bodyObj.temperature))
          : 0.2,
        max_tokens: Math.max(128, Math.min(3000, Number(bodyObj.max_tokens) || 1600)),
      };
      const upstream = await activeProvider(payload, env.DEEPSEEK_API_KEY, context.signal);
      return {
        statusCode: upstream.statusCode,
        headers: corsHeaders,
        body: upstream.body,
      };
    } catch (_) {
      return { statusCode: 502, headers: corsHeaders, body: JSON.stringify({ error: 'AI service unavailable' }) };
    }
  };
}

exports.createCompatHandler = createCompatHandler;
exports.main_handler = createCompatHandler();
