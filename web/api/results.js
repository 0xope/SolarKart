// POST /api/results  (Authorization: Bearer <RESULTS_SECRET>)  — called by the RACE SERVER only.
// { match, private, players_at_start, track, rows: [{ wallet, name, place, pts, fin, left, review }] }
// Adds each wallet player's points to the all-time and weekly boards and updates their stats.
// The race server decides the result and the points; players can't send anything here.
// Safe to retry: a match id is only counted once. Private rooms are not ranked.
import { timingSafeEqual } from 'node:crypto';
import { json, readJson } from '../lib/http.js';
import { isSolanaAddress } from '../lib/base58.js';
import { redisReady, pipeline } from '../lib/redis.js';
import { GLOBAL, NAMES, stats, weekKey, dayKey } from '../lib/board.js';

const MAX_PTS = 100;                                            // most points one match can give
const DAILY = () => Math.max(1, Number(process.env.LB_DAILY_MATCHES || 10));   // ranked matches per wallet per day

function authorized(req) {
  const want = process.env.RESULTS_SECRET || '';
  const got = String(req.headers.authorization || '').replace(/^Bearer /, '');
  if (want.length < 24 || got.length !== want.length) return false;
  return timingSafeEqual(Buffer.from(got), Buffer.from(want));
}

const cleanName = (s) => String(s || 'RACER').toUpperCase().replace(/[^A-Z0-9 _-]/g, '').trim().slice(0, 12) || 'RACER';

export default async function handler(req, res) {
  if (req.method !== 'POST') return json(res, 405, { error: 'POST only' });
  if (!authorized(req)) return json(res, 401, { error: 'Not allowed' });
  if (!redisReady()) return json(res, 503, { error: 'Leaderboard storage not set up' });
  const body = await readJson(req);
  const match = String((body && body.match) || '');
  if (!/^[A-Za-z0-9_.:-]{6,80}$/.test(match) || !Array.isArray(body.rows)) return json(res, 400, { error: 'Bad result' });
  if (body.private) return json(res, 200, { ok: true, ranked: 0, note: 'private room: not ranked' });
  const rows = body.rows.filter((r) => r && isSolanaAddress(String(r.wallet || ''))).slice(0, 6);
  try {
    const [first] = await pipeline([['SET', `lb:match:${match}`, '1', 'NX', 'EX', 60 * 86400]]);
    if (first !== 'OK') return json(res, 200, { ok: true, duplicate: true });
    if (!rows.length) return json(res, 200, { ok: true, ranked: 0 });
    // Daily cap: count this match for each wallet first.
    const counts = await pipeline(rows.flatMap((r) => [['INCR', dayKey(r.wallet)], ['EXPIRE', dayKey(r.wallet), 2 * 86400]]));
    const week = weekKey();
    const cmds = [];
    const out = [];
    rows.forEach((r, i) => {
      const w = String(r.wallet);
      const capped = Number(counts[i * 2]) > DAILY();
      const pts = capped || r.review || r.left ? 0 : Math.max(0, Math.min(MAX_PTS, Math.floor(Number(r.pts) || 0)));
      const place = Math.floor(Number(r.place) || 0);
      const fin = !!r.fin && !r.left;
      cmds.push(['HSET', NAMES, w, cleanName(r.name)]);
      cmds.push(['HINCRBY', stats(w), 'matches', 1]);
      if (fin && place === 1) cmds.push(['HINCRBY', stats(w), 'wins', 1]);
      if (fin && place >= 1 && place <= 3) cmds.push(['HINCRBY', stats(w), 'podiums', 1]);
      if (pts > 0) {
        cmds.push(['ZINCRBY', GLOBAL, pts, w]);
        cmds.push(['ZINCRBY', week, pts, w]);
        cmds.push(['HINCRBY', stats(w), 'points', pts]);
      } else {
        cmds.push(['ZINCRBY', GLOBAL, 0, w]);       // still listed, with 0
        cmds.push(['ZINCRBY', week, 0, w]);
      }
      out.push({ wallet: w, pts, capped });
    });
    cmds.push(['EXPIRE', week, 70 * 86400]);
    await pipeline(cmds);
    return json(res, 200, { ok: true, ranked: out.length, rows: out });
  } catch (e) {
    console.error('results failed', e && e.message);
    return json(res, 502, { error: 'Could not save the result' });
  }
}
