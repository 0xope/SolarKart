// Tests api/results.js + api/leaderboard.js against a fake Upstash Redis (REST pipeline).
import http from 'node:http';
import assert from 'node:assert/strict';
import { Keypair } from '@solana/web3.js';

const kv = new Map();         // key -> string | Map (hash) | Map (zset member -> score)
const z = (k) => { if (!kv.has(k)) kv.set(k, new Map()); return kv.get(k); };
function run([cmd, ...a]) {
  switch (cmd) {
    case 'SET': { if (a.includes('NX') && kv.has(a[0])) return null; kv.set(a[0], a[1]); return 'OK'; }
    case 'INCR': { const v = Number(kv.get(a[0]) || 0) + 1; kv.set(a[0], String(v)); return v; }
    case 'EXPIRE': return 1;
    case 'HSET': z(a[0]).set(a[1], a[2]); return 1;
    case 'HINCRBY': { const h = z(a[0]); const v = Number(h.get(a[1]) || 0) + Number(a[2]); h.set(a[1], String(v)); return v; }
    case 'HMGET': { const h = kv.get(a[0]) || new Map(); return a.slice(1).map((f) => h.get(f) ?? null); }
    case 'ZINCRBY': { const s = z(a[0]); const v = Number(s.get(a[2]) || 0) + Number(a[1]); s.set(a[2], v); return String(v); }
    case 'ZCARD': return (kv.get(a[0]) || new Map()).size;
    case 'ZSCORE': { const v = (kv.get(a[0]) || new Map()).get(a[1]); return v === undefined ? null : String(v); }
    case 'ZREVRANGE': case 'ZREVRANK': {
      const s = [...(kv.get(a[0]) || new Map()).entries()].sort((x, y) => y[1] - x[1] || (x[0] < y[0] ? 1 : -1));
      if (cmd === 'ZREVRANK') { const i = s.findIndex((e) => e[0] === a[1]); return i < 0 ? null : i; }
      return s.slice(Number(a[1]), Number(a[2]) + 1).flatMap(([m, v]) => [m, String(v)]);
    }
  }
  return { error: 'unknown ' + cmd };
}
const server = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    assert.equal(req.headers.authorization, 'Bearer tok');
    res.end(JSON.stringify(JSON.parse(b).map((c) => { const r = run(c); return r && r.error ? r : { result: r }; })));
  });
});
await new Promise((r) => server.listen(0, r));
process.env.KV_REST_API_URL = `http://127.0.0.1:${server.address().port}`;
process.env.KV_REST_API_TOKEN = 'tok';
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
  { wallet: A, name: 'kemi!!', place: 1, pts: 100, fin: true },
  { wallet: B, name: 'tobi', place: 2, pts: 84, fin: true },
  { wallet: C, name: 'zed', place: 3, pts: 0, fin: false, left: true },
  { wallet: 'not-a-wallet', name: 'guest', place: 4, pts: 50, fin: true },
]);
assert.equal(r.status, 200); assert.equal(r.out.ranked, 3, 'guest without wallet not ranked');
assert.equal((await match('m-000001', [{ wallet: A, place: 1, pts: 100, fin: true }])).out.duplicate, true, 'retry counted once');
assert.equal((await match('m-000002', [{ wallet: A, place: 1, pts: 999, fin: true }], { private: true })).out.ranked, 0, 'private not ranked');
await match('m-000003', [{ wallet: B, name: 'tobi', place: 1, pts: 999, fin: true }]);      // capped at 100
await match('m-000004', [{ wallet: B, name: 'tobi', place: 1, pts: 100, fin: true, review: true }]);   // review = 0
r = await match('m-000005', [{ wallet: B, name: 'tobi', place: 1, pts: 100, fin: true }]);   // 4th today: over the cap of 3
assert.equal(r.out.rows[0].capped, true);

let g = await call(board, { method: 'GET', url: `/api/leaderboard?board=global&me=${C}` });
assert.equal(g.status, 200, JSON.stringify(g.out));
assert.deepEqual(g.out.rows.map((x) => [x.name, x.points]), [['TOBI', 184], ['KEMI', 100], ['ZED', 0]]);
assert.equal(g.out.rows[0].wins, 3); assert.equal(g.out.rows[0].matches, 4);
assert.equal(g.out.me.position, 3); assert.equal(g.out.rows[2].me, true);
assert.ok(g.out.resets_in > 0 && g.out.resets_in <= 7 * 86400);
const w = await call(board, { method: 'GET', url: '/api/leaderboard?board=weekly' });
assert.equal(w.out.rows[0].points, 184, 'weekly board too');
const lw = await call(board, { method: 'GET', url: '/api/leaderboard?board=lastweek' });
assert.equal(lw.out.rows.length, 0, 'nothing last week');
server.close();
console.log('leaderboard tests passed');
