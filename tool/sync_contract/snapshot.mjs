// Authenticated envelope for an *offline* SQLite snapshot or its erasure ledger.
// Supply an independent, protected 32-byte binary key file, never a command-line key.
import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";
import { link, lstat, mkdtemp, open, readFile, rm } from "node:fs/promises";
import { dirname, join } from "node:path";
import { pipeline } from "node:stream/promises";

const magic = Buffer.from("LINGFER1");
const nonceBytes = 12;
const tagBytes = 16;

async function snapshot(mode, source, target, keyPath) {
  if (!["seal", "open"].includes(mode) || !source || !target || !keyPath) {
    throw new Error("Usage: node snapshot.mjs seal|open source new-target key-file");
  }
  const keyStat = await lstat(keyPath);
  if (!keyStat.isFile() || keyStat.size !== 32 || (keyStat.mode & 0o077) !== 0) {
    throw new Error("Expected a private 32-byte key file");
  }
  const srcStat = await lstat(source);
  if (!srcStat.isFile() || srcStat.size === 0) throw new Error("Missing snapshot");
  const key = await readFile(keyPath);
  const temp = await mkdtemp(join(dirname(target), ".lingfer-"));
  const part = join(temp, "data");
  let input;
  try {
    input = await open(source, "r");
    const out = await open(part, "wx", 0o600);
    try {
      let cipher;
      let start = 0;
      let end = srcStat.size - 1;
      if (mode === "seal") {
        const nonce = randomBytes(nonceBytes);
        cipher = createCipheriv("aes-256-gcm", key, nonce);
        await out.writeFile(Buffer.concat([magic, nonce]));
      } else {
        const header = Buffer.alloc(magic.length + nonceBytes);
        const tag = Buffer.alloc(tagBytes);
        if (srcStat.size <= header.length + tag.length) throw new Error("Incomplete snapshot");
        await input.read(header, 0, header.length, 0);
        await input.read(tag, 0, tag.length, srcStat.size - tagBytes);
        if (!header.subarray(0, magic.length).equals(magic)) throw new Error("Unknown format");
        cipher = createDecipheriv("aes-256-gcm", key, header.subarray(magic.length));
        cipher.setAuthTag(tag);
        start = header.length;
        end -= tag.length;
      }
      cipher.setAAD(magic);
      const stream = input.createReadStream({ start, end, autoClose: false });
      // Publish only once the complete stream (including authentication) has succeeded.
      await pipeline(stream, cipher, async function (chunks) {
        for await (const chunk of chunks) await out.writeFile(chunk);
      });
      if (mode === "seal") await out.writeFile(cipher.getAuthTag());
      await out.sync();
    } finally {
      await out.close();
    }
    await link(part, target);
  } finally {
    key.fill(0);
    await input?.close();
    await rm(temp, { recursive: true });
  }
}

snapshot(...process.argv.slice(2)).catch(() => {
  console.error("Snapshot failed. Check input, key file, authentication and destination.");
  process.exitCode = 1;
});
