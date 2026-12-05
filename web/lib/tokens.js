// Small signed tokens (HMAC-SHA256), format:  v1.<payload base64url>.<signature base64url>
// Used for login nonces (5 min) and sessions (7 days). The race server can check
// a session token later with the same SESSION_SECRET (Godot has HMAC-SHA256).
import { createHmac, randomBytes, timingSafeEqual } from 'node:crypto';

export const NONCE_TTL_S = 5 * 60;
export const SESSION_TTL_S = 7 * 24 * 60 * 60;

function secret() {
  const s = process.env.SESSION_SECRET || '';
  if (s.length < 32) throw new Error('SESSION_SECRET is missing or too short (32+ characters)');
  return s;
}

const b64u = (buf) => Buffer.from(buf).toString('base64url');
const sign = (body) => b64u(createHmac('sha256', secret()).update(body).digest());

export function makeToken(payload) {
  const body = 'v1.' + b64u(JSON.stringify(payload));
  return body + '.' + sign(body);
}

/** Returns the payload, or null if the token is forged, malformed, expired or the wrong type. */
export function readToken(token, type, nowS = Math.floor(Date.now() / 1000)) {
  if (typeof token !== 'string' || token.length > 2048) return null;
  const parts = token.split('.');
  if (parts.length !== 3 || parts[0] !== 'v1') return null;
  const body = parts[0] + '.' + parts[1];
  const a = Buffer.from(parts[2], 'base64url');
  const b = Buffer.from(sign(body), 'base64url');
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  let p;
  try { p = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8')); } catch { return null; }
  if (!p || p.t !== type || typeof p.exp !== 'number' || p.exp < nowS) return null;
  return p;
}

export function makeNonce(nowS = Math.floor(Date.now() / 1000)) {
  return makeToken({ t: 'nonce', r: b64u(randomBytes(12)), iat: nowS, exp: nowS + NONCE_TTL_S });
}

export function makeSession(address, nowS = Math.floor(Date.now() / 1000)) {
  return makeToken({ t: 'session', sub: address, iat: nowS, exp: nowS + SESSION_TTL_S });
}
