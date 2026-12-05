// Phone browser with no wallet: picking Phantom must open the site inside the Phantom app.
import assert from 'node:assert/strict';
const ORIGIN = 'https://solarkart.vercel.app';
const fromPage = [];
const gameWindow = { postMessage: (s) => fromPage.push(JSON.parse(s)) };
const win = new EventTarget();
const loc = { href: ORIGIN + '/', origin: ORIGIN, host: 'solarkart.vercel.app' };
Object.assign(globalThis, {
  window: win, location: loc, history: { replaceState() {} },
  document: { getElementById: () => ({ contentWindow: gameWindow }) },
  localStorage: { getItem: () => null, setItem() {}, removeItem() {} },
});
Object.defineProperty(globalThis, 'navigator', { value: { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0)', platform: 'iPhone', maxTouchPoints: 5 }, configurable: true });
await import('../bridge.js');
const fromGame = (type, data = {}) => win.dispatchEvent(Object.assign(new Event('message'), { source: gameWindow, origin: ORIGIN, data: { source: 'solar-kart', type, data } }));
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
fromGame('wallet_list'); await wait(50);
assert.ok(fromPage.at(-1).data.wallets.every((w) => w.action === 'open_app'));
fromGame('wallet_connect', { wallet: 'phantom' }); await wait(1200);
assert.equal(loc.href, 'https://phantom.app/ul/browse/' + encodeURIComponent(ORIGIN + '/?connect=phantom') + '?ref=' + encodeURIComponent(ORIGIN));
console.log('  ok phone: every wallet shows OPEN APP; Phantom link =', loc.href);
process.exit(0);
