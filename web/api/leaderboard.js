// GET /api/leaderboard?board=global|weekly|lastweek&me=<wallet>&limit=50
// -> { board, rows: [{ name, wallet, points, matches, wins, podiums, me }], me, total, resets_in }
// Public data: everything here is already visible on the boards.
import { json } from '../lib/http.js';
import { isSolanaAddress } from '../lib/base58.js';
import { redisReady, pipeline } from '../lib/redis.js';
import { GLOBAL, NAMES, stats, weekKey, lastWeekKey, secondsToReset, short } from '../lib/board.js';

export default async function handler(req, res) {
  if (req.method !== 'GET') return json(res, 405, { error: 'GET only' });
  const q = new URL(req.url, 'http://x').searchParams;
  const board = ['global', 'weekly', 'lastweek'].includes(q.get('board')) ? q.get('board') : 'global';
  const me = isSolanaAddress(q.get('me') || '') ? q.get('me') : '';
  const limit = Math.max(1, Math.min(100, Math.floor(Number(q.get('limit')) || 50)));
  if (!redisReady()) return json(res, 503, { error: 'LEADERBOARD NOT SET UP YET', board, rows: [] });
  const key = board === 'global' ? GLOBAL : board === 'weekly' ? weekKey() : lastWeekKey();
  try {
    const cmds = [['ZREVRANGE', key, 0, limit - 1, 'WITHSCORES'], ['ZCARD', key]];
    if (me) cmds.push(['ZREVRANK', key, me], ['ZSCORE', key, me]);
    const [flat, total, myRank, myScore] = await pipeline(cmds);
    const wallets = [];
    const points = [];
    for (let i = 0; i + 1 < (flat || []).length; i += 2) { wallets.push(flat[i]); points.push(Math.round(Number(flat[i + 1]))); }
    const who = me && !wallets.includes(me) && myRank !== null ? [...wallets, me] : wallets;
    const extra = who.length
      ? await pipeline([['HMGET', NAMES, ...who], ...who.map((w) => ['HMGET', stats(w), 'matches', 'wins', 'podiums'])])
      : [[]];
    const names = extra[0] || [];
    const st = (i) => (extra[i + 1] || []).map((v) => Number(v) || 0);
    const rows = wallets.map((w, i) => {
      const [matches, wins, podiums] = st(i);
      return { name: names[i] || 'RACER', wallet: short(w), points: points[i], matches, wins, podiums, me: w === me };
    });
    let mine = {};
    if (me && myRank !== null && myRank !== undefined) {
      const i = who.indexOf(me);
      const [matches, wins, podiums] = st(i);
      mine = { position: Number(myRank) + 1, points: Math.round(Number(myScore) || 0), name: names[i] || 'RACER', matches, wins, podiums };
    }
    return json(res, 200, { board, rows, me: mine, total: Number(total) || 0, resets_in: secondsToReset() }, me ? 0 : 15);
  } catch (e) {
    console.error('leaderboard failed', e && e.message);
    return json(res, 502, { error: 'LEADERBOARD UNAVAILABLE. TRY AGAIN', board, rows: [] });
  }
}
