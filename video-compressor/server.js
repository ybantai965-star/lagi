import { createHmac, randomUUID, timingSafeEqual } from 'node:crypto';
import { spawn } from 'node:child_process';
import { createReadStream, createWriteStream } from 'node:fs';
import { mkdtemp, rm, stat } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createServer } from 'node:http';
import { pipeline } from 'node:stream/promises';
import { Transform } from 'node:stream';

const port = Number(process.env.PORT || 10000);
const tokenSecret = process.env.VIDEO_COMPRESS_SECRET || '';
const allowedOrigin = process.env.ALLOWED_ORIGIN || 'https://raparaja43-star.github.io';
const maxRequestBytes = 150 * 1024 * 1024;
const maxDurationSeconds = 600;
const supportedTypes = new Set([
  'video/mp4',
  'video/webm',
  'video/quicktime',
  'video/3gpp',
]);
const consumedNonces = new Map();
let activeJobs = 0;

if (tokenSecret.length < 32) {
  throw new Error('VIDEO_COMPRESS_SECRET must contain at least 32 characters.');
}

function sendJson(response, status, value, origin = '') {
  const headers = {
    'Cache-Control': 'no-store',
    'Content-Type': 'application/json; charset=utf-8',
  };
  if (origin === allowedOrigin) {
    headers['Access-Control-Allow-Origin'] = allowedOrigin;
    headers.Vary = 'Origin';
  }
  response.writeHead(status, headers);
  response.end(JSON.stringify(value));
}

function verifyToken(token) {
  const [payload, signature, extra] = token.split('.');
  if (!payload || !signature || extra) return null;

  const expected = createHmac('sha256', tokenSecret).update(payload).digest();
  let actual;
  try {
    actual = Buffer.from(signature, 'base64url');
  } catch {
    return null;
  }
  if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) return null;

  let claims;
  try {
    claims = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8'));
  } catch {
    return null;
  }
  const now = Math.floor(Date.now() / 1000);
  if (!Number.isInteger(claims.expiresAt) || claims.expiresAt < now || claims.expiresAt > now + 600) return null;
  if (!Number.isInteger(claims.maxInputBytes) || claims.maxInputBytes < 1 || claims.maxInputBytes > maxRequestBytes) return null;
  if (![20 * 1024 * 1024, 50 * 1024 * 1024].includes(claims.maxOutputBytes)) return null;
  if (typeof claims.nonce !== 'string' || !/^[0-9a-f-]{36}$/i.test(claims.nonce)) return null;
  return claims;
}

async function saveRequestBody(request, filePath, sizeLimit) {
  let size = 0;
  const limiter = new Transform({
    transform(chunk, _encoding, callback) {
      size += chunk.length;
      if (size > sizeLimit) {
        callback(new Error('Ukuran video melebihi batas input kompresi.'));
        return;
      }
      callback(null, chunk);
    },
  });
  await pipeline(request, limiter, createWriteStream(filePath, { flags: 'wx', mode: 0o600 }));
  if (size === 0) throw new Error('File video kosong.');
  return size;
}

function run(program, args, timeoutMs = 120_000) {
  return new Promise((resolve, reject) => {
    const process = spawn(program, args, { stdio: ['ignore', 'pipe', 'pipe'] });
    let stdout = '';
    let stderr = '';
    const timer = setTimeout(() => process.kill('SIGKILL'), timeoutMs);
    process.stdout.on('data', (chunk) => { stdout = (stdout + chunk).slice(-16_384); });
    process.stderr.on('data', (chunk) => { stderr = (stderr + chunk).slice(-16_384); });
    process.once('error', (error) => {
      clearTimeout(timer);
      reject(error);
    });
    process.once('close', (code) => {
      clearTimeout(timer);
      if (code === 0) resolve(stdout.trim());
      else reject(new Error(stderr.trim() || `${program} gagal (${code ?? 'terminated'}).`));
    });
  });
}

async function getDuration(filePath) {
  const output = await run('ffprobe', [
    '-v', 'error',
    '-show_entries', 'format=duration',
    '-of', 'default=noprint_wrappers=1:nokey=1',
    filePath,
  ], 20_000);
  const duration = Number(output);
  if (!Number.isFinite(duration) || duration <= 0 || duration > maxDurationSeconds) {
    throw new Error(`Durasi video harus kurang dari ${maxDurationSeconds / 60} menit.`);
  }
  return duration;
}

async function encode(inputPath, outputPath, duration, targetBytes) {
  const audioBitrate = 96_000;
  const videoBitrate = Math.max(96_000, Math.floor((targetBytes * 8) / duration - audioBitrate));
  await run('ffmpeg', [
    '-hide_banner', '-loglevel', 'error', '-nostdin', '-y',
    '-i', inputPath,
    '-map', '0:v:0',
    '-map', '0:a:0?',
    '-vf', 'scale=-2:540:force_original_aspect_ratio=decrease,fps=20',
    '-c:v', 'libx264',
    '-preset', 'veryfast',
    '-b:v', String(videoBitrate),
    '-maxrate', String(videoBitrate),
    '-bufsize', String(videoBitrate * 2),
    '-pix_fmt', 'yuv420p',
    '-c:a', 'aac',
    '-b:a', String(audioBitrate),
    '-ac', '2',
    '-movflags', '+faststart',
    outputPath,
  ], Math.min(300_000, Math.max(60_000, duration * 500)));
}

async function compress(inputPath, directory, maxOutputBytes) {
  const duration = await getDuration(inputPath);
  let targetBytes = Math.min(maxOutputBytes - 1024 * 1024, 49 * 1024 * 1024);
  if (maxOutputBytes <= 20 * 1024 * 1024) targetBytes = maxOutputBytes - 1024 * 1024;
  targetBytes = Math.max(Math.floor(maxOutputBytes * 0.7), targetBytes);

  for (let attempt = 0; attempt < 3; attempt++) {
    const outputPath = join(directory, `compressed-${attempt}.mp4`);
    await encode(inputPath, outputPath, duration, targetBytes);
    const result = await stat(outputPath);
    if (result.size <= maxOutputBytes) return outputPath;

    const nextTarget = Math.max(
      Math.floor(maxOutputBytes * 0.7),
      Math.floor(targetBytes * (maxOutputBytes / result.size) * 0.92),
    );
    if (attempt === 2 || nextTarget >= targetBytes) break;
    targetBytes = nextTarget;
  }
  throw new Error('Hasil kompresi masih melebihi batas. Coba video yang lebih pendek.');
}

const server = createServer(async (request, response) => {
  const origin = request.headers.origin || '';
  if (origin && origin !== allowedOrigin) {
    sendJson(response, 403, { error: 'Origin tidak diizinkan.' });
    return;
  }
  if (request.method === 'OPTIONS') {
    response.writeHead(204, {
      'Access-Control-Allow-Origin': allowedOrigin,
      'Access-Control-Allow-Methods': 'POST, OPTIONS',
      'Access-Control-Allow-Headers': 'authorization, content-type',
      'Access-Control-Max-Age': '600',
      Vary: 'Origin',
    });
    response.end();
    return;
  }
  if (request.method === 'GET' && request.url === '/health') {
    sendJson(response, 200, { ok: true }, origin);
    return;
  }
  if (request.method !== 'POST' || request.url !== '/compress') {
    sendJson(response, 404, { error: 'Rute tidak ditemukan.' }, origin);
    return;
  }
  if (origin !== allowedOrigin) {
    sendJson(response, 403, { error: 'Origin tidak diizinkan.' });
    return;
  }
  if (activeJobs >= 1) {
    sendJson(response, 429, { error: 'Server sedang memproses video lain. Coba beberapa saat lagi.' }, origin);
    return;
  }

  const token = request.headers.authorization?.replace(/^Bearer\s+/i, '') || '';
  const claims = verifyToken(token);
  if (!claims) {
    sendJson(response, 401, { error: 'Token kompresi tidak valid atau kedaluwarsa. Buka kembali arsip.' }, origin);
    return;
  }
  const previousExpiry = consumedNonces.get(claims.nonce);
  if (previousExpiry && previousExpiry > Date.now()) {
    sendJson(response, 409, { error: 'Token kompresi sudah digunakan. Pilih ulang video.' }, origin);
    return;
  }
  for (const [nonce, expiry] of consumedNonces) {
    if (expiry <= Date.now()) consumedNonces.delete(nonce);
  }
  consumedNonces.set(claims.nonce, claims.expiresAt * 1000);

  const contentType = (request.headers['content-type'] || '').split(';')[0].trim().toLowerCase();
  if (!supportedTypes.has(contentType)) {
    sendJson(response, 415, { error: 'Format video harus MP4, WebM, MOV, atau 3GP.' }, origin);
    return;
  }
  const contentLength = Number(request.headers['content-length'] || 0);
  if (contentLength > claims.maxInputBytes || contentLength > maxRequestBytes) {
    sendJson(response, 413, { error: 'Video asli terlalu besar untuk diproses.' }, origin);
    return;
  }

  activeJobs++;
  let directory;
  try {
    directory = await mkdtemp(join(tmpdir(), 'video-compress-'));
    const inputPath = join(directory, `input-${randomUUID()}`);
    const inputSize = await saveRequestBody(request, inputPath, claims.maxInputBytes);
    if (inputSize > claims.maxInputBytes) throw new Error('Video asli terlalu besar untuk diproses.');
    const outputPath = await compress(inputPath, directory, claims.maxOutputBytes);
    response.writeHead(200, {
      'Access-Control-Allow-Origin': allowedOrigin,
      'Cache-Control': 'no-store',
      'Content-Length': String((await stat(outputPath)).size),
      'Content-Type': 'video/mp4',
      'X-Content-Type-Options': 'nosniff',
      Vary: 'Origin',
    });
    await pipeline(createReadStream(outputPath), response);
  } catch (error) {
    if (!response.headersSent) {
      const message = error instanceof Error ? error.message : 'Kompresi video gagal.';
      const status = message.includes('melebihi batas input') || message.includes('terlalu besar') ? 413 : 422;
      sendJson(response, status, { error: message }, origin);
    } else {
      response.destroy();
    }
  } finally {
    activeJobs--;
    if (directory) await rm(directory, { recursive: true, force: true });
  }
});

server.listen(port, '0.0.0.0', () => {
  console.log(`Video compression service listening on port ${port}`);
});
