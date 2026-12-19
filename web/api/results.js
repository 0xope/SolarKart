// POST /api/results  (Authorization: Bearer <RESULTS_SECRET>)  — called by the RACE SERVER only.
// { match, private, players_at_start, track, rows: [{ wallet, name, place, pts, fin, left, review }] }
// Adds each wallet player's points to the all-time and weekly boards and updates their stats
// (Supabase: supabase/leaderboard.sql, function lb_record_match, all in one transaction).
// The race server decides the result and the points; players can't send anything here.
// Safe to retry: a match id is only counted once. Private rooms are not ranked.
// Also credits each wallet's SGA winnings (lib/earnings.js): placing bonus + pickups, only
// for finishers the anti-cheat didn't flag. That is the ONLY way SGA becomes claimable.
import { timingSafeEqual } from 'node:crypto';
import { json, readJson } from '../lib/http.js';
import { isSolanaAddress } from '../lib/base58.js';
import { supabaseReady, rpc } from '../lib/supabase.js';
import { weekStart, today } from '../lib/board.js';
import { creditMatch } from '../lib/earnings.js';

const MAX_PTS = 100;                                            // most points one match can give
const DAILY = () => Math.max(1, Number(process.env.LB_DAILY_MATCHES || 10));   // ranked matches per wallet per day

function authorized(req) {
  const want = process.env.RESULTS_SECRET || '';
  const got = String(req.headers.authorization || '').replace(/^Bearer /, '');
  if (want.length < 24 || got.length !== want.length) return false;
  return timingSafeEqual(Buffer.from(got), Buffer.from(want));
}

export default async function handler(req, res) {
  if (req.method !== 'POST') return json(res, 405, { error: 'POST only' });
  if (!authorized(req)) return json(res, 401, { error: 'Not allowed' });
  if (!supabaseReady()) return json(res, 503, { error: 'Leaderboard storage not set up' });
  const body = await readJson(req);
  const match = String((body && body.match) || '');
  if (!/^[A-Za-z0-9_.:-]{6,80}$/.test(match) || !Array.isArray(body.rows)) return json(res, 400, { error: 'Bad result' });
  if (body.private) return json(res, 200, { ok: true, ranked: 0, note: 'private room: not ranked' });
  const rows = body.rows.filter((r) => r && isSolanaAddress(String(r.wallet || ''))).slice(0, 6).map((r) => ({
    wallet: String(r.wallet), name: String(r.name || ''), place: Math.floor(Number(r.place) || 0),
    pts: Math.floor(Number(r.pts) || 0), fin: !!r.fin, left: !!r.left, review: !!r.review,
    grab: Math.max(0, Math.floor(Number(r.grab) || 0)),
  }));
  const laps = Math.floor(Number(body.laps) || 3);
  try {
    const out = await rpc('lb_record_match', {
      p_match: match, p_rows: rows, p_week: weekStart(), p_day: today(), p_daily_cap: DAILY(), p_max_pts: MAX_PTS,
    });
    let sga = null;
    try {
      sga = await creditMatch(match, rows, laps, DAILY());
    } catch (e) {
      console.error('sga credit failed', e && e.message);   // the race server retries the whole result
      return json(res, 502, { error: 'Could not save the winnings' });
    }
    if (out && out.duplicate) return json(res, 200, { ok: true, duplicate: true, sga });
    return json(res, 200, { ok: true, ...out, sga });
  } catch (e) {
    console.error('results failed', e && e.message);
    return json(res, 502, { error: 'Could not save the result' });
  }
}
