// Android phone browser: Phantom through the Mobile Wallet Adapter (a fake one here).
// One approval signs in, the page never reloads (same tab), a payment is one more approval,
// and a sign-in made in another tab shows up in this one.
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign as edSign } from 'node:crypto';
const ORIGIN = 'https://solarkart.vercel.app';
const store = new Map();
const loc = { href: ORIGIN + '/', origin: ORIGIN, host: 'solarkart.vercel.app' };
const fromPage = [];
const gameWindow = { postMessage: (s) => fromPage.push(JSON.parse(s)) };
const win = new EventTarget();
const el = () => ({ hidden: true, textContent: '', dataset: {}, onclick: null, disabled: false });
const dom = {};
Object.assign(globalThis, {
  window: win, location: loc, history: { replaceState() {} },
  document: { getElementById: (id) => (id === 'game' ? { contentWindow: gameWindow } : (dom[id] ||= el())) },
  localStorage: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) },
});
Object.defineProperty(globalThis, 'navigator', { value: { userAgent: 'Mozilla/5.0 (Linux; Android 14) Chrome/131 Mobile', platform: 'Linux', maxTouchPoints: 5 }, configurable: true });
const { b58encode } = await import('../deeplink.js');
const user = generateKeyPairSync('ed25519');
const address = b58encode(Buffer.from(user.publicKey.export({ format: 'jwk' }).x, 'base64url'));

// fake server
globalThis.fetch = async (url, opt = {}) => {
  const u = new URL(url, ORIGIN);
  const body = opt.body ? JSON.parse(opt.body) : null;
  const reply = (d, status = 200) => ({ ok: status < 300, status, json: async () => d, text: async () => JSON.stringify(d) });
  if (u.pathname === '/api/nonce') return reply({ nonce: 'N1', issuedAt: '2026-12-18T00:00:00Z', network: 'devnet' });
  if (u.pathname === '/api/login') {
    const { checkLogin } = await import('../lib/signin.js');
    // the real server check, except the nonce token (signed by the server's secret)
    const lines = body.message.split('\n');
    const nonceOk = lines.some((l) => l === 'Nonce: N1');
    const { verifySignature } = await import('../lib/signin.js');
    const good = nonceOk && lines[1] === body.address && lines.includes('URI: ' + ORIGIN)
      && verifySignature(body.address, new TextEncoder().encode(body.message), Buffer.from(body.signature, 'base64'));
    void checkLogin;
    return good ? reply({ token: 'TOKEN', expiresAt: Date.now() / 1000 + 3600 }) : reply({ error: 'bad login' }, 401);
  }
  if (u.pathname === '/api/balance') return reply({ sol: 1, sga: 5, network: 'devnet' });
  if (u.pathname === '/api/history') return reply({ claimed: 0, spent: 0, activity: [] });
  if (u.pathname === '/api/shop' && body.action === 'order') return reply({ tx: Buffer.from('unsigned-tx').toString('base64'), order: 'ORD', price: 1 });
  if (u.pathname === '/api/shop' && body.action === 'submit') { submits++; assert.equal(Buffer.from(body.tx, 'base64').toString(), 'signed:unsigned-tx'); return reply({ ok: true, item: 'skin_x', price: 1, signature: 'SIG' }); }
  if (u.pathname === '/api/shop' && body.action === 'pay') return reply({ ok: true, item: 'skin_x', price: 1, signature: body.signature });
  return reply({ error: 'unknown' }, 404);
};

// fake Mobile Wallet Adapter (what vendor/mwa.js registers on Android)
let appTrips = 0; let authorized = false; let submits = 0; let signOnlyBroken = false; let sends = 0;
const account = { address, chains: ['solana:devnet'] };
const mwa = {
  name: 'Mobile Wallet Adapter', icon: '', chains: ['solana:devnet'], accounts: [],
  features: {
    'standard:connect': { connect: async (o) => { if (o && o.silent) { if (!authorized) throw new Error('not authorized'); return { accounts: [account] }; } appTrips++; authorized = true; return { accounts: [account] }; } },
    'solana:signMessage': { signMessage: async () => { appTrips++; throw new Error('not used'); } },
    'solana:signIn': { signIn: async (i) => {
      appTrips++; authorized = true;
      const text = [`${i.domain} wants you to sign in with your Solana account:`, address, '', i.statement, '', `URI: ${i.uri}`, `Version: ${i.version}`, 'Chain ID: devnet', `Nonce: ${i.nonce}`, `Issued At: ${i.issuedAt}`].join('\n');
      const bytes = new TextEncoder().encode(text);
      return [{ account, signedMessage: bytes, signature: new Uint8Array(edSign(null, Buffer.from(bytes), user.privateKey)) }];
    } },
    'solana:signTransaction': { signTransaction: async ({ transaction, chain }) => {
      appTrips++; assert.equal(chain, 'solana:devnet');
      if (signOnlyBroken) throw new Error('Invariant Violation: userKeyString not found ' + address);
      return [{ signedTransaction: new Uint8Array(Buffer.from('signed:' + Buffer.from(transaction).toString())) }];
    } },
    'solana:signAndSendTransaction': { signAndSendTransaction: async ({ transaction, chain }) => {
      appTrips++; sends++; assert.equal(Buffer.from(transaction).toString(), 'unsigned-tx'); assert.equal(chain, 'solana:devnet');
      return [{ signature: new Uint8Array(64).fill(7) }];
    } },
  },
};
await import('../bridge.js');
win.dispatchEvent(Object.assign(new Event('wallet-standard:register-wallet'), { detail: (api) => api.register(mwa) }));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const fromGame = (type, data = {}) => win.dispatchEvent(Object.assign(new Event('message'), { source: gameWindow, origin: ORIGIN, data: { source: 'solar-kart', type, data } }));
const last = (type) => fromPage.filter((m) => m.type === type).at(-1);
await wait(50);

fromGame('wallet_list'); await wait(30);
const list = last('wallet_list').data.wallets;
assert.equal(list.find((w) => w.id === 'phantom').action, 'open_app');
assert.equal(list.find((w) => w.id === 'trust').action, 'open_app');   // others: in-app browser as before
console.log('  ok Android: Phantom / Solflare use the wallet app directly');

fromGame('wallet_connect', { wallet: 'phantom' }); await wait(200);
const st = last('wallet_state').data;
assert.equal(st.connected, true, JSON.stringify(fromPage.map((m) => [m.type, m.data.error || ''])));
assert.equal(st.address, address);
assert.equal(appTrips, 1, 'one trip to the wallet app');
assert.equal(loc.href, ORIGIN + '/', 'same page: no redirect, no new tab');
console.log('  ok one approval in the wallet app = connected + signed in, same tab');

fromGame('shop_purchase', { item_id: 'skin_x' }); await wait(200);
assert.ok(last('shop_result').data.ok, JSON.stringify(last('shop_result')));
assert.equal(appTrips, 2, 'payment = one more approval');
assert.equal(submits, 1, 'wallet signed, OUR server sent it (right network)');
console.log('  ok shop payment: one approval, same tab');

// a wallet that can't "sign only" (the Invariant Violation): falls back to sending it itself
signOnlyBroken = true; const before = fromPage.length;
fromGame('shop_purchase', { item_id: 'skin_x' }); await wait(200);
const r2 = last('shop_result').data;
assert.ok(r2.ok, JSON.stringify(r2));
assert.equal(sends, 1, 'second way used');
assert.ok(!fromPage.slice(before).some((m) => /INVARIANT|USERKEY/i.test(JSON.stringify(m.data))), 'raw wallet error never shown');
console.log('  ok wallet can\'t sign-only -> pays the other way automatically, no raw error shown');
signOnlyBroken = false;

// another tab signs out -> this one follows
store.delete('solarkart.session.v1');
win.dispatchEvent(Object.assign(new Event('storage'), { key: 'solarkart.session.v1' })); await wait(50);
assert.equal(last('wallet_state').data.connected, false);
// another tab signs in -> this one follows
store.set('solarkart.session.v1', JSON.stringify({ wallet: 'phantom', address, token: 'T2', expiresAt: Date.now() / 1000 + 3600 }));
win.dispatchEvent(Object.assign(new Event('storage'), { key: 'solarkart.session.v1' })); await wait(80);
assert.equal(last('wallet_state').data.connected, true);
console.log('  ok signing in / out in another tab updates this tab');
console.log('bridge MWA test passed');
process.exit(0);
