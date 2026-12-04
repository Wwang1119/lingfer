/**
 * Tencent CloudBase (Cloud Development) HTTP-triggered cloud function.
 *
 * - Verifies `X-App-Secret` and UUID `X-Install-Id` from request headers.
 * - Enforces daily rate limits per `(date + installId)` and `(date + ip)`, plus
 *   a global daily budget cap (`GLOBAL_DAILY_CAP`).
 * - Forces `deepseek-chat` model and caps `max_tokens <= 800`.
 *
 * Environment variables (never commit secrets in code):
 *   - DEEPSEEK_API_KEY: DeepSeek API key
 *   - APP_SECRET: shared secret expected in `X-App-Secret`
 *   - RATE_LIMIT_PER_DAY: per-install & per-IP daily limit (default: 300)
 *   - GLOBAL_DAILY_CAP: global daily request cap (default: 5000)
 */

'use strict';

const https = require('https');
const crypto = require('node:crypto');

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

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
  if (xff) {
    const first = xff.split(',')[0].trim();
    if (first) return first;
  }
  const realIp = headerValue(headers, 'x-real-ip').trim();
  if (realIp) return realIp;
  const ctxIp = event && event.requestContext && event.requestContext.sourceIp;
  if (ctxIp) return String(ctxIp);
  return 'unknown';
}

function currentUtcDateKey(nowFn) {
  const d = nowFn ? nowFn() : new Date();
  return d.toISOString().slice(0, 10);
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
    async increment(key) {
      const next = (counts.get(key) || 0) + 1;
      counts.set(key, next);
      return next;
    },
    async get(key) {
      return counts.get(key) || 0;
    },
  };
}

function createCloudBaseCounterStore(env) {
  try {
    // Loaded dynamically when deployed inside Tencent CloudBase Node runtime.
    // eslint-disable-next-line global-require, import/no-unresolved
    const tcb = require('@cloudbase/node-sdk');
    const app = tcb.init({ env: env.TCB_ENV || env.SCF_NAMESPACE || tcb.SYMBOL_CURRENT_ENV });
    const db = app.database();
    const _ = db.command;
    const col = db.collection('proxy_rate_limits');
    return {
      async get(key) {
        const doc = await col.doc(key).get();
        const item = doc && doc.data && (Array.isArray(doc.data) ? doc.data[0] : doc.data);
        return item && typeof item.count === 'number' ? item.count : 0;
      },
      async increment(key) {
        try {
          await col.doc(key).update({ count: _.inc(1), updatedAt: new Date().toISOString() });
        } catch (_) {
          try {
            await col.doc(key).set({ count: 1, updatedAt: new Date().toISOString() });
            return 1;
          } catch (__) {
            await col.doc(key).update({ count: _.inc(1), updatedAt: new Date().toISOString() });
          }
        }
        const doc = await col.doc(key).get();
        const item = doc && doc.data && (Array.isArray(doc.data) ? doc.data[0] : doc.data);
        return item && typeof item.count === 'number' ? item.count : 1;
      },
    };
  } catch (_) {
    return null;
  }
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
        res.on('end', () => {
          resolve({
            statusCode: res.statusCode || 500,
            headers: res.headers || {},
            body: data,
          });
        });
      },
    );

    req.on('timeout', () => {
      req.destroy(new Error('Upstream timeout'));
    });
    req.on('error', reject);
    req.write(postData);
    req.end();
  });
}

function parsePositiveInt(val, fallback) {
  const n = Number(val);
  return Number.isFinite(n) && n > 0 ? Math.floor(n) : fallback;
}

function createHandler({
  env = process.env,
  provider = deepSeekRequest,
  counterStore = null,
  now = () => new Date(),
} = {}) {
  const store = counterStore || createCloudBaseCounterStore(env) || createMemoryCounterStore();

  return async (event) => {
    const headers = (event && (event.headers || event.header)) || {};
    const method = String((event && (event.httpMethod || event.method)) || 'POST').toUpperCase();

    const corsHeaders = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type, X-App-Secret, X-Install-Id',
      'Access-Control-Allow-Methods': 'GET, HEAD, POST, OPTIONS',
      'Content-Type': 'application/json; charset=utf-8',
    };

    if (method === 'OPTIONS') {
      return { statusCode: 204, headers: corsHeaders, body: '' };
    }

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
      return {
        statusCode: 405,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Method not allowed' }),
      };
    }

    if (!env.DEEPSEEK_API_KEY) {
      return {
        statusCode: 500,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Server misconfigured: missing DEEPSEEK_API_KEY' }),
      };
    }

    const provided = headerValue(headers, 'X-App-Secret');
    const expected = env.APP_SECRET || '';
    const valid = expected
      && provided
      && Buffer.byteLength(expected) === Buffer.byteLength(provided)
      && crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(provided));
    if (!valid) {
      return {
        statusCode: 401,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Unauthorized' }),
      };
    }

    const installId = headerValue(headers, 'X-Install-Id').trim();
    if (!installId || !UUID_REGEX.test(installId)) {
      return {
        statusCode: 400,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Missing or invalid X-Install-Id (UUID required)' }),
      };
    }

    const bodyObj = parseJsonBody(event);
    if (
      !bodyObj
      || typeof bodyObj !== 'object'
      || !Array.isArray(bodyObj.messages)
      || bodyObj.messages.length === 0
      || bodyObj.messages.length > 12
      || bodyObj.messages.some(
        (message) => !message
          || !['system', 'user', 'assistant'].includes(message.role)
          || typeof message.content !== 'string',
      )
      || JSON.stringify(bodyObj).length > 24000
    ) {
      return {
        statusCode: 400,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Invalid JSON body' }),
      };
    }

    const rateLimitPerDay = parsePositiveInt(env.RATE_LIMIT_PER_DAY, 300);
    const globalDailyCap = parsePositiveInt(env.GLOBAL_DAILY_CAP, 5000);
    const dateKey = currentUtcDateKey(now);
    const clientIp = extractClientIp(event, headers);

    const globalKey = `${dateKey}:global`;
    const installKey = `${dateKey}:install:${installId.toLowerCase()}`;
    const ipKey = `${dateKey}:ip:${clientIp}`;

    const currentGlobal = await store.get(globalKey);
    if (currentGlobal >= globalDailyCap) {
      return {
        statusCode: 503,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Daily service budget cap reached' }),
      };
    }

    const [currentInstall, currentIp] = await Promise.all([
      store.get(installKey),
      store.get(ipKey),
    ]);
    if (currentInstall >= rateLimitPerDay || currentIp >= rateLimitPerDay) {
      return {
        statusCode: 429,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Daily rate limit exceeded' }),
      };
    }

    const newGlobal = await store.increment(globalKey);
    if (newGlobal > globalDailyCap) {
      return {
        statusCode: 503,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Daily service budget cap reached' }),
      };
    }

    const [newInstall, newIp] = await Promise.all([
      store.increment(installKey),
      store.increment(ipKey),
    ]);
    if (newInstall > rateLimitPerDay || newIp > rateLimitPerDay) {
      return {
        statusCode: 429,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'Daily rate limit exceeded' }),
      };
    }

    try {
      const requestedMaxTokens = Number(bodyObj.max_tokens);
      const clampedMaxTokens = Number.isFinite(requestedMaxTokens) && requestedMaxTokens > 0
        ? Math.max(1, Math.min(800, Math.floor(requestedMaxTokens)))
        : 800;

      const payload = {
        model: 'deepseek-chat',
        messages: bodyObj.messages,
        temperature: typeof bodyObj.temperature === 'number'
          ? Math.max(0, Math.min(1, bodyObj.temperature))
          : 0.2,
        max_tokens: clampedMaxTokens,
      };
      const upstream = await provider(payload, env.DEEPSEEK_API_KEY);
      return {
        statusCode: upstream.statusCode,
        headers: { ...corsHeaders },
        body: upstream.body,
      };
    } catch (_) {
      return {
        statusCode: 502,
        headers: corsHeaders,
        body: JSON.stringify({ error: 'AI service temporarily unavailable' }),
      };
    }
  };
}

exports.createHandler = createHandler;
exports.createMemoryCounterStore = createMemoryCounterStore;
exports.main_handler = createHandler();
