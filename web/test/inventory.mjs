// Tests server-side ownership: supabase/inventory.sql + lib/inventory.js + api/inventory.js.
// Needs a local Postgres: TEST_PG="psql -h /tmp -p 5499 -U postgres" (skipped if not set).
import http from 'node:http';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { generateKeyPairSync } from 'node:crypto';
import { encodeBase58 } from '../lib/base58.js';

const PG = process.env.TEST_PG;
if (!PG) { console.log('inventory tests skipped (set TEST_PG to a psql command)'); process.exit(0); }
const [bin, ...pgArgs] = PG.split(' ');
const sql = (q) => execFileSync(bin, [...pgArgs, '-v', 'ON_ERROR_STOP=1', '-qAt', '-c', q], { encoding: 'utf8' }).trim();
const file = (f) => execFileSync(bin, [...pgArgs, '-v', 'ON_ERROR_STOP=1', '-q', '-f', new URL('../supabase/' + f, import.meta.url).pathname]);
sql('drop table if exists owned_items, wallet_history cascade');
file('wallet_history.sql');
file('inventory.sql');

const lit = (v) => (v === null || v === undefined ? 'null' : typeof v === 'number' ? String(v) : `$q$${v}$q$`);
const supa = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    const fn = req.url.split('/').pop();
    const a = JSON.parse(b || '{}');
    const q = `select to_json(public.${fn}(${Object.entries(a).map(([k, v]) => `${k} => ${lit(v)}`).join(', ')}))`;
    try {
      const t = sql(q);
      res.setHeader('content-type', 'application/json'); res.end(t || 'null');
    } catch (e) { res.statusCode = 500; res.end(JSON.stringify({ message: String(e.message).slice(0, 200) })); }
  });
});
await new Promise((r) => supa.listen(0, r));
process.env.SUPABASE_URL = `http://127.0.0.1:${supa.address().port}`;
process.env.SUPABASE_SERVICE_ROLE_KEY = 'svc';
process.env.SESSION_SECRET = 'x'.repeat(40);
process.env.RESULTS_SECRET = 'r'.repeat(32);

const addr = () => encodeBase58(generateKeyPairSync('ed25519').publicKey.export({ format: 'der', type: 'spki' }).subarray(-32));
const { addOwned, getOwned } = await import('../lib/inventory.js');
const { addHistory } = await import('../lib/history.js');
const { default: inventory } = await import('../api/inventory.js');
const { makeSession } = await import('../lib/tokens.js');

async function call(headers, query = {}) {
  const qs = new URLSearchParams(query).toString();
  const req = { method: 'GET', headers, query, url: '/api/inventory' + (qs ? '?' + qs : '') };
  let status = 200, out;
  const res = { setHeader() {}, end(s) { out = JSON.parse(s); }, set statusCode(v) { status = v; }, get statusCode() { return status; } };
  await inventory(req, res);
  return { status, out };
}

const a = addr(), b = addr();
assert.deepEqual(await getOwned(a), [], 'nothing owned yet');
assert.equal(await addOwned(a, 'skin_gold', 'SIG1'), true);
assert.equal(await addOwned(a, 'skin_gold', 'SIG1'), true, 'a repeat is fine');
assert.equal(await addOwned(a, 'upg_red_fury_speed_1', 'SIG2'), true);
assert.equal(await addOwned(a, 'Bad Item!', 'SIG3'), false, 'bad ids are refused');
// a purchase from before the inventory existed (only in the wallet history) still counts
await addHistory(a, 'buy', 'trail_fire', -1, 'SIG0');
await addHistory(a, 'claim', 'CLAIMED TO WALLET', 50, 'SIG9');
assert.deepEqual(await getOwned(a), ['skin_gold', 'trail_fire', 'upg_red_fury_speed_1']);
assert.deepEqual(await getOwned(b), [], 'other wallets own nothing');

// the endpoint: the player (session) ...
let r = await call({ authorization: 'Bearer ' + makeSession(a) });
assert.equal(r.status, 200);
assert.deepEqual(r.out.items, ['skin_gold', 'trail_fire', 'upg_red_fury_speed_1']);
r = await call({});
assert.equal(r.status, 401, 'needs a sign-in');
// ... and the race server (RESULTS_SECRET) for any wallet
r = await call({ authorization: 'Bearer ' + process.env.RESULTS_SECRET }, { wallet: a });
assert.equal(r.status, 200);
assert.equal(r.out.items.length, 3);
r = await call({ authorization: 'Bearer ' + makeSession(b) }, { wallet: a });
assert.equal(r.status, 401, "a player can't read another wallet");
r = await call({ authorization: 'Bearer ' + 'z'.repeat(32) }, { wallet: a });
assert.equal(r.status, 401, 'wrong secret');

supa.close();
console.log('inventory tests passed (real Postgres)');
