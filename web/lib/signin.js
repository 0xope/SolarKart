// The sign-in message the wallet signs, and the check of that signature.
// Signing a message is free: no transaction, nothing is sent on-chain.
import { createPublicKey, verify } from 'node:crypto';
import { decodeBase58, isSolanaAddress } from './base58.js';
import { readToken } from './tokens.js';

export function buildMessage({ domain, address, origin, nonce, issuedAt }) {
  return [
    `${domain} wants you to sign in with your Solana account:`,
    address,
    '',
    'Sign in to Solar Kart. This is free and does not send a transaction.',
    '',
    `URI: ${origin}`,
    'Version: 1',
    `Nonce: ${nonce}`,
    `Issued At: ${issuedAt}`,
  ].join('\n');
}

function field(lines, name) {
  const line = lines.find((l) => l.startsWith(name + ': '));
  return line ? line.slice(name.length + 2) : null;
}

/** ed25519 check of a raw 64-byte signature against a 32-byte Solana public key. */
export function verifySignature(addressB58, messageBytes, signatureBytes) {
  const pub = decodeBase58(addressB58);
  if (!pub || pub.length !== 32 || !signatureBytes || signatureBytes.length !== 64) return false;
  try {
    const key = createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: Buffer.from(pub).toString('base64url') }, format: 'jwk' });
    return verify(null, Buffer.from(messageBytes), key, Buffer.from(signatureBytes));
  } catch {
    return false;
  }
}

/**
 * Checks a login. Returns { ok: true, address } or { ok: false, error }.
 * allowedOrigins: list of site origins that may log in.
 */
export function checkLogin({ address, message, signature }, allowedOrigins) {
  if (!isSolanaAddress(address)) return { ok: false, error: 'Bad wallet address' };
  if (typeof message !== 'string' || message.length > 1000) return { ok: false, error: 'Bad message' };
  if (typeof signature !== 'string') return { ok: false, error: 'Missing signature' };
  const lines = message.split('\n');
  if (lines[1] !== address) return { ok: false, error: 'Message is for another wallet' };
  const origin = field(lines, 'URI');
  if (!origin || !allowedOrigins.includes(origin.replace(/\/+$/, '').toLowerCase())) return { ok: false, error: 'Wrong site' };
  const nonce = field(lines, 'Nonce');
  if (!readToken(nonce, 'nonce')) return { ok: false, error: 'Sign-in expired, try again' };
  const sig = Buffer.from(signature, 'base64');
  if (!verifySignature(address, new TextEncoder().encode(message), sig)) return { ok: false, error: 'Signature check failed' };
  return { ok: true, address };
}
