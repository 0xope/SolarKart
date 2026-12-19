// Phone wallets WITHOUT the in-app browser, on iPhone: "connect and come back".
// (Android uses the Mobile Wallet Adapter instead: no links, no new tabs. See bridge.js.)
//
// The player is sent to the wallet app with an encrypted request; they tap Approve; the
// wallet opens this site again with the encrypted answer in the address. The wallet app
// always opens that address in a NEW browser tab (Phantom documents this), so the answer
// is read in that new tab: every key it needs is kept in this browser's storage, and the
// other open tabs follow through bridge.js's storage listener.
//
// Protocol: Phantom / Solflare "deeplinks" (docs.phantom.com/phantom-deeplinks,
// docs.solflare.com/solflare/technical/deeplinks). Encryption: x25519 + xsalsa20-poly1305
// (TweetNaCl box), keys and data in base58. Needs window.nacl (vendor/nacl.min.js).
//
// Robustness (each of these broke a real connect):
//  - Every request has its own id in the return PATH: /w/<step>/<wallet>/<id>. Its keys are kept
//    under that id, so a double tap or an old answer arriving late can't be read with the
//    wrong key, and the path survives wallets that glue their answer on with a second "?".
//  - If the answer lands in another browser app (no keys there), we say so and offer to
//    start again from that browser, in one tap.

const STORE = 'solarkart.deeplink.v2';
const KEEP_MS = 30 * 60 * 1000;            // requests older than this are forgotten

const DL_WALLETS = {
  phantom:  { base: 'https://phantom.app/ul/v1',  keyParam: 'phantom_encryption_public_key', name: 'Phantom' },
  solflare: { base: 'https://solflare.com/ul/v1', keyParam: 'solflare_encryption_public_key', name: 'Solflare' },
};

export const supportsDeeplink = (id) => !!DL_WALLETS[id] && !!window.nacl;

// ------------------------------------------------------------------ base58
const ALPHA = '123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz';
export function b58encode(bytes) {
  const d = [];            // base-58 digits, least significant first (none for zero bytes)
  for (const b of bytes) {
    let c = b;
    for (let j = 0; j < d.length; j++) { c += d[j] << 8; d[j] = c % 58; c = (c / 58) | 0; }
    while (c) { d.push(c % 58); c = (c / 58) | 0; }
  }
  let out = '';
  for (let k = 0; k < bytes.length && bytes[k] === 0; k++) out += '1';
  for (let i = d.length - 1; i >= 0; i--) out += ALPHA[d[i]];
  return out;
}
export function b58decode(str) {
  const bytes = [];        // least significant first
  for (const ch of String(str)) {
    let c = ALPHA.indexOf(ch);
    if (c < 0) throw new Error('bad base58');
    for (let j = 0; j < bytes.length; j++) { c += bytes[j] * 58; bytes[j] = c & 0xff; c >>= 8; }
    while (c) { bytes.push(c & 0xff); c >>= 8; }
  }
  for (let k = 0; k < str.length && str[k] === '1'; k++) bytes.push(0);
  return Uint8Array.from(bytes.reverse());
}

// ------------------------------------------------------------------ saved state (this browser)
// { session: {wallet, dappPub, dappSec, shared, session, address} | null,
//   requests: { <id>: {step, wallet, ts, dappPub, dappSec, shared?, pending?} } }
function load() {
  try {
    const s = JSON.parse(localStorage.getItem(STORE) || 'null');
    if (s && typeof s === 'object' && s.requests) return s;
  } catch (_) {}
  return { session: null, requests: {} };
}
function save(s) {
  const now = Date.now();
  for (const [id, r] of Object.entries(s.requests)) if (!r || now - (r.ts || 0) > KEEP_MS) delete s.requests[id];
  try { localStorage.setItem(STORE, JSON.stringify(s)); } catch (_) {}
}
export function clear() {
  try { localStorage.removeItem(STORE); localStorage.removeItem('solarkart.deeplink.v1'); } catch (_) {}
}

/** Signed requests (sign / pay) can be sent for this wallet + address from this browser. */
export function hasSession(walletId, address) {
  const s = load().session;
  return !!(s && s.wallet === walletId && s.session && s.shared && (!address || s.address === address));
}

const newId = () => b58encode(window.nacl.randomBytes(9));
const returnUrl = (step, wallet, id) => `${location.origin}/w/${step}/${wallet}/${id}`;

// One trip to the wallet at a time: a second tap while the wallet app is opening is ignored.
let leavingUntil = 0;
export function busy() { return Date.now() < leavingUntil; }
// Back on the page without an answer (player switched back from the wallet): taps work again.
if (typeof document !== 'undefined' && document.addEventListener) {
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') leavingUntil = 0; });
}
function go(url) {
  leavingUntil = Date.now() + 4000;
  location.href = url;
}

// ------------------------------------------------------------------ requests (leave the page)
/** Step 1: open the wallet app to approve the connection. Must run inside a tap.
 *  cluster: leave it empty (normal). The wallet then connects on whatever network it is
 *  set to; that is fine because the wallet only SIGNS (sign-in, payments) and our server
 *  sends payments on the game's network. Asking for a network the wallet isn't on makes
 *  Solflare refuse ("dapp connection cluster differs from wallet current endpoint").
 *  A cluster is only passed on the one-tap retry after such a refusal. */
export function connect(walletId, cluster = '') {
  if (busy()) return;
  const w = DL_WALLETS[walletId];
  const kp = window.nacl.box.keyPair();
  const id = newId();
  const s = load();
  s.requests[id] = { step: 'connect', wallet: walletId, ts: Date.now(), cluster: cluster || '',
    dappPub: b58encode(kp.publicKey), dappSec: b58encode(kp.secretKey) };
  save(s);
  const q = new URLSearchParams({
    app_url: location.origin,
    dapp_encryption_public_key: b58encode(kp.publicKey),
    redirect_link: returnUrl('connect', walletId, id),
  });
  if (cluster) q.set('cluster', cluster === 'mainnet' ? 'mainnet-beta' : cluster);
  go(`${w.base}/connect?${q}`);
}

function request(method, step, payload, pending) {
  if (busy()) return;
  const s = load();
  const ses = s.session;
  const w = DL_WALLETS[ses && ses.wallet];
  if (!w || !ses.session || !ses.shared) throw new Error('CONNECT YOUR WALLET AGAIN');
  const nonce = window.nacl.randomBytes(24);
  const box = window.nacl.box.after(new TextEncoder().encode(JSON.stringify({ ...payload, session: ses.session })),
    nonce, b58decode(ses.shared));
  const id = newId();
  s.requests[id] = { step, wallet: ses.wallet, ts: Date.now(), shared: ses.shared, pending: pending || {} };
  save(s);
  const q = new URLSearchParams({
    dapp_encryption_public_key: ses.dappPub,
    nonce: b58encode(nonce),
    redirect_link: returnUrl(step, ses.wallet, id),
    payload: b58encode(box),
  });
  go(`${w.base}/${method}?${q}`);
}

/** Step 2: sign the (free) sign-in message. Must run inside a tap. */
export function signMessage(messageText, pending = {}) {
  request('signMessage', 'sign', { message: b58encode(new TextEncoder().encode(messageText)), display: 'utf8' },
    { message: messageText, ...pending });
}

/** Pay: the wallet only SIGNS the transaction; the server sends it on the game's network
 *  (works whatever network the wallet app is set to). Must run inside a tap. */
export function signTransaction(txBytes, pending = {}) {
  request('signTransaction', 'pay', { transaction: b58encode(txBytes) }, { ...pending, mode: 'sign' });
}

/** Pay, second way: the wallet signs AND sends it (used when a wallet can't do the first). */
export function signAndSend(txBytes, pending = {}) {
  request('signAndSendTransaction', 'pay', { transaction: b58encode(txBytes) }, { ...pending, mode: 'send' });
}

// ------------------------------------------------------------------ coming back
/** All query values, even when a wallet glued its answer on with a second "?". */
function returnParams(href) {
  const i = href.indexOf('?');
  const out = {};
  if (i < 0) return out;
  for (const part of href.slice(i + 1).split('#')[0].split(/[?&]/)) {
    if (!part) continue;
    const eq = part.indexOf('=');
    const k = decodeURIComponent((eq < 0 ? part : part.slice(0, eq)).replace(/\+/g, ' '));
    const v = eq < 0 ? '' : decodeURIComponent(part.slice(eq + 1).replace(/\+/g, ' '));
    if (!(k in out)) out[k] = v;
  }
  return out;
}

/** Reads the wallet's answer when this page load is a wallet return (/w/<step>/<wallet>/<id>), and
 *  takes it out of the address bar. Returns null for a normal page load, else
 *  {step, ok, wallet, address?, signature?, transaction?, pending?, error?, retry?}
 *  retry = 'connect': offer "connect again" (from this browser) instead of a dead end. */
export function readReturn() {
  const m = new URL(location.href).pathname.match(/^\/w\/(connect|sign|pay)\/([a-z]{3,20})\/([1-9A-HJ-NP-Za-km-z]{4,40})\/?$/);
  if (!m) return null;
  const [, step, pathWallet, id] = m;
  const p = returnParams(location.href);
  history.replaceState(null, '', '/');

  const s = load();
  const req = s.requests[id];
  if (!req) {
    // No keys for this answer in this browser: it was opened in another browser app, or it
    // is an old answer that was already used.
    return { step, ok: false, wallet: DL_WALLETS[pathWallet] ? pathWallet : '', retry: 'connect',
      error: 'YOUR WALLET OPENED A DIFFERENT BROWSER. CONNECT AGAIN FROM HERE (ONE TAP)' };
  }
  delete s.requests[id];                       // each answer is read once
  const w = DL_WALLETS[req.wallet];
  const out = { step, ok: false, wallet: req.wallet, pending: req.pending };
  if (p.errorCode || p.errorMessage) {
    save(s);
    const msg = String(p.errorMessage || '');
    const cancelled = String(p.errorCode) === '4001' || /reject|cancel|denied|declin/i.test(msg);
    if (cancelled) return { ...out, error: 'YOU CANCELLED IN THE WALLET' };
    if (step === 'connect' && /cluster|endpoint|network/i.test(msg)) {
      // The wallet is on another network than the one asked for: retry once on the other.
      // (No network asked -> the wallet's default, mainnet. So the retry asks for devnet.)
      return { ...out, retry: 'connect', retryCluster: req.cluster ? '' : 'devnet', raw: msg,
        error: 'YOUR WALLET IS ON ANOTHER NETWORK. TAP BELOW TO CONNECT ANYWAY' };
    }
    return { ...out, raw: msg, error: (msg || 'WALLET ERROR').toUpperCase().slice(0, 90) };
  }
  try {
    if (step === 'connect') {
      const walletPub = p[w.keyParam] || p.phantom_encryption_public_key || p.solflare_encryption_public_key;
      if (!walletPub || !p.data || !p.nonce) throw new Error('NO ANSWER FROM THE WALLET');
      const shared = window.nacl.box.before(b58decode(walletPub), b58decode(req.dappSec));
      const d = open(p.data, p.nonce, shared);
      if (!d.public_key || !d.session) throw new Error('NO ACCOUNT');
      s.session = { wallet: req.wallet, dappPub: req.dappPub, dappSec: req.dappSec, shared: b58encode(shared), session: d.session, address: d.public_key };
      save(s);
      return { ...out, ok: true, address: d.public_key };
    }
    if (!p.data || !p.nonce) throw new Error('NO ANSWER FROM THE WALLET');
    const d = open(p.data, p.nonce, b58decode(req.shared));
    save(s);
    if (step === 'pay' && d.transaction) return { ...out, ok: true, address: s.session && s.session.address, transaction: d.transaction };
    if (!d.signature) throw new Error('NO SIGNATURE');
    return { ...out, ok: true, address: s.session && s.session.address, signature: d.signature };
  } catch (e) {
    save(s);
    const why = String((e && e.message) || e).toUpperCase().slice(0, 90);
    return { ...out, retry: step === 'connect' ? 'connect' : '', error: why };
  }
}

function open(data, nonce, shared) {
  const plain = window.nacl.box.open.after(b58decode(data), b58decode(nonce), shared);
  if (!plain) throw new Error('COULD NOT READ THE WALLET ANSWER');
  return JSON.parse(new TextDecoder().decode(plain));
}
