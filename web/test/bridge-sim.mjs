// Runs bridge.js in Node with a fake browser, a fake game iframe and a fake
// Wallet Standard wallet, against the real API code. Run: node test/bridge-sim.mjs
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign as edSign } from 'node:crypto';
process.env.SESSION_SECRET = 'test-secret-test-secret-test-secret-123456';
const { encodeBase58 } = await import('../lib/base58.js');
const apis = {
  '/api/nonce': (await import('../api/nonce.js')).default,
  '/api/login': (await import('../api/login.js')).default,
};

const ORIGIN = 'https://solarkart.vercel.app';
const fromPage = [];
const gameWindow = { postMessage: (s, target) => { assert.equal(target, ORIGIN); fromPage.push(JSON.parse(s)); } };
const win = new EventTarget();
const store = new Map();
Object.assign(globalThis, {
  window: win,
  document: { getElementById: () => ({ contentWindow: gameWindow }) },
  localStorage: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, v), removeItem: (k) => store.delete(k) },
  location: { href: ORIGIN + '/', origin: ORIGIN, host: 'solarkart.vercel.app' },
  history: { replaceState() {} },
});
Object.defineProperty(globalThis, 'navigator', { value: { userAgent: 'Desktop Chrome', platform: 'Win32', maxTouchPoints: 0 }, configurable: true });
win.addEventListener = win.addEventListener.bind(win);
win.dispatchEvent = win.dispatchEvent.bind(win);

// fetch -> real API handlers
globalThis.fetch = async (url, opts = {}) => {
  const path = url.split('?')[0];
  if (path === '/api/balance') return { ok: true, json: async () => ({ sol: 1.5, sga: 42.9, network: 'devnet' }) };
  const res = { statusCode: 0, headers: {}, body: '', setHeader() {}, end(b) { this.body = b; } };
  await apis[path]({ method: opts.method || 'GET', headers: { host: 'solarkart.vercel.app', 'x-forwarded-proto': 'https' },
    body: opts.body ? JSON.parse(opts.body) : undefined }, res);
  return { ok: res.statusCode < 300, json: async () => JSON.parse(res.body) };
};

// A fake Phantom that follows the Wallet Standard
const { privateKey, publicKey } = generateKeyPairSync('ed25519');
const address = encodeBase58(Buffer.from(publicKey.export({ format: 'jwk' }).x, 'base64url'));
let approve = true;
const fakePhantom = {
  name: 'Phantom', icon: 'data:image/svg+xml;base64,AAAA', chains: ['solana:mainnet', 'solana:devnet'], accounts: [],
  features: {
    'standard:connect': { connect: async () => ({ accounts: [{ address, chains: ['solana:devnet'] }] }) },
    'standard:disconnect': { disconnect: async () => {} },
    'standard:events': { on: () => () => {} },
    'solana:signMessage': { signMessage: async ({ message }) => {
      if (!approve) { const e = new Error('User rejected the request.'); e.code = 4001; throw e; }
      return [{ signedMessage: message, signature: new Uint8Array(edSign(null, Buffer.from(message), privateKey)) }];
    } },
  },
};
// wallet announces itself before the page loads (it listens for app-ready)
win.addEventListener('wallet-standard:app-ready', (e) => e.detail.register(fakePhantom));
await import('../bridge.js');

const fromGame = (type, data = {}) => win.dispatchEvent(Object.assign(new Event('message'), {
  source: gameWindow, origin: ORIGIN, data: { source: 'solar-kart', type, data } }));
const wait = (ms = 50) => new Promise((r) => setTimeout(r, ms));
const last = (type) => [...fromPage].reverse().find((m) => m.type === type)?.data;

fromGame('wallet_list'); await wait();
const list = last('wallet_list');
assert.equal(list.wallets.find((w) => w.id === 'phantom').action, 'connect');
assert.equal(list.wallets.find((w) => w.id === 'solflare').action, 'install');
console.log('  ok wallet list: Phantom detected, others need install');

fromGame('wallet_connect', { wallet: 'phantom' }); await wait(300);
let st = last('wallet_state');
assert.equal(st.connected, true); assert.equal(st.address, address); assert.equal(st.sga, 42); assert.equal(st.wallet, 'phantom');
assert.ok(JSON.parse(store.get('solarkart.session.v1')).token.startsWith('v1.'));
console.log('  ok connect + sign-in + balances -> connected, session saved');

fromGame('wallet_disconnect'); await wait();
assert.equal(last('wallet_state').connected, false);
assert.equal(store.has('solarkart.session.v1'), false);
console.log('  ok disconnect clears the session');

approve = false;
fromGame('wallet_connect', { wallet: 'phantom' }); await wait(300);
assert.equal(last('wallet_error').error, 'YOU CANCELLED IN THE WALLET');
assert.equal(last('wallet_state').connected, false);
console.log('  ok cancel in wallet -> clear error, not connected');

fromGame('wallet_connect', { wallet: 'solflare' }); await wait(800);
assert.equal(last('wallet_error').code, 'not_installed');
console.log('  ok desktop without Solflare -> "not installed" + download link');

// foreign messages are ignored
const before = fromPage.length;
win.dispatchEvent(Object.assign(new Event('message'), { source: {}, origin: 'https://evil.example', data: { source: 'solar-kart', type: 'wallet_list' } }));
await wait();
assert.equal(fromPage.length, before);
console.log('  ok messages from other pages are ignored');
console.log('\nbridge simulation passed');
process.exit(0);
