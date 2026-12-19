// GET /api/history  (Authorization: Bearer <session token>)
//   -> { claimed, spent, pending, earned, activity: [{kind, text, amount, ts, sig}] }   (newest first)
// pending = SGA won in online matches and not claimed yet (server-side, lib/earnings.js).
// The signed-in wallet's SGA claims and shop purchases (lib/history.js). 503 when the
// history table isn't set up yet; the game then shows its own on-device record.
import { json } from '../lib/http.js';
import { readToken } from '../lib/tokens.js';
import { isSolanaAddress } from '../lib/base58.js';
import { getHistory } from '../lib/history.js';
import { getEarnings } from '../lib/earnings.js';

export default async function handler(req, res) {
  if (req.method !== 'GET') return json(res, 405, { error: 'GET only' });
  let session;
  try {
    const h = String(req.headers.authorization || '');
    session = readToken(h.startsWith('Bearer ') ? h.slice(7) : '', 'session');
  } catch (e) { return json(res, 500, { error: 'Server not set up (SESSION_SECRET)' }); }
  if (!session || !isSolanaAddress(session.sub)) return json(res, 401, { error: 'SIGN IN AGAIN' });
  const [out, earn] = await Promise.all([getHistory(session.sub, 20), getEarnings(session.sub)]);
  if (!out) return json(res, 503, { error: 'HISTORY NOT SET UP' });
  return json(res, 200, {
    claimed: Number(out.claimed) || 0, spent: Number(out.spent) || 0,
    pending: earn ? Number(earn.pending) || 0 : 0, earned: earn ? Number(earn.earned) || 0 : 0,
    activity: Array.isArray(out.activity) ? out.activity : [],
  });
}
