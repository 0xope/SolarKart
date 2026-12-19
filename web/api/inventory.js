// GET /api/inventory  (Authorization: Bearer <session token>)          -> { items: [...] }
// GET /api/inventory?wallet=<addr>  (Authorization: Bearer <RESULTS_SECRET>, race server only)
// Everything the wallet owns: shop items, bundles and garage upgrade ids (upg_<kart>_<stat>_<level>).
// The game uses this list instead of its own save when the player is signed in; the race
// server checks a racer's upgrade levels against it.
import { timingSafeEqual } from 'node:crypto';
import { json } from '../lib/http.js';
import { readToken } from '../lib/tokens.js';
import { isSolanaAddress } from '../lib/base58.js';
import { getOwned } from '../lib/inventory.js';

function raceServer(h) {
  const want = process.env.RESULTS_SECRET || '';
  const got = h.replace(/^Bearer /, '');
  return want.length >= 24 && got.length === want.length && timingSafeEqual(Buffer.from(got), Buffer.from(want));
}

export default async function handler(req, res) {
  if (req.method !== 'GET') return json(res, 405, { error: 'GET only' });
  const h = String(req.headers.authorization || '');
  let wallet = '';
  const asked = String((req.query && req.query.wallet) || new URL(req.url || '/', 'http://x').searchParams.get('wallet') || '');
  if (asked) {
    if (!raceServer(h)) return json(res, 401, { error: 'Not allowed' });
    wallet = asked;
  } else {
    let session;
    try {
      session = readToken(h.startsWith('Bearer ') ? h.slice(7) : '', 'session');
    } catch (e) { return json(res, 500, { error: 'Server not set up (SESSION_SECRET)' }); }
    if (!session) return json(res, 401, { error: 'SIGN IN AGAIN' });
    wallet = session.sub;
  }
  if (!isSolanaAddress(wallet)) return json(res, 400, { error: 'Bad wallet address' });
  const items = await getOwned(wallet);
  if (!items) return json(res, 503, { error: 'INVENTORY NOT SET UP' });
  return json(res, 200, { items });
}
