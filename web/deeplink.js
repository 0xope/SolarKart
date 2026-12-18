// Phone wallets WITHOUT the in-app browser: "connect and come back".
//
// On a phone browser (Chrome, Safari...) there is no wallet extension. Instead of reopening
// the whole site inside the wallet's own browser, we send the player to the wallet app with
// a signed request; they tap Approve; the wallet sends them straight back to this site in
// their normal browser, with the answer in the address (encrypted).
//
// Protocol: Phantom / Solflare "deeplinks" (https://docs.phantom.com/phantom-deeplinks).
//   connect -> {public_key, session}    signMessage -> {signature}
//   signAndSendTransaction -> {signature}
// Encryption: x25519 key exchange + xsalsa20-poly1305 (TweetNaCl box), keys in base58.
// Needs window.nacl (vendor/nacl.min.js, loaded by index.html before this module).

const STORE = 'solarkart.deeplink.v1';
const RETURN_PARAM = 'dl';

const DL_WALLETS = {
  phantom:  { base: 'https://phantom.app/ul/v1',  keyParam: 'phantom_encryption_public_key' },
  solflare: { base: 'https://solflare.com/ul/v1', keyParam: 'solflare_encryption_public_key' },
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
// {wallet, dappPub, dappSec, shared?, session?, address?, pending?}
export function load() {
  try { return JSON.parse(localStorage.getItem(STORE) || 'null'); } catch (_) { return null; }
}
function save(s) { try { localStorage.setItem(STORE, JSON.stringify(s)); } catch (_) {} }
export function clear() { try { localStorage.removeItem(STORE); } catch (_) {} }

/** Signed requests (sign / pay) can be sent for this wallet + address from this browser. */
export function hasSession(walletId, address) {
  const s = load();
  return !!(s && s.wallet === walletId && s.session && s.shared && (!address || s.address === address));
}

const returnUrl = (step) => `${location.origin}/?${RETURN_PARAM}=${step}`;

// ------------------------------------------------------------------ requests (leave the page)
/** Step 1: open the wallet app to approve the connection. Must run inside a tap. */
export function connect(walletId, cluster) {
  const w = DL_WALLETS[walletId];
  const kp = window.nacl.box.keyPair();
  save({ wallet: walletId, dappPub: b58encode(kp.publicKey), dappSec: b58encode(kp.secretKey), ts: Date.now() });
  const q = new URLSearchParams({
    app_url: location.origin,
    dapp_encryption_public_key: b58encode(kp.publicKey),
    redirect_link: returnUrl('connect'),
    cluster: cluster === 'mainnet' ? 'mainnet-beta' : (cluster || 'devnet'),
  });
  location.href = `${w.base}/connect?${q}`;
}

function request(method, step, payload, pending) {
  const s = load();
  const w = DL_WALLETS[s && s.wallet];
  if (!w || !s.session || !s.shared) throw new Error('CONNECT YOUR WALLET AGAIN');
  const nonce = window.nacl.randomBytes(24);
  const box = window.nacl.box.after(new TextEncoder().encode(JSON.stringify({ ...payload, session: s.session })),
    nonce, b58decode(s.shared));
  s.pending = { step, ...pending, ts: Date.now() };
  save(s);
  const q = new URLSearchParams({
    dapp_encryption_public_key: s.dappPub,
    nonce: b58encode(nonce),
    redirect_link: returnUrl(step),
    payload: b58encode(box),
  });
  location.href = `${w.base}/${method}?${q}`;
}

/** Step 2: sign the (free) sign-in message. Must run inside a tap. */
export function signMessage(messageText, pending = {}) {
  request('signMessage', 'sign', { message: b58encode(new TextEncoder().encode(messageText)), display: 'utf8' },
    { message: messageText, ...pending });
}

/** Pay: the wallet signs and sends this transaction. Must run inside a tap. */
export function signAndSend(txBytes, pending = {}) {
  request('signAndSendTransaction', 'pay', { transaction: b58encode(txBytes) }, pending);
}

// ------------------------------------------------------------------ coming back
/** Reads the wallet's answer from the address bar (and removes it from the address).
 *  Returns null when this page load is not a wallet return, else
 *  {step, ok, wallet, address?, signature?, pending?, error?}. */
export function readReturn() {
  const url = new URL(location.href);
  const step = url.searchParams.get(RETURN_PARAM);
  if (!step) return null;
  const p = Object.fromEntries(url.searchParams.entries());
  for (const k of [...url.searchParams.keys()]) url.searchParams.delete(k);
  history.replaceState(null, '', url.pathname + url.hash);

  const s = load();
  const w = DL_WALLETS[s && s.wallet];
  const out = { step, ok: false, wallet: s && s.wallet, pending: s && s.pending };
  if (!s || !w) return { ...out, error: 'OPEN THE GAME IN THE SAME BROWSER YOU STARTED IN, THEN CONNECT AGAIN' };
  if (p.errorCode || p.errorMessage) {
    const cancelled = String(p.errorCode) === '4001' || /reject|cancel|denied/i.test(p.errorMessage || '');
    if (s.pending) { delete s.pending; save(s); }
    return { ...out, error: cancelled ? 'YOU CANCELLED IN THE WALLET' : String(p.errorMessage || 'WALLET ERROR').toUpperCase().slice(0, 90) };
  }
  try {
    if (step === 'connect') {
      const walletPub = p[w.keyParam];
      if (!walletPub || !p.data || !p.nonce) throw new Error('NO ANSWER FROM THE WALLET');
      const shared = window.nacl.box.before(b58decode(walletPub), b58decode(s.dappSec));
      const d = open(p.data, p.nonce, shared);
      if (!d.public_key || !d.session) throw new Error('NO ACCOUNT');
      s.shared = b58encode(shared); s.session = d.session; s.address = d.public_key;
      delete s.pending;
      save(s);
      return { ...out, ok: true, address: d.public_key };
    }
    if (!s.shared) throw new Error('CONNECT YOUR WALLET AGAIN');
    const d = open(p.data, p.nonce, b58decode(s.shared));
    const pending = s.pending;
    delete s.pending;
    save(s);
    if (!d.signature) throw new Error('NO SIGNATURE');
    return { ...out, ok: true, address: s.address, signature: d.signature, pending };
  } catch (e) {
    return { ...out, error: String((e && e.message) || e).toUpperCase().slice(0, 90) };
  }
}

function open(data, nonce, shared) {
  const plain = window.nacl.box.open.after(b58decode(data), b58decode(nonce), shared);
  if (!plain) throw new Error('COULD NOT READ THE WALLET ANSWER');
  return JSON.parse(new TextDecoder().decode(plain));
}
