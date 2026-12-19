// Tests api/results.js + api/leaderboard.js + supabase/leaderboard.sql.
// Needs a local Postgres: TEST_PG="psql -h /tmp -p 5499 -U postgres" (skipped if not set).
// A tiny stand-in for Supabase's REST API runs each RPC on that Postgres.
import http from 'node:http';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { Keypair } from '@solana/web3.js';

const PG = process.env.TEST_PG;
if (!PG) { console.log('leaderboard tests skipped (set TEST_PG to a psql command)'); process.exit(0); }
const [bin, ...pgArgs] = PG.split(' ');
const sql = (q) => execFileSync(bin, [...pgArgs, '-v', 'ON_ERROR_STOP=1', '-qAt', '-c', q], { encoding: 'utf8' }).trim();
sql('drop table if exists lb_weekly, lb_players, lb_matches, lb_daily cascade');
execFileSync(bin, [...pgArgs, '-v', 'ON_ERROR_STOP=1', '-q', '-f', new URL('../supabase/leaderboard.sql', import.meta.url).pathname]);
sql('drop table if exists sga_balances, sga_match_credits cascade');
execFileSync(bin, [...pgArgs, '-v', 'ON_ERROR_STOP=1', '-q', '-f', new URL('../supabase/sga_earnings.sql', import.meta.url).pathname]);

const lit = (v) => (v === null || v === undefined ? 'null' : `$q$${typeof v === 'object' ? JSON.stringify(v) : v}$q$`);
const SIG = {
  sga_credit_match: ['p_match text', 'p_rows jsonb', 'p_daily_cap integer', 'p_max integer'],
  lb_record_match: ['p_match text', 'p_rows jsonb', 'p_week date', 'p_day date', 'p_daily_cap integer', 'p_max_pts integer'],
  lb_board: ['p_week date', 'p_me text', 'p_limit integer'],
};
const server = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    assert.equal(req.headers.apikey, 'svc-key', 'service key sent');
    const fn = req.url.split('/').pop();
    const a = JSON.parse(b);
    const args = SIG[fn].map((s) => { const [n, t] = s.split(' '); return `${lit(a[n])}::${t}`; });
    try { res.end(sql(`select public.${fn}(${args.join(',')})`)); }
    catch (e) { res.statusCode = 400; res.end(JSON.stringify({ message: String(e.stderr || e) })); }
  });
});
await new Promise((r) => server.listen(0, r));
process.env.SUPABASE_URL = `http://127.0.0.1:${server.address().port}/`;
process.env.SUPABASE_SERVICE_ROLE_KEY = 'svc-key';
process.env.RESULTS_SECRET = 's'.repeat(32);
process.env.LB_DAILY_MATCHES = '3';
const { default: results } = await import('../api/results.js');
const { default: board } = await import('../api/leaderboard.js');

async function call(h, { method = 'POST', url = '/', body, auth } = {}) {
  let status, out;
  const req = { method, url, headers: auth ? { authorization: 'Bearer ' + auth } : {}, body };
  await h(req, { setHeader() {}, end(s) { out = JSON.parse(s); }, set statusCode(v) { status = v; } });
  return { status, out };
}
const A = Keypair.generate().publicKey.toBase58(), B = Keypair.generate().publicKey.toBase58(), C = Keypair.generate().publicKey.toBase58();
const match = (id, rows, extra = {}) => call(results, { auth: process.env.RESULTS_SECRET, body: { match: id, rows, ...extra } });

assert.equal((await call(results, { auth: 'x'.repeat(32), body: {} })).status, 401, 'wrong secret');
let r = await match('m-000001', [
  { wallet: A, name: "kemi'; drop table lb_players;--", place: 1, pts: 100, fin: true },
  { wallet: B, name: 'tobi', place: 2, pts: 84, fin: true },
  { wallet: C, name: 'zed', place: 3, pts: 0, fin: false, left: true },
  { wallet: 'not-a-wallet', name: 'guest', place: 4, pts: 50, fin: true },
]);
assert.equal(r.status, 200, JSON.stringify(r.out)); assert.equal(r.out.ranked, 3, 'guest without wallet not ranked');
assert.equal((await match('m-000001', [{ wallet: A, place: 1, pts: 100, fin: true }])).out.duplicate, true, 'retry counted once');
assert.equal((await match('m-000002', [{ wallet: A, place: 1, pts: 999, fin: true }], { private: true })).out.ranked, 0, 'private not ranked');
await match('m-000003', [{ wallet: B, name: 'tobi', place: 1, pts: 999, fin: true }]);      // capped at 100
await match('m-000004', [{ wallet: B, name: 'tobi', place: 1, pts: 100, fin: true, review: true }]);   // review = 0
r = await match('m-000005', [{ wallet: B, name: 'tobi', place: 1, pts: 100, fin: true }]);   // 4th today: over the cap of 3
assert.equal(r.out.rows[0].capped, true);

let g = await call(board, { method: 'GET', url: `/api/leaderboard?board=global&me=${C}` });
assert.equal(g.status, 200, JSON.stringify(g.out));
assert.deepEqual(g.out.rows.map((x) => [x.name, x.points]), [['TOBI', 184], ['KEMI DROP TA', 100], ['ZED', 0]]);
assert.equal(g.out.rows[0].wins, 3); assert.equal(g.out.rows[0].matches, 4); assert.equal(g.out.rows[0].podiums, 4);
assert.equal(g.out.me.position, 3); assert.equal(g.out.rows[2].me, true); assert.equal(g.out.total, 3);
assert.ok(g.out.resets_in > 0 && g.out.resets_in <= 7 * 86400);
const w = await call(board, { method: 'GET', url: '/api/leaderboard?board=weekly' });
assert.equal(w.out.rows[0].points, 184, 'weekly board too');
assert.deepEqual(w.out.me, {}, 'no me without a wallet');
const lw = await call(board, { method: 'GET', url: '/api/leaderboard?board=lastweek' });
assert.equal(lw.out.rows.length, 0, 'nothing last week');
// A new week: weekly starts at zero, all-time keeps everything.
sql("update lb_weekly set week = week - 7");
assert.equal((await call(board, { method: 'GET', url: '/api/leaderboard?board=weekly' })).out.rows.length, 0, 'fresh week');
assert.equal((await call(board, { method: 'GET', url: '/api/leaderboard?board=lastweek' })).out.rows[0].points, 184, 'last week kept');
assert.equal((await call(board, { method: 'GET', url: '/api/leaderboard?board=global' })).out.rows[0].points, 184);
// Public API keys can't touch it.
assert.match(sql("select has_function_privilege('anon', 'public.lb_record_match(text,jsonb,date,date,integer,integer)', 'execute')"), /f/);
assert.match(sql("select has_function_privilege('anon', 'public.lb_board(date,text,integer)', 'execute')"), /f/);
server.close();
console.log('leaderboard tests passed (real Postgres)');
