// Tests the SERVER-SIDE winnings: api/results.js credits them, api/claim.js pays only those.
// Fake Supabase (same rules as supabase/sga_earnings.sql) + fake Solana RPC, no network.
import http from 'node:http';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import { encodeBase58 } from '../lib/base58.js';

const addr = () => encodeBase58(generateKeyPairSync('ed25519').publicKey.export({ format: 'der', type: 'spki' }).subarray(-32));
// treasury key: 64 bytes (seed + public key), like a wallet export
const tk = generateKeyPairSync('ed25519');
const seed = tk.privateKey.export({ format: 'der', type: 'pkcs8' }).subarray(-32);
const pub = tk.publicKey.export({ format: 'der', type: 'spki' }).subarray(-32);
const treasury = Buffer.concat([seed, pub]);
const mint = addr();

// ---- fake Supabase: sga_* + lb_record_match + wh_* ------------------------------
const bal = new Map();            // wallet -> {pending, earned, claimed}
const credits = new Map();        // match|wallet -> {amount, day}
let failRpc = '';
const B = (w) => { if (!bal.has(w)) bal.set(w, { pending: 0, earned: 0, claimed: 0 }); return bal.get(w); };
const fns = {
  sga_credit_match({ p_match, p_rows, p_daily_cap, p_max }) {
    let credited = 0, skipped = 0, duplicate = 0;
    const today = new Date().toISOString().slice(0, 10);
    for (const r of p_rows) {
      const amt = Math.min(Math.max(r.amount | 0, 0), p_max);
      if (!r.wallet || amt <= 0) { skipped++; continue; }
      if (credits.has(p_match + '|' + r.wallet)) { duplicate++; continue; }
      const n = [...credits.entries()].filter(([k, v]) => k.endsWith('|' + r.wallet) && v.day === today).length;
      if (n >= p_daily_cap) { skipped++; continue; }
      credits.set(p_match + '|' + r.wallet, { amount: amt, day: today });
      const b = B(r.wallet); b.pending += amt; b.earned += amt; credited++;
    }
    return { credited, skipped, duplicate };
  },
  sga_take({ p_wallet, p_max }) { const b = B(p_wallet); const t = Math.min(b.pending, p_max); b.pending -= t; return t; },
  sga_settle({ p_wallet, p_amount, p_ok }) { const b = B(p_wallet); if (p_ok) b.claimed += p_amount; else b.pending += p_amount; return null; },
  sga_get({ p_wallet }) { const b = B(p_wallet); return { ...b }; },
  lb_record_match() { return { ranked: 1 }; },
  wh_add() { return null; },
  wh_get() { return { claimed: 0, spent: 0, activity: [] }; },
};
// TEST_PG="psql -h /tmp -p 5499 -U postgres": run every call on a real Postgres with
// supabase/*.sql loaded, so the SQL itself is tested (else the JS stand-in above).
const PG = process.env.TEST_PG;
const { execFileSync } = await import('node:child_process');
const lit = (v) => (v === null || v === undefined ? 'null' : typeof v === 'boolean' ? String(v)
  : typeof v === 'number' ? String(v) : typeof v === 'object' ? `$q$${JSON.stringify(v)}$q$::jsonb` : `$q$${v}$q$`);
function pgCall(fn, args) {
  const [bin, ...a] = PG.split(' ');
  const q = `select to_json(public.${fn}(${Object.entries(args).map(([k, v]) => `${k} => ${lit(v)}`).join(', ')}))`;
  const t = execFileSync(bin, [...a, '-v', 'ON_ERROR_STOP=1', '-qAt', '-c', q], { encoding: 'utf8' }).trim();
  return t ? JSON.parse(t) : null;
}
if (PG) {
  const [bin, ...a] = PG.split(' ');
  execFileSync(bin, [...a, '-qAt', '-c', 'truncate sga_balances, sga_match_credits']);
  for (const k of Object.keys(fns)) {
    const js = fns[k];
    fns[k] = (args) => (k.startsWith('sga_') ? pgCall(k, args) : js(args));
  }
}
const supa = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    const fn = req.url.split('/').pop();
    if (fn === failRpc) { res.statusCode = 500; return res.end('{"message":"down"}'); }
    const out = fns[fn](JSON.parse(b || '{}'));
    res.setHeader('content-type', 'application/json'); res.end(JSON.stringify(out));
  });
});
await new Promise((r) => supa.listen(0, r));

// ---- fake Solana RPC -------------------------------------------------------------
let sends = 0, failSend = false;
const sol = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    const { id, method } = JSON.parse(b);
    const ctx = { slot: 1 };
    let result;
    if (method === 'getAccountInfo') result = { context: ctx, value: { data: { parsed: { info: { decimals: 6 }, type: 'mint' }, program: 'spl-token' }, executable: false, lamports: 1, owner: 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA', rentEpoch: 0 } };
    else if (method === 'getLatestBlockhash') result = { context: ctx, value: { blockhash: encodeBase58(Buffer.alloc(32, 7)), lastValidBlockHeight: 100 } };
    else if (method === 'sendTransaction') {
      if (failSend) { res.setHeader('content-type', 'application/json'); return res.end(JSON.stringify({ jsonrpc: '2.0', id, error: { code: -32002, message: 'boom' } })); }
      sends++; result = 'SIG' + sends;
    } else if (method === 'getSignatureStatuses') result = { context: ctx, value: [{ slot: 1, confirmations: 1, err: null, confirmationStatus: 'confirmed' }] };
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ jsonrpc: '2.0', id, result }));
  });
});
await new Promise((r) => sol.listen(0, r));

process.env.SESSION_SECRET = 'x'.repeat(40);
process.env.SOLANA_RPC_URL = `http://127.0.0.1:${sol.address().port}`;
process.env.SGA_MINT_ADDRESS = mint;
process.env.TREASURY_SECRET_KEY = JSON.stringify(Array.from(treasury));
process.env.SUPABASE_URL = `http://127.0.0.1:${supa.address().port}`;
process.env.SUPABASE_SERVICE_ROLE_KEY = 'service';
process.env.RESULTS_SECRET = 'r'.repeat(32);
process.env.CLAIM_MAX = '1000';
process.env.CLAIM_COOLDOWN_S = '0';
process.env.LB_DAILY_MATCHES = '3';

const { default: claim } = await import('../api/claim.js');
const { default: results } = await import('../api/results.js');
const { default: history } = await import('../api/history.js');
const { makeSession } = await import('../lib/tokens.js');
const { matchSga } = await import('../lib/earnings.js');

async function call(handler, headers, body, method = 'POST') {
  const req = { method, headers, body, url: '/x', query: {} };
  let status = 200, out;
  const res = { setHeader() {}, end(s) { out = JSON.parse(s); }, set statusCode(v) { status = v; }, get statusCode() { return status; } };
  await handler(req, res);
  return { status, out };
}
const auth = (w) => ({ authorization: 'Bearer ' + makeSession(w) });
const rs = { authorization: 'Bearer ' + process.env.RESULTS_SECRET };

const a = addr(), b = addr(), c = addr(), d = addr();
// matchSga rules
assert.equal(matchSga({ fin: true, place: 1, grab: 10 }, 3), 60);
assert.equal(matchSga({ fin: true, place: 5, grab: 0 }, 3), 10);
assert.equal(matchSga({ fin: true, place: 1, grab: 99999 }, 3), 50 + 65 * 3, 'pickups capped per lap');
assert.equal(matchSga({ fin: false, place: 2 }, 3), 0, 'did not finish');
assert.equal(matchSga({ fin: true, place: 1, review: true }, 3), 0, 'anti-cheat flag');
assert.equal(matchSga({ fin: true, place: 1, left: true }, 3), 0, 'left');

// 1. nothing won yet: nothing to claim, whatever the game sends
let r = await call(claim, auth(a), { coins: 999999 });
assert.equal(r.status, 400, 'no winnings = nothing to claim (body ignored)');
assert.equal(sends, 0);

// 2. results from the race server credit winnings
r = await call(results, {}, { match: 'm-000001', rows: [{ wallet: a, place: 1, fin: true }] });
assert.equal(r.status, 401, 'only the race server can post results');
const match1 = { match: 'm-000001', laps: 3, rows: [
  { wallet: a, name: 'A', place: 1, pts: 10, fin: true, grab: 12 },
  { wallet: b, name: 'B', place: 2, pts: 8, fin: true, grab: 5, review: true },
  { wallet: c, name: 'C', place: 3, pts: 6, fin: false, left: true },
  { wallet: d, name: 'D', place: 4, pts: 4, fin: true },
] };
r = await call(results, rs, match1);
assert.equal(r.status, 200, JSON.stringify(r.out));
const G = (w) => fns.sga_get({ p_wallet: w });
assert.equal(G(a).pending, 62, '1st + 12 pickups');
assert.equal(G(b).pending, 0, 'flagged player gets nothing');
assert.equal(G(c).pending, 0, 'left: nothing');
assert.equal(G(d).pending, 10, '4th: 10');
r = await call(results, rs, match1);
assert.equal(G(a).pending, 62, 'same match twice is paid once');

// 3. history shows pending
r = await call(history, auth(a), undefined, 'GET');
assert.equal(r.out.pending, 62);

// 4. claim pays exactly the server amount, once
r = await call(claim, auth(a), { coins: 999999 });
assert.equal(r.status, 200, JSON.stringify(r.out));
assert.equal(r.out.amount, 62, 'pays what the server credited, not what the game asked');
assert.equal(G(a).pending, 0);
assert.equal(G(a).claimed, 62);
r = await call(claim, auth(a), {});
assert.equal(r.status, 400, 'second claim: nothing left');
assert.equal(sends, 1);

// 5. failed transfer puts the SGA back
failSend = true;
r = await call(claim, auth(d), {});
assert.equal(r.status, 502);
assert.equal(G(d).pending, 10, 'refunded after a failed send');
failSend = false;
r = await call(claim, auth(d), {});
assert.equal(r.status, 200);
assert.equal(r.out.amount, 10);

// 6. two claims at the same time can't both take the same SGA
await call(results, rs, { match: 'm-000002', laps: 3, rows: [{ wallet: a, place: 2, fin: true, grab: 0 }] });
const [x, y] = await Promise.all([call(claim, auth(a), {}), call(claim, auth(a), {})]);
assert.equal([x, y].filter((q) => q.status === 200).reduce((s, q) => s + q.out.amount, 0), 30, 'paid once in total');

// 7. daily cap of paid matches per wallet (LB_DAILY_MATCHES = 3)
for (let i = 3; i <= 6; i++) await call(results, rs, { match: 'm-00000' + i, laps: 3, rows: [{ wallet: a, place: 3, fin: true }] });
assert.equal(G(a).earned, 62 + 30 + 20, 'only 3 paid matches a day');

// 8. storage down: claim refuses cleanly, results ask the race server to retry
failRpc = 'sga_take';
r = await call(claim, auth(b), {});
assert.equal(r.status, 502);
failRpc = 'sga_credit_match';
r = await call(results, rs, { match: 'm-000099', laps: 3, rows: [{ wallet: b, place: 1, fin: true }] });
assert.equal(r.status, 502, 'race server retries the result');
failRpc = '';

supa.close(); sol.close();
console.log('claim / earnings tests passed' + (PG ? ' (real Postgres)' : ''));
