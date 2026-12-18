// Desktop Chrome with the Backpack extension, whose link to this site went stale:
// "invariant violation: UserKeyring not found <id>" on every payment (Imran, 18 Dec).
// The page must repair the link (disconnect + connect once) and finish the payment, or
// explain clearly when the wallet is on another account.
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
Object.defineProperty(globalThis, 'navigator', { value: { userAgent: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/131', platform: 'Win32', maxTouchPoints: 0 }, configurable: true });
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
  if (u.pathname === '/api/shop' && body.action === 'submit') { submits++; void 0; assert.equal(Buffer.from(body.tx, 'base64').toString(), 'signed:unsigned-tx'); return reply({ ok: true, item: 'skin_x', price: 1, signature: 'SIG' }); }
  if (u.pathname === '/api/shop' && body.action === 'pay') return reply({ ok: true, item: 'skin_x', price: 1, signature: body.signature });
  return reply({ error: 'unknown' }, 404);
};


let linkStale = true; let disconnects = 0; let connects = 0; let signs = 0; let walletAccount = address;
const other = 'Gh9ZwEmdLJ8DscKNTkTqPbNwLNNBjuSzaG9Vp2KGtKJr';
const backpack = {
  name: 'Backpack', icon: '', chains: ['solana:devnet'], accounts: [],
  features: {
    'standard:connect': { connect: async (o) => { connects++; if (o && o.silent && linkStale) return { accounts: [{ address, chains: ['solana:devnet'] }] }; return { accounts: [{ address: walletAccount, chains: ['solana:devnet'] }] }; } },
    'standard:disconnect': { disconnect: async () => { disconnects++; linkStale = false; } },
    'solana:signMessage': { signMessage: async ({ message }) => [{ signature: new Uint8Array(edSign(null, Buffer.from(message), user.privateKey)) }] },
    'solana:signTransaction': { signTransaction: async ({ transaction }) => {
      signs++;
      if (linkStale) throw new Error('invariant violation: UserKeyring not found b887ec69-7372-4456-992b-dccf01c82d0a');
      return [{ signedTransaction: new Uint8Array(Buffer.from('signed:' + Buffer.from(transaction).toString())) }];
    } },
    'solana:signAndSendTransaction': { signAndSendTransaction: async () => { if (linkStale) throw new Error('invariant violation: UserKeyring not found b887ec69'); return [{ signature: new Uint8Array(64).fill(7) }]; } },
  },
};
let submits = 0;
const realFetch = globalThis.fetch;
globalThis.fetch = async (url, opt = {}) => {
  const u = new URL(url, ORIGIN);
  const b = opt.body ? JSON.parse(opt.body) : null;
  if (u.pathname === '/api/shop' && b.action === 'submit') { submits++; return { ok: true, status: 200, json: async () => ({ ok: true, price: 1, signature: 'SIG' }), text: async () => JSON.stringify({ ok: true, price: 1, signature: 'SIG' }) }; }
  return realFetch(url, opt);
};
// already signed in earlier (saved session), like Imran
store.set('solarkart.session.v1', JSON.stringify({ wallet: 'backpack', address, token: 'TOKEN', expiresAt: Date.now() / 1000 + 3600 }));
await import('../bridge.js');
win.dispatchEvent(Object.assign(new Event('wallet-standard:register-wallet'), { detail: (api) => api.register(backpack) }));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const fromGame = (type, data = {}) => win.dispatchEvent(Object.assign(new Event('message'), { source: gameWindow, origin: ORIGIN, data: { source: 'solar-kart', type, data } }));
const last = (type) => fromPage.filter((m) => m.type === type).at(-1);
await wait(300);

fromGame('shop_purchase', { item_id: 'skin_x' }); await wait(300);
let r = last('shop_result').data;
assert.ok(r.ok, JSON.stringify(r));
assert.equal(disconnects, 1, 'stale link dropped once');
assert.equal(submits, 1, 'paid after the repair (wallet signed, server sent)');
assert.ok(fromPage.some((m) => m.type === 'shop_progress' && /RECONNECTING/.test(m.data.text)), 'player told what is happening');
assert.ok(!fromPage.some((m) => /KEYRING|INVARIANT/i.test(JSON.stringify(m.data))), 'raw error never shown');
console.log('  ok Backpack "UserKeyring not found": link repaired automatically, payment done');

// next purchase: no repair needed
const d0 = disconnects;
fromGame('shop_purchase', { item_id: 'skin_y' }); await wait(200);
assert.ok(last('shop_result').data.ok && disconnects === d0, 'no extra reconnect');
console.log('  ok next purchase: straight through');

// stale again, and the wallet reconnects on ANOTHER account: clear instruction, nothing paid
linkStale = true; walletAccount = other; const s0 = submits;
fromGame('shop_purchase', { item_id: 'skin_z' }); await wait(300);
r = last('shop_result').data;
assert.ok(!r.ok && /SWITCH IT TO/.test(r.error) && r.error.includes(address.slice(0, 4)), r.error);
assert.equal(submits, s0, 'nothing paid from the wrong account');
console.log('  ok wallet on another account: "' + r.error + '"');
console.log('bridge repair test passed');
process.exit(0);
