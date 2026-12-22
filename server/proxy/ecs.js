'use strict';
// ECS only. Until activated, the private listener can only answer with 503/404/405.
const fs = require('node:fs');
const { createServer } = require('./http');
const { configured } = require('./index');
const env = { ...process.env };
if (env.CREDENTIALS_DIRECTORY) {
  const dir = env.CREDENTIALS_DIRECTORY;
  const key = dir + '/keys_deepseek';
  if (fs.existsSync(key)) {
    env.DEEPSEEK_API_KEY = fs.readFileSync(key, 'utf8').trim();
    if (!configured(env)) throw new Error('Invalid ECS configuration');
  }
}
const server = createServer({ env });
server.listen(18771, '127.0.0.1');
function shutdown() {
  server.close();
  server.closeIdleConnections();
}
process.once('SIGINT', shutdown);
process.once('SIGTERM', shutdown);
