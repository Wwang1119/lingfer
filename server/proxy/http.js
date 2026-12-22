'use strict';

const http = require('node:http');
const { isIP } = require('node:net');
const { configured, createHandler, createProviders, positiveInt } = require('./index');

const BODY_LIMIT = 64 * 1024;
const JSON_TYPE = 'application/json; charset=utf-8';

function reply(res, status, data) {
  if (res.destroyed || res.writableEnded) return;
  if (res.headersSent) return res.destroy();
  if (!res.req.complete) res.setHeader('Connection', 'close');
  res.writeHead(status, { 'Content-Type': JSON_TYPE });
  res.end(typeof data === 'string' ? data : JSON.stringify(data));
}

function minuteLimiter(max) {
  let minute;
  const counts = new Map();
  return ip => {
    const now = Math.floor(Date.now() / 60_000);
    if (minute !== now) {
      minute = now;
      counts.clear();
    }
    const used = counts.get(ip) || 0;
    if (used >= max || (!used && counts.size >= 4096)) return false;
    counts.set(ip, used + 1);
    return true;
  };
}

function parseBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const parts = [];
    const timeout = setTimeout(() => fail(408), 10_000);
    function fail(status) {
      clearTimeout(timeout);
      req.off('data', append);
      req.resume();
      reject(status);
    }
    function append(chunk) {
      size += chunk.length;
      if (size > BODY_LIMIT) return fail(413);
      parts.push(chunk);
    }
    req.on('data', append);
    req.once('error', () => fail(400));
    req.once('end', () => {
      clearTimeout(timeout);
      try {
        const text = new TextDecoder('utf-8', { fatal: true }).decode(Buffer.concat(parts));
        const obj = JSON.parse(text);
        if (!obj || typeof obj !== 'object' || Array.isArray(obj)) return reject(400);
        resolve(obj);
      } catch {
        reject(400);
      }
    });
  });
}

function createServer({
  env = process.env, request, now, jsonTimeoutMs = 13_000, streamTimeoutMs = 45_000,
} = {}) {
  const maxActive = positiveInt(env.MAX_CONCURRENCY, 8);
  const allow = minuteLimiter(positiveInt(env.RATE_LIMIT_PER_MINUTE, 90));
  const handle = createHandler({ env, now, ...createProviders(request) });
  let active = 0;

  async function route(req, res) {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    const ready = configured(env);
    if (req.url === '/healthz' && req.method === 'GET') {
      return reply(res, ready ? 200 : 503, { ok: ready, modelReady: ready });
    }
    if (req.url !== '/v1/ai') return reply(res, 404, { error: 'Not found' });
    if (req.method !== 'POST') return reply(res, 405, { error: 'Method not allowed' });
    if (!ready) return reply(res, 503, { error: 'Service unavailable' });

    // Listen on loopback only. The reverse proxy must REPLACE X-Real-IP.
    const realIp = req.headers['x-real-ip'];
    const ip = isIP(realIp) ? realIp : req.socket.remoteAddress;
    if (!allow(ip)) return reply(res, 429, { error: 'Rate limit exceeded' });
    if (active >= maxActive) return reply(res, 503, { error: 'Service busy' });
    const type = req.headers['content-type'] || '';
    if (!/^application\/json(?:\s*;\s*charset="?utf-8"?)?$/i.test(type)
        || req.headers['content-encoding']) {
      return reply(res, 415, { error: 'Expected JSON' });
    }
    if (Number(req.headers['content-length']) > BODY_LIMIT) {
      return reply(res, 413, { error: 'Request too large' });
    }

    active++;
    const controller = new AbortController();
    const abort = () => controller.abort();
    res.once('close', abort);
    let timer;
    try {
      let body;
      try {
        body = await parseBody(req);
      } catch (status) {
        return reply(res, status, { error: 'Invalid request body' });
      }
      if (controller.signal.aborted) return;
      timer = setTimeout(() => {
        abort();
        reply(res, 504, { error: 'Service timeout' });
      }, body?.stream === true ? streamTimeoutMs : jsonTimeoutMs);
      const result = await handle({
        headers: {
          'x-app-secret': req.headers['x-app-secret'],
          'x-install-id': req.headers['x-install-id'],
        },
        requestContext: { sourceIp: ip },
        body,
      }, {
        signal: controller.signal,
        onChunk(frame) {
          if (controller.signal.aborted) throw new Error('Disconnected');
          if (!res.headersSent) {
            res.writeHead(200, {
              'Content-Type': 'text/event-stream; charset=utf-8',
              'X-Accel-Buffering': 'no',
            });
          }
          if (res.writableLength > BODY_LIMIT) throw new Error('Slow client');
          res.write(frame);
        },
      });
      if (controller.signal.aborted) return;
      if (!res.headersSent) return reply(res, result.statusCode, result.body);
      if (result.statusCode !== 200) return res.destroy();
      res.end();
    } finally {
      active--;
      clearTimeout(timer);
      res.off('close', abort);
    }
  }

  const server = http.createServer({
    maxHeaderSize: 8192, requestTimeout: 10_000, headersTimeout: 8_000,
    connectionsCheckingInterval: 1_000, keepAliveTimeout: 5_000,
  }, (req, res) => {
    route(req, res).catch(() => reply(res, 500, { error: 'Service unavailable' }));
  });
  server.maxConnections = 128;
  return server;
}

if (require.main === module) {
  try {
    const port = positiveInt(process.env.PORT, 18771);
    if (port > 65535 || !configured(process.env)) throw new Error('Configuration');
    const server = createServer();
    server.once('error', () => {
      console.error('Proxy unavailable');
      process.exitCode = 1;
    });
    server.listen(port, '127.0.0.1');
    const shutdown = () => {
      server.close();
      server.closeIdleConnections?.();
    };
    process.once('SIGTERM', shutdown);
    process.once('SIGINT', shutdown);
  } catch {
    console.error('Invalid proxy configuration');
    process.exitCode = 1;
  }
}

module.exports = { createServer };
