// POST /api/login { address, message, signature(base64) } -> { token, address, expiresAt }
// Proves the player owns the wallet. Nothing is sent on-chain.
import { json, readJson, allowedOrigins } from '../lib/http.js';
import { checkLogin } from '../lib/signin.js';
import { makeSession, SESSION_TTL_S } from '../lib/tokens.js';

export default async function handler(req, res) {
  if (req.method !== 'POST') return json(res, 405, { error: 'POST only' });
  const body = await readJson(req);
  if (!body) return json(res, 400, { error: 'Bad request' });
  let result;
  try {
    result = checkLogin(body, allowedOrigins(req));
  } catch (e) {
    return json(res, 500, { error: 'Server not set up (SESSION_SECRET)' });
  }
  if (!result.ok) return json(res, 401, { error: result.error });
  const now = Math.floor(Date.now() / 1000);
  return json(res, 200, { token: makeSession(result.address, now), address: result.address, expiresAt: now + SESSION_TTL_S });
}
