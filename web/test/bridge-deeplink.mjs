// Phone browser, no wallet extension: Phantom "connect and come back" through the real
// bridge.js, start to finish (connect -> sign in -> pay), with a fake wallet app and server.
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign as edSign, webcrypto } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
const self = { crypto: webcrypto };
vm.runInNewContext(readFileSync(new URL('../vendor/nacl.min.js', import.meta.url), 'utf8'), { self, Uint8Array, Float64Array, Uint32Array, Int32Array, Math, Error });
const nacl = self.nacl;
const ORIGIN = 'https://solarkart.vercel.app';

// ---- fake browser (survives "page reloads": each reload imports bridge.js again)
const store = new Map();
const loc = { href: ORIGIN + '/', origin: ORIGIN, host: 'solarkart.vercel.app', get pathname() { return new URL(this.href).pathname; } };
let fromPage = [];
let gameWindow = null;
const win = new EventTarget();
win.nacl = nacl;
const el = () => ({ hidden: true, textContent: '', dataset: {}, onclick: null, disabled: false });
let dom = {};
Object.assign(globalThis, {
  window: win, location: loc,
  history: { replaceState: (_a, _b, u) => { loc.href = new URL(u, loc.href).toString(); } },
  document: { getElementById: (id) => (id === 'game' ? { contentWindow: gameWindow } : (dom[id] ||= el())) },
  localStorage: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) },
});
Object.defineProperty(globalThis, 'navigator', { value: { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0) Mobile Safari', platform: 'iPhone', maxTouchPoints: 5 }, configurable: true });

// ---- fake server
const user = generateKeyPairSync('ed25519');
const b58 = (await import('../deeplink.js')).b58encode;
const b58d = (await import('../deeplink.js')).b58decode;
const address = b58(Buffer.from(user.publicKey.export({ format: 'jwk' }).x, 'base64url'));
const calls = [];
globalThis.fetch = async (url, opt = {}) => {
  const u = new URL(url, ORIGIN);
  const body = opt.body ? JSON.parse(opt.body) : null;
  calls.push([u.pathname, body]);
  const reply = (d, status = 200) => ({ ok: status < 300, status, json: async () => d, text: async () => JSON.stringify(d) });
  if (u.pathname === '/api/nonce') return reply({ nonce: 'N1', issuedAt: '2026-12-18T00:00:00Z', network: 'devnet' });
  if (u.pathname === '/api/login') {
    const { verifySignature } = await import('../lib/signin.js');
    const good = verifySignature(body.address, new TextEncoder().encode(body.message), Buffer.from(body.signature, 'base64'));
    return good ? reply({ token: 'TOKEN', expiresAt: Date.now() / 1000 + 3600 }) : reply({ error: 'bad sig' }, 401);
  }
  if (u.pathname === '/api/balance') return reply({ sol: 1, sga: 5, network: 'devnet' });
  if (u.pathname === '/api/history') return reply({ claimed: 7, spent: 1, activity: [{ kind: 'claim', text: 'CLAIMED TO WALLET', amount: 7, ts: 1, sig: 'x' }] });
  if (u.pathname === '/api/shop' && body.action === 'order') return reply({ tx: Buffer.from('unsigned-tx').toString('base64'), order: 'ORD', price: 1 });
  if (u.pathname === '/api/shop' && body.action === 'submit') { assert.equal(Buffer.from(body.tx, 'base64').toString(), 'signed-tx'); return reply({ ok: true, item: 'skin_x', price: 1, signature: 'SIG' }); }
  if (u.pathname === '/api/shop' && body.action === 'pay') return reply({ ok: true, item: 'skin_x', price: 1, signature: body.signature });
  return reply({ error: 'unknown' }, 404);
};

// ---- fake Phantom
const pkp = nacl.box.keyPair();
let shared = null;
function phantomAnswers(answer, extra = {}) {
  const req = new URL(loc.href);
  assert.equal(req.origin, 'https://phantom.app');
  const back = new URL(req.searchParams.get('redirect_link'));
  if (req.pathname.endsWith('/connect')) shared = nacl.box.before(b58d(req.searchParams.get('dapp_encryption_public_key')), pkp.secretKey);
  let payload = null;
  if (req.searchParams.get('payload')) payload = JSON.parse(new TextDecoder().decode(nacl.box.open.after(b58d(req.searchParams.get('payload')), b58d(req.searchParams.get('nonce')), shared)));
  const a = typeof answer === 'function' ? answer(payload) : answer;
  const nonce = nacl.randomBytes(24);
  back.searchParams.set('nonce', b58(nonce));
  back.searchParams.set('data', b58(nacl.box.after(new TextEncoder().encode(JSON.stringify(a)), nonce, shared)));
  for (const [k, v] of Object.entries(extra)) back.searchParams.set(k, v);
  return { path: req.pathname, back: back.toString(), payload };
}

let n = 0;
async function loadPage(href) {                     // a page load (or reload) of index.html
  loc.href = href; fromPage = []; dom = {};
  gameWindow = { postMessage: (s) => fromPage.push(JSON.parse(s)) };
  await import('../bridge.js?load=' + (++n));
  await wait(60);
}
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const fromGame = (type, data = {}) => win.dispatchEvent(Object.assign(new Event('message'), { source: gameWindow, origin: ORIGIN, data: { source: 'solar-kart', type, data } }));
const last = (type) => fromPage.filter((m) => m.type === type).at(-1);

// 1. picker: Phantom offers the app; tap -> Phantom connect link (no in-app browser)
await loadPage(ORIGIN + '/');
fromGame('wallet_list'); await wait(30);
assert.equal(last('wallet_list').data.wallets.find((w) => w.id === 'phantom').action, 'open_app');
fromGame('wallet_connect', { wallet: 'phantom' }); await wait(800);
assert.ok(loc.href.startsWith('https://phantom.app/ul/v1/connect?'), loc.href);
assert.match(last('wallet_progress').data.text, /COME RIGHT BACK/);
console.log('  ok tap Phantom -> opens the Phantom app to approve (not its browser)');

// 2. approve -> back in the browser: popup asks for the sign-in tap
const c = phantomAnswers({ public_key: address, session: 'S' }, { phantom_encryption_public_key: b58(pkp.publicKey) });
await loadPage(c.back);
assert.equal(loc.href, ORIGIN + '/');
assert.ok(c.back.includes('/w/connect/phantom/'));
assert.equal(dom.wpop.hidden, false);
assert.match(dom.wpopTitle.textContent, /PHANTOM CONNECTED/);
assert.match(dom.wpopBtn.textContent, /SIGN IN/);
await wait(4100);   // (one page instance in this test: let the double-tap guard expire)
dom.wpopBtn.onclick();
assert.ok(loc.href.startsWith('https://phantom.app/ul/v1/signMessage?'), loc.href);
console.log('  ok back in the browser: one tap to sign in (free)');

// 3. sign -> back: logged in, game hears "connected" with balances + history
const s = phantomAnswers((p) => ({ signature: b58(edSign(null, b58d(p.message), user.privateKey)) }));
await loadPage(s.back);
await wait(50);
fromGame('wallet_refresh'); await wait(80);
const st = last('wallet_state').data;
assert.equal(st.connected, true);
assert.equal(st.address, address);
assert.equal(st.wallet_name, 'Phantom');
assert.equal(st.history.claimed, 7);
assert.ok(!('earned' in st) && !('activity' in st), 'no empty placeholders');
console.log('  ok signed in: game shows PHANTOM connected, balances + history');

// 4. buy in the shop: popup -> tap -> Phantom pays -> back -> item unlocked
fromGame('shop_purchase', { item_id: 'skin_x' }); await wait(60);
assert.match(dom.wpopBtn.textContent, /OPEN PHANTOM/);
await wait(4100);
dom.wpopBtn.onclick();
const pay = phantomAnswers((p) => { assert.equal(Buffer.from(b58d(p.transaction)).toString(), 'unsigned-tx'); return { transaction: b58(Buffer.from('signed-tx')) }; });
assert.equal(pay.path, '/ul/v1/signTransaction');
await loadPage(pay.back);
await wait(50);
fromGame('wallet_refresh'); await wait(400);
const sr = last('shop_result');
assert.ok(sr && sr.data.ok && sr.data.item_id === 'skin_x', JSON.stringify(fromPage.map((m) => m.type)));
assert.ok(calls.some(([p, b]) => p === '/api/shop' && b.action === 'submit' && b.order === 'ORD'));
console.log('  ok shop: Phantom signs, our server sends it, item unlocked');

// 5. cancel in Phantom
fromGame('shop_purchase', { item_id: 'skin_y' }); await wait(60);
await wait(4100);
dom.wpopBtn.onclick();
const back = new URL(new URL(loc.href).searchParams.get('redirect_link'));
back.searchParams.set('errorCode', '4001'); back.searchParams.set('errorMessage', 'User rejected');
await loadPage(back.toString());
fromGame('wallet_refresh'); await wait(400);
assert.equal(last('shop_result').data.ok, false);
assert.match(dom.wpopText.textContent, /CANCELLED/);
console.log('  ok cancel in Phantom: told, nothing bought');

// 6. a wallet that can't "sign only": one tap to pay the other way, then it works
fromGame('shop_purchase', { item_id: 'skin_z' }); await wait(60);
await wait(4100);
dom.wpopBtn.onclick();
const broken = new URL(new URL(loc.href).searchParams.get('redirect_link'));
broken.searchParams.set('errorCode', '-32603'); broken.searchParams.set('errorMessage', 'Invariant Violation: userKeyString not found ' + address);
await loadPage(broken.toString());
assert.match(dom.wpopTitle.textContent, /ONE MORE STEP/);
assert.doesNotMatch(dom.wpopText.textContent, /INVARIANT|USERKEY/i);
dom.wpopBtn.onclick(); await wait(120);            // CONTINUE -> new order -> "OPEN PHANTOM"
assert.match(dom.wpopBtn.textContent, /OPEN PHANTOM/);
await wait(4100);
dom.wpopBtn.onclick();
const send2 = phantomAnswers(() => ({ signature: '5'.repeat(88) }));
assert.equal(send2.path, '/ul/v1/signAndSendTransaction');
await loadPage(send2.back);
fromGame('wallet_refresh'); await wait(400);
assert.ok(last('shop_result').data.ok, JSON.stringify(last('shop_result')));
assert.ok(!fromPage.some((m) => /INVARIANT|USERKEY/i.test(JSON.stringify(m.data))), 'raw wallet error never shown');
console.log('  ok wallet can\'t sign-only: one tap, it sends the payment itself, item unlocked');
console.log('bridge deeplink test passed');
process.exit(0);
