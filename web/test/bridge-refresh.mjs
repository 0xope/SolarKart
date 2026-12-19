// Page refresh with a saved sign-in: the player must stay connected, even when the
// wallet refuses to reconnect silently (many do until the player clicks).
// Run: node test/bridge-refresh.mjs
import assert from 'node:assert/strict';
process.env.SESSION_SECRET = 'test-secret-test-secret-test-secret-123456';
const { makeSession } = await import('../lib/tokens.js');

const ORIGIN = 'https://solarkart.vercel.app';
const ADDRESS = '7F3kQm2vXbN8rTz4WcLpYh6Ds1Ae9a2QxYz1234567';
const fromPage = [];
const gameWindow = { postMessage: (s) => fromPage.push(JSON.parse(s)) };
const win = new EventTarget();
const store = new Map();
const token = makeSession(ADDRESS);
store.set('solarkart.session.v1', JSON.stringify({ wallet: 'phantom', address: ADDRESS, token, expiresAt: Math.floor(Date.now() / 1000) + 7 * 86400 }));
Object.assign(globalThis, {
  window: win,
  document: { getElementById: () => ({ contentWindow: gameWindow }) },
  localStorage: { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, v), removeItem: (k) => store.delete(k) },
  location: { href: ORIGIN + '/', origin: ORIGIN, host: 'solarkart.vercel.app' },
  history: { replaceState() {} },
  fetch: async (u) => ({ ok: true, json: async () => (
    String(u).startsWith('/api/inventory') ? { items: ['skin_gold', 'upg_red_fury_speed_2'] }
      : String(u).startsWith('/api/history') ? { claimed: 0, spent: 0, pending: 42, activity: [] }
        : { sol: 1, sga: 7, network: 'devnet' }) }),
});
Object.defineProperty(globalThis, 'navigator', { value: { userAgent: 'Desktop Chrome', platform: 'Win32', maxTouchPoints: 0 }, configurable: true });

// Phantom that is installed but refuses a silent reconnect.
let silentCalls = 0;
const fakePhantom = {
  name: 'Phantom', icon: '', chains: ['solana:mainnet'], accounts: [],
  features: {
    'standard:connect': { connect: async (o) => {
      if (o?.silent) { silentCalls++; throw new Error('User must approve'); }
      return { accounts: [{ address: ADDRESS, chains: ['solana:mainnet'] }] };
    } },
    'standard:disconnect': { disconnect: async () => {} },
    'standard:events': { on: () => () => {} },
    'solana:signMessage': { signMessage: async () => { throw new Error('not used'); } },
  },
};
win.addEventListener('wallet-standard:app-ready', (e) => e.detail.register(fakePhantom));
await import('../bridge.js');

const fromGame = (type, data = {}) => win.dispatchEvent(Object.assign(new Event('message'), {
  source: gameWindow, origin: ORIGIN, data: { source: 'solar-kart', type, data } }));
const wait = (ms = 60) => new Promise((r) => setTimeout(r, ms));
const last = (type) => [...fromPage].reverse().find((m) => m.type === type)?.data;

fromGame('wallet_refresh'); await wait();
const st = last('wallet_state');
assert.equal(st.connected, true, 'still signed in after refresh');
assert.equal(st.address, ADDRESS);
assert.equal(st.wallet, 'phantom');
assert.equal(st.sga, 7);
assert.ok(silentCalls >= 1, 'tried a quiet reconnect');
assert.deepEqual(st.owned, ['skin_gold', 'upg_red_fury_speed_2'], 'owned list from the server reaches the game');
assert.equal(st.pending, 42, 'server winnings reach the game');
assert.ok(store.has('solarkart.session.v1'), 'session kept');
console.log('  ok refresh with saved sign-in -> still connected (wallet refused silent reconnect)');

// A signature later reattaches the wallet with one click.
const adapter = await window.solarKartEnsureWallet();
assert.ok(adapter);
console.log('  ok ensureWallet() reattaches the wallet when a signature is needed');

fromGame('wallet_disconnect'); await wait();
assert.equal(last('wallet_state').connected, false);
assert.equal(store.has('solarkart.session.v1'), false);
console.log('  ok disconnect after refresh signs out');
console.log('\nbridge refresh test passed');
process.exit(0);
