// GET /api/leaderboard?board=global|weekly|lastweek&me=<wallet>&limit=50
// -> { board, rows: [{ name, wallet, points, matches, wins, podiums, me }], me, total, resets_in }
// Public data: everything here is already visible on the boards. (Supabase: lb_board)
import { json } from '../lib/http.js';
import { isSolanaAddress } from '../lib/base58.js';
import { supabaseReady, rpc } from '../lib/supabase.js';
import { weekStart, lastWeekStart, secondsToReset, short } from '../lib/board.js';

export default async function handler(req, res) {
  if (req.method !== 'GET') return json(res, 405, { error: 'GET only' });
  const q = new URL(req.url, 'http://x').searchParams;
  const board = ['global', 'weekly', 'lastweek'].includes(q.get('board')) ? q.get('board') : 'global';
  const me = isSolanaAddress(q.get('me') || '') ? q.get('me') : '';
  const limit = Math.max(1, Math.min(100, Math.floor(Number(q.get('limit')) || 50)));
  if (!supabaseReady()) return json(res, 503, { error: 'LEADERBOARD NOT SET UP YET', board, rows: [] });
  const week = board === 'global' ? null : board === 'weekly' ? weekStart() : lastWeekStart();
  try {
    const d = await rpc('lb_board', { p_week: week, p_me: me || null, p_limit: limit });
    const rows = (d.rows || []).map((r) => ({
      name: r.name || 'RACER', wallet: short(r.wallet), points: r.points | 0,
      matches: r.matches | 0, wins: r.wins | 0, podiums: r.podiums | 0, me: !!me && r.wallet === me,
    }));
    return json(res, 200, { board, rows, me: d.me || {}, total: d.total | 0, resets_in: secondsToReset() }, me ? 0 : 15);
  } catch (e) {
    console.error('leaderboard failed', e && e.message);
    return json(res, 502, { error: 'LEADERBOARD UNAVAILABLE. TRY AGAIN', board, rows: [] });
  }
}
