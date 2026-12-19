// Solar Kart web bridge: the game (Godot, in the iframe) asks, this page does the wallet work.
// No dependencies. Wallets are found through the Wallet Standard (how Phantom, Solflare,
// Backpack, OKX and Trust announce themselves to websites), with the older injected
// providers as a fallback.
//
// Game -> page   {source: "solar-kart", type, data}
//   wallet_list                      -> wallet_list {wallets: [{id, name, action, icon}], mobile}
//   wallet_connect {wallet}          -> wallet_progress {stage, text} ... then wallet_state or wallet_error
//   wallet_disconnect | wallet_refresh -> wallet_state
// Page -> game   JSON string {source: "solar-kart-web", type, data}
//
// Phone browsers have no wallet extensions. There:
//   Android, Phantom / Solflare: Solana Mobile Wallet Adapter (vendor/mwa.js). The wallet app
//     opens on top of the browser; the player approves once (connect + sign-in together) and
//     the wallet closes, back to the SAME tab. No reload, no extra tab.
//   iPhone, Phantom / Solflare: "connect and come back" (deeplink.js). The wallet answers in a
//     NEW tab (Phantom always does that); every open tab picks the sign-in up (storage event).
//   Other wallets: this site reopens inside that wallet's app (its in-app browser).
import * as DL from './deeplink.js';

const GAME_SOURCE = 'solar-kart';
const PAGE_SOURCE = 'solar-kart-web';
const SESSION_KEY = 'solarkart.session.v1';
const enc = encodeURIComponent;

const WALLETS = [
  { id: 'phantom', name: 'Phantom', match: /phantom/i, mwa: true,
    install: 'https://phantom.com/download',
    browse: (u) => `https://phantom.app/ul/browse/${enc(u)}?ref=${enc(location.origin)}`,
    injected: () => window.phantom?.solana?.isPhantom ? window.phantom.solana : null },
  { id: 'solflare', name: 'Solflare', match: /solflare/i, mwa: true,
    install: 'https://solflare.com/download',
    browse: (u) => `https://solflare.com/ul/v1/browse/${enc(u)}?ref=${enc(location.origin)}`,
    injected: () => window.solflare?.isSolflare ? window.solflare : null },
  { id: 'backpack', name: 'Backpack', match: /backpack/i,
    install: 'https://backpack.app/downloads',
    browse: (u) => `https://backpack.app/ul/browse/${enc(u)}?ref=${enc(location.origin)}`,
    injected: () => window.backpack?.isBackpack ? window.backpack : null },
  { id: 'okx', name: 'OKX Wallet', match: /okx/i,
    install: 'https://web3.okx.com/download',
    browse: (u) => `https://web3.okx.com/download?deeplink=${enc('okx://wallet/dapp/url?dappUrl=' + enc(u))}`,
    injected: () => window.okxwallet?.solana || null },
  { id: 'trust', name: 'Trust Wallet', match: /trust/i,
    install: 'https://trustwallet.com/download',
    browse: (u) => `https://link.trustwallet.com/open_url?coin_id=501&url=${enc(u)}`,
    injected: () => window.trustwallet?.solana || null },
];

// ------------------------------------------------------------------ Wallet Standard registry
const standardWallets = [];
const registryApi = {
  register(...wallets) {
    for (const w of wallets) if (!standardWallets.includes(w)) standardWallets.push(w);
    return () => {};
  },
};
window.addEventListener('wallet-standard:register-wallet', (e) => {
  try { e.detail(registryApi); } catch (_) { /* a broken wallet must not break the page */ }
});
window.dispatchEvent(new CustomEvent('wallet-standard:app-ready', { detail: registryApi }));

const isSolanaStandard = (w) =>
  !!w?.features?.['standard:connect'] && !!w?.features?.['solana:signMessage'] &&
  (w.chains || []).some((c) => String(c).startsWith('solana:'));

// Android browsers: Solana Mobile Wallet Adapter registers itself as this standard wallet.
const MWA_NAME = 'Mobile Wallet Adapter';
const mwaWallet = () => standardWallets.find((w) => w.name === MWA_NAME && isSolanaStandard(w)) || null;
const isAndroid = () => /android/i.test(navigator.userAgent);

// ------------------------------------------------------------------ one wrapper for both wallet kinds
/** The wallet's own adapter (extension / in-app browser), or on Android the Mobile Wallet
 *  Adapter for wallets that support it. */
function adapterFor(def) {
  const own = ownAdapterFor(def);
  if (own) return own;
  const m = def.mwa ? mwaWallet() : null;
  return m ? standardAdapter(m, 'mwa') : null;
}

/** Only the wallet's own adapter: an extension, or being inside the wallet's app. */
function ownAdapterFor(def) {
  const std = standardWallets.find((w) => w.name !== MWA_NAME && def.match.test(w.name || '') && isSolanaStandard(w));
  if (std) return standardAdapter(std, 'standard');
  return injectedAdapter(def);
}

function standardAdapter(std, kind) {
  {
    let account = null;
    return {
      kind,
      // Connect + sign-in in ONE approval (Mobile Wallet Adapter: one trip to the wallet app).
      signIn: kind === 'mwa' && std.features['solana:signIn'] ? async (input) => {
        const out = await std.features['solana:signIn'].signIn(input);
        const first = Array.isArray(out) ? out[0] : out;
        if (!first || !first.account) throw new Error('NO_ACCOUNT');
        account = first.account;
        return { address: first.account.address, message: first.signedMessage, signature: first.signature };
      } : null,
      icon: typeof std.icon === 'string' ? std.icon : '',
      async connect(silent) {
        const r = await std.features['standard:connect'].connect(silent ? { silent: true } : undefined);
        const accs = (r?.accounts?.length ? r.accounts : std.accounts) || [];
        account = accs.find((a) => (a.chains || []).some((c) => String(c).startsWith('solana:'))) || accs[0] || null;
        if (!account) throw new Error('NO_ACCOUNT');
        return account.address;
      },
      async signMessage(bytes) {
        const out = await std.features['solana:signMessage'].signMessage({ account, message: bytes });
        const first = Array.isArray(out) ? out[0] : out;
        return first.signature;
      },
      // Sign only; our server sends it on the game's network (see shopPurchase).
      signTransaction: std.features['solana:signTransaction'] ? async (bytes, chain) => {
        const out = await std.features['solana:signTransaction'].signTransaction({ account, transaction: bytes, chain });
        const first = Array.isArray(out) ? out[0] : out;
        return first.signedTransaction;   // Uint8Array
      } : null,
      async signAndSendTransaction(bytes, chain) {
        const f = std.features['solana:signAndSendTransaction'];
        if (!f) throw new Error('THIS WALLET CANNOT PAY HERE. UPDATE IT OR USE PHANTOM');
        const out = await f.signAndSendTransaction({ account, transaction: bytes, chain });
        const first = Array.isArray(out) ? out[0] : out;
        return first.signature;        // Uint8Array
      },
      async disconnect() {
        try { await std.features['standard:disconnect']?.disconnect(); } catch (_) {}
      },
      onChange(cb) {
        try { return std.features['standard:events']?.on('change', (p) => { if (p.accounts) cb(p.accounts[0]?.address || null); }); }
        catch (_) { return null; }
      },
    };
  }
}

function injectedAdapter(def) {
  const p = def.injected();
  if (p) {
    return {
      kind: 'injected',
      icon: '',
      async connect(silent) {
        const r = await p.connect(silent ? { onlyIfTrusted: true } : undefined);
        const pk = r?.publicKey || p.publicKey;
        if (!pk) throw new Error('NO_ACCOUNT');
        return pk.toString();
      },
      async signMessage(bytes) {
        const r = await p.signMessage(bytes, 'utf8');
        return r?.signature || r;
      },
      async signAndSendTransaction() { throw new Error('UPDATE YOUR WALLET APP TO PAY WITH SGA'); },
      async disconnect() { try { await p.disconnect(); } catch (_) {} },
      onChange(cb) {
        try { p.on('accountChanged', (pk) => cb(pk ? pk.toString() : null)); } catch (_) {}
        return null;
      },
    };
  }
  return null;
}

/** Wallets can register a moment after the page loads: wait a little for the one we need. */
async function waitForAdapter(def, ms = 2500) {
  const t0 = Date.now();
  for (;;) {
    const a = adapterFor(def);
    if (a || Date.now() - t0 > ms) return a;
    await new Promise((r) => setTimeout(r, 150));
  }
}

// ------------------------------------------------------------------ helpers
const isMobile = () =>
  /Android|iPhone|iPad|iPod/i.test(navigator.userAgent) ||
  (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);

// (a wallet extension or the wallet's in-app browser; the Android adapter doesn't count)
const anyWalletPresent = () => WALLETS.some((d) => ownAdapterFor(d));

function loadSession() {
  try {
    const s = JSON.parse(localStorage.getItem(SESSION_KEY) || 'null');
    if (s && s.token && s.address && s.wallet && s.expiresAt > Date.now() / 1000 + 60) return s;
  } catch (_) {}
  return null;
}
function saveSession(s) { try { localStorage.setItem(SESSION_KEY, JSON.stringify(s)); } catch (_) {} }
function clearSession() { try { localStorage.removeItem(SESSION_KEY); } catch (_) {} }

function bytesToBase64(bytes) {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s);
}

function errorText(e) {
  const m = String(e?.message || e || '');
  if (e?.code === 4001 || /reject|denied|cancel|declin/i.test(m)) return 'YOU CANCELLED IN THE WALLET';
  if (m === 'NO_ACCOUNT') return 'NO SOLANA ACCOUNT IN THIS WALLET';
  if (/fetch|network|Failed/i.test(m)) return 'NO CONNECTION. CHECK YOUR INTERNET';
  return m ? m.toUpperCase().slice(0, 90) : 'COULD NOT CONNECT';
}

// ------------------------------------------------------------------ talking to the game
const iframe = document.getElementById('game');
let gameReady = false;

function send(type, data = {}) {
  if (!iframe?.contentWindow) return;
  iframe.contentWindow.postMessage(JSON.stringify({ source: PAGE_SOURCE, type, data }), location.origin);
}

// ------------------------------------------------------------------ wallet state
const state = { adapter: null, def: null, address: '', token: '', sol: 0, sga: 0, network: '', history: null, owned: null };
let busy = false;
let lastBalanceAt = 0;

function walletState() {
  // Signed in = a valid signed session. The wallet extension itself only has to be
  // reattached when something needs a new signature (see ensureWallet).
  const on = !!(state.def && state.address && state.token);
  return {
    connected: on,
    address: on ? state.address : '',
    wallet: on ? state.def.id : '',
    wallet_name: on ? state.def.name : '',
    network: state.network,
    sol: on ? state.sol : 0,
    sol_usd: 0,
    sga: on ? Math.floor(state.sga + 1e-9) : 0,
    // The signed-in session, so the race server can tell which wallet is racing (ranked
    // matches). It proves nothing more than the sign-in itself and expires in 7 days.
    session: on ? state.token : '',
    // Claims + shop purchases saved on the server (api/history.js), once loaded. Never send
    // empty placeholders: the game would show them instead of its own record.
    ...(on && state.history ? { history: state.history } : {}),
    // SGA won in online matches and not claimed yet: decided by the server (the race
    // server reports every result), so this is what CLAIM can really pay.
    ...(on && state.history && 'pending' in state.history ? { pending: Math.floor(Number(state.history.pending) || 0) } : {}),
    // Everything this wallet owns (shop items, bundles, upgrade ids), saved on the server.
    // The game uses it instead of its own save file.
    ...(on && Array.isArray(state.owned) && state.ownedFor === state.address ? { owned: state.owned.slice() } : {}),
  };
}

async function refreshBalances(force = false) {
  if (!state.address) return;
  if (!force && Date.now() - lastBalanceAt < 5000) return;
  lastBalanceAt = Date.now();
  try {
    const r = await fetch(`/api/balance?address=${enc(state.address)}${force ? '&t=' + Date.now() : ''}`, force ? { cache: 'no-store' } : undefined);
    if (r.ok) {
      const d = await r.json();
      state.sol = Number(d.sol) || 0;
      state.sga = Number(d.sga) || 0;
      state.network = d.network || '';
    }
  } catch (_) { /* keep the last numbers */ }
  await refreshHistory();
}

/** RECENT ACTIVITY + TOTAL CLAIMED from the server (follows the wallet to any device). */
async function refreshHistory() {
  if (!state.token) return;
  try {
    const r = await fetch('/api/history?t=' + Date.now(), { headers: { Authorization: 'Bearer ' + state.token }, cache: 'no-store' });
    if (r.ok) state.history = await r.json();
    else if (r.status === 401) { forget(); }
  } catch (_) { /* keep the last list */ }
  await refreshOwned();
}

/** What this wallet owns, from the server (api/inventory.js). null = not loaded / not set up:
 *  the game then keeps its own save. */
async function refreshOwned() {
  if (!state.token) return;
  const who = state.address;
  try {
    const r = await fetch('/api/inventory?t=' + Date.now(), { headers: { Authorization: 'Bearer ' + state.token }, cache: 'no-store' });
    if (r.ok) {
      const d = await r.json();
      if (Array.isArray(d.items) && who === state.address) { state.owned = d.items.map(String); state.ownedFor = who; }
    }
  } catch (_) { /* keep the last list */ }
}

/** A purchase just went through: count it as owned at once (the server has it too). */
function markOwned(item) {
  if (Array.isArray(state.owned) && item && !state.owned.includes(item)) state.owned.push(item);
}

/** Claims the SGA this wallet won in online matches: the server knows how much (api/claim.js). */
async function claimRewards(data) {
  const reply = (d) => send('claim_result', d);
  if (!state.token) return reply({ ok: false, error: 'CONNECT YOUR WALLET FIRST' });
  try {
    const r = await fetch('/api/claim', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + state.token },
      body: '{}',                                   // the server decides the amount
    });
    const text = await r.text();
    let d = {};
    try { d = JSON.parse(text); } catch (_) { /* not JSON: Vercel error page */ }
    if (r.ok && d.ok) {
      state.sga += Number(d.amount) || 0;          // show it now: no refresh needed
      if (state.history) state.history.pending = Math.max(0, (Number(state.history.pending) || 0) - (Number(d.amount) || 0));
      send('wallet_state', walletState());
      reply({ ok: true, amount: d.amount, signature: d.signature });
      settleBalance();
      return undefined;
    }
    if (r.status === 401) { forget(); send('wallet_state', walletState()); }
    const raw = text.replace(/<[^>]*>/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 80);
    return reply({ ok: false, error: d.error || `CLAIM FAILED (${r.status}${raw ? ': ' + raw : ''})` });
  } catch (_) {
    return reply({ ok: false, error: 'NO CONNECTION. TRY AGAIN' });
  }
}

/** Reads the balance again a few times: RPC nodes can lag a second or two behind a transfer. */
function settleBalance() {
  for (const ms of [1500, 5000, 12000]) {
    setTimeout(async () => { lastBalanceAt = 0; await refreshBalances(true); send('wallet_state', walletState()); }, ms);
  }
}

// (was a local copy that turned a leading zero byte into "11": about 1 signature in 256)
const base58 = DL.b58encode;

/** Pay for a shop item / garage upgrade in SGA (api/shop.js). The wallet signs and sends a
 *  plain payment to the treasury; the server checks it on-chain. */
/** Two ways to pay, tried in this order:
 *   'sign': the wallet only signs; our server sends it on the game's network (works whatever
 *           network the wallet app is set to)
 *   'send': the wallet signs and sends it itself (for wallets that can't do 'sign')
 *  In-page wallets fall back from 'sign' to 'send' by themselves; phone links offer it in
 *  one tap (handleWalletReturn). */
async function shopPurchase(data, mode = 'sign') {
  const item = String(data.item_id || '');
  const reply = (d) => sendWhenReady('shop_result', { item_id: item, ...d });
  if (!state.token) return reply({ ok: false, error: 'CONNECT YOUR WALLET FIRST' });
  const api = async (body) => {
    const r = await fetch('/api/shop', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + state.token },
      body: JSON.stringify(body),
    });
    const text = await r.text();
    let d = {};
    try { d = JSON.parse(text); } catch (_) { /* not JSON */ }
    if (r.status === 401) { forget(); send('wallet_state', walletState()); }
    if (!r.ok || d.error) throw new Error(d.error || `PAYMENT FAILED (${r.status})`);
    return d;
  };
  try {
    // Phone browser connected through "connect and come back": pay the same way.
    const viaLink = !state.adapter && !!state.def && !adapterFor(state.def) && DL.hasSession(state.def.id, state.address);
    const adapter = viaLink ? null : await ensureWallet();
    const order = await api({ action: 'order', item });
    const chain = state.network === 'mainnet' ? 'solana:mainnet' : `solana:${state.network || 'devnet'}`;
    const unsigned = Uint8Array.from(atob(order.tx), (c) => c.charCodeAt(0));
    if (viaLink) {
      const name = state.def.name.toUpperCase();
      send('shop_progress', { item_id: item, text: `APPROVE THE PAYMENT IN ${name}` });
      // Opening the wallet app needs a fresh tap (the order took a moment to prepare).
      popup({
        title: `PAY WITH ${name}`,
        text: `${order.price} SGA. Approve in ${state.def.name} and you come right back to the game.`,
        button: `OPEN ${name}`,
        onTap: () => (mode === 'send' ? DL.signAndSend : DL.signTransaction)(unsigned, { order: order.order, item, price: order.price }),
        onClose: () => reply({ ok: false, error: 'PAYMENT CANCELLED' }),
      });
      return undefined;
    }
    send('shop_progress', { item_id: item, text: 'APPROVE THE PAYMENT IN YOUR WALLET' });
    let paid;
    let signed = null;
    const progress = (text) => send('shop_progress', { item_id: item, text });
    const repair = { done: false };          // repair the wallet link at most once per purchase
    if (adapter.signTransaction && mode === 'sign') {
      // The wallet only signs; our server sends it on the game's network. (When the wallet
      // sends it itself, it uses ITS network: a wallet on mainnet fails a devnet payment
      // with "Transaction simulation failed".)
      try {
        signed = await withWalletRepair((a) => a.signTransaction(unsigned, chain), progress, repair);
      } catch (e) {
        if (isCancel(e) || /^SWITCHACCOUNT:/.test(e?.message || '') || !state.adapter?.signAndSendTransaction) throw e;
        console.warn('Solar Kart: the wallet could not sign only, it will send the payment itself.', e);
        progress('ONE MORE TIME: APPROVE IN YOUR WALLET');
      }
    }
    if (signed) {
      progress('SENDING PAYMENT...');
      paid = await api({ action: 'submit', order: order.order, tx: bytesToBase64(signed) });
    } else {
      const sig = await withWalletRepair((a) => a.signAndSendTransaction(unsigned, chain), progress, repair);
      send('shop_progress', { item_id: item, text: 'CHECKING PAYMENT...' });
      paid = await api({ action: 'pay', order: order.order, signature: typeof sig === 'string' ? sig : base58(sig) });
    }
    state.sga = Math.max(0, state.sga - (Number(paid.price) || 0));   // show it now
    send('wallet_state', walletState());
    markOwned(item);
    reply({ ok: true, price: paid.price, signature: paid.signature });
    settleBalance();
  } catch (e) {
    reply({ ok: false, error: payError(e) });
  }
  return undefined;
}

const isCancel = (e) => e?.code === 4001 || /reject|denied|cancel|declin/i.test(String((e && e.message) || e));

/** The wallet lost track of the account our site is linked to (e.g. Backpack: "invariant
 *  violation: UserKeyring not found <id>"; others: "account not found", "no account").
 *  Our sign-in is fine; the wallet's own link to this site is stale. */
const isLostAccount = (e) => /keyring|account not found|unknown account|no account|not found/i.test(String((e && e.message) || e)) && !isCancel(e);

/** Runs a wallet request; if the wallet lost its link to the account, repairs it once:
 *  drop the stale link, ask the wallet to connect again (one wallet popup / approval),
 *  check it is still the signed-in account, then retry. */
async function withWalletRepair(request, progress = () => {}, once = { done: false }) {
  try {
    return await request(state.adapter);
  } catch (e) {
    if (!isLostAccount(e) || !state.def || once.done) throw e;
    once.done = true;
    console.warn('Solar Kart: the wallet lost its link to this site; reconnecting it.', e);
    progress('RECONNECTING YOUR WALLET: APPROVE IN THE WALLET');
    const old = state.adapter;
    state.adapter = null;                      // (its account-change listener now ignores it)
    try { await old?.disconnect(); } catch (_) { /* already gone */ }
    const fresh = await waitForAdapter(state.def, 1500);
    if (!fresh) throw e;
    const address = await fresh.connect(false);
    if (address !== state.address) throw new Error(`SWITCHACCOUNT:${address}`);
    state.adapter = fresh;
    watchAccount(fresh);
    progress('APPROVE THE PAYMENT IN YOUR WALLET');
    return await request(fresh);
  }
}

/** Short, player-friendly payment errors. Raw wallet / network text (stack-like messages,
 *  internal names, long keys) never reaches the player; it goes to the console instead. */
function payError(e) {
  const m = String((e && e.message) || e);
  if (isCancel(e)) return 'PAYMENT CANCELLED';
  // Reconnected, but the wallet is now on a different account than the one signed in.
  const sw = m.match(/^SWITCHACCOUNT:(\S+)/);
  if (sw) return `YOUR WALLET IS ON ${short(sw[1])}. SWITCH IT TO ${short(state.address)}, THEN TRY AGAIN`;
  if (/keyring/i.test(m)) {
    console.warn('Solar Kart: wallet error', m);
    return 'OPEN YOUR WALLET, UNLOCK IT AND PICK YOUR ACCOUNT, THEN TRY AGAIN';
  }
  // A wallet looking for an account it doesn't have: it is set to another account.
  const key = (m.match(/[1-9A-HJ-NP-Za-km-z]{32,44}/) || [])[0];
  if (/not found|unknown account|no account|invariant/i.test(m)) {
    console.warn('Solar Kart: wallet error', m);
    if (key && state.address && key === state.address) return `SWITCH YOUR WALLET APP TO ${short(state.address)}, THEN TRY AGAIN`;
    return 'YOUR WALLET COULD NOT SIGN THIS. TRY AGAIN';
  }
  if (/simulation failed|-32002/i.test(m)) {
    console.warn('Solar Kart: wallet error', m);
    // The wallet checked the payment on another network than the game's.
    return siteNetwork !== 'mainnet' ? `SET YOUR WALLET APP TO ${siteNetwork.toUpperCase()} (TEST NETWORK), THEN TRY AGAIN` : 'YOUR WALLET COULD NOT CHECK THE PAYMENT. TRY AGAIN';
  }
  if (/insufficient|not enough/i.test(m)) return /SOL\b/.test(m.toUpperCase()) ? 'NOT ENOUGH SOL FOR THE NETWORK FEE' : 'NOT ENOUGH SGA FOR THIS';
  if (/failed to fetch|networkerror|load failed/i.test(m)) return 'NO CONNECTION. TRY AGAIN';
  // Our own server messages are already short and clear (capitals, no internals).
  if (/^[A-Z0-9 .,:'()!?-]{3,100}$/.test(m)) return m;
  console.warn('Solar Kart: payment error', m);
  return 'PAYMENT FAILED. TRY AGAIN';
}
const short = (a) => (a && a.length > 10 ? `${a.slice(0, 4)}...${a.slice(-4)}` : a || '');

/** Real boards from api/leaderboard.js (filled by the race server's match results). */
async function leaderboard(data) {
  const board = ['global', 'weekly', 'lastweek'].includes(data.board) ? data.board : 'global';
  try {
    const me = state.address && state.token ? `&me=${enc(state.address)}` : '';
    const r = await fetch(`/api/leaderboard?board=${board}${me}&limit=50`);
    const d = await r.json().catch(() => ({}));
    if (!r.ok) return send('leaderboard', { board, rows: [], error: d.error || 'LEADERBOARD UNAVAILABLE' });
    return send('leaderboard', { ...d, board, signed_in: !!me });
  } catch (_) {
    return send('leaderboard', { board, rows: [], error: 'NO CONNECTION. TRY AGAIN' });
  }
}

async function pushState(withBalances = true) {
  if (withBalances) await refreshBalances();
  send('wallet_state', walletState());
}

function forget() {
  state.adapter = null; state.def = null; state.address = ''; state.token = '';
  state.sol = 0; state.sga = 0; state.history = null; state.owned = null;
  clearSession();
  DL.clear();
}

function watchAccount(adapter) {
  adapter.onChange((addr) => {
    if (state.adapter !== adapter) return;
    if (addr !== state.address) {          // switched or locked: sign in again with the new account
      forget();
      send('wallet_error', { code: 'account_changed', error: 'WALLET ACCOUNT CHANGED. CONNECT AGAIN' });
      send('wallet_state', walletState());
    }
  });
}

async function signIn(adapter, address) {
  send('wallet_progress', { stage: 'signing', text: 'APPROVE THE SIGN-IN IN YOUR WALLET (FREE, NO TRANSACTION)' });
  const n = await fetch('/api/nonce').then((r) => r.ok ? r.json() : Promise.reject(new Error('SERVER NOT READY')));
  const message = [
    `${location.host} wants you to sign in with your Solana account:`,
    address,
    '',
    'Sign in to Solar Kart. This is free and does not send a transaction.',
    '',
    `URI: ${location.origin}`,
    'Version: 1',
    `Nonce: ${n.nonce}`,
    `Issued At: ${n.issuedAt}`,
  ].join('\n');
  const sig = await adapter.signMessage(new TextEncoder().encode(message));
  send('wallet_progress', { stage: 'verifying', text: 'CHECKING YOUR SIGNATURE…' });
  const r = await fetch('/api/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ address, message, signature: bytesToBase64(sig) }),
  });
  const d = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(d.error || 'SIGN-IN FAILED');
  return d;
}

/** Connect + sign-in in a single wallet approval ("Sign In With Solana"). The wallet writes
 *  the message from these fields; api/login checks the same things as for signIn(). */
async function signInOnce(adapter) {
  const n = await fetch('/api/nonce').then((r) => r.ok ? r.json() : Promise.reject(new Error('SERVER NOT READY')));
  const out = await adapter.signIn({
    domain: location.host,
    statement: 'Sign in to Solar Kart. This is free and does not send a transaction.',
    uri: location.origin,
    version: '1',
    nonce: n.nonce,
    issuedAt: n.issuedAt,
  });
  send('wallet_progress', { stage: 'verifying', text: 'CHECKING YOUR SIGNATURE…' });
  const message = new TextDecoder().decode(out.message);
  const r = await fetch('/api/login', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ address: out.address, message, signature: bytesToBase64(out.signature) }),
  });
  const d = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(d.error || 'SIGN-IN FAILED');
  return { address: out.address, token: d.token, expiresAt: d.expiresAt };
}

async function connect(walletId) {
  const def = WALLETS.find((w) => w.id === walletId);
  if (!def) return send('wallet_error', { code: 'unknown', error: 'UNKNOWN WALLET' });
  if (busy) return;
  busy = true;
  try {
    // Android: a tap in the first second may come before the wallet adapter has loaded.
    if (def.mwa && isAndroid() && !mwaWallet()) await Promise.race([mwaReady, new Promise((r) => setTimeout(r, 3000))]);
    const adapter = await waitForAdapter(def, 600);
    if (!adapter) {
      if (isMobile() && !isAndroid() && !anyWalletPresent() && DL.supportsDeeplink(def.id)) {
        // iPhone browser: the wallet app opens, the player approves, and it sends them back
        // to this site (in a new tab: see handleWalletReturn). Android never gets here: it
        // uses the Mobile Wallet Adapter, or the wallet's own browser below.
        if (DL.busy()) return;
        send('wallet_progress', { stage: 'opening_app', text: `APPROVE IN ${def.name.toUpperCase()}, THEN YOU COME RIGHT BACK` });
        DL.connect(def.id);          // no network asked: see deeplink.js connect()
        return;
      }
      if (isMobile() && !anyWalletPresent()) {
        // Other wallets: open this site inside the wallet app, then connect there.
        send('wallet_progress', { stage: 'opening_app', text: `OPENING ${def.name.toUpperCase()}…` });
        const url = new URL(location.href);
        url.searchParams.set('connect', def.id);
        setTimeout(() => { location.href = def.browse(url.toString()); }, 300);
        return;
      }
      return send('wallet_error', {
        code: 'not_installed', wallet: def.id, url: def.install,
        error: isMobile() ? `${def.name.toUpperCase()} IS NOT AVAILABLE IN THIS APP` : `${def.name.toUpperCase()} IS NOT INSTALLED`,
      });
    }
    let address, token, expiresAt;
    const saved = loadSession();
    if (adapter.kind === 'mwa') {
      // Android: the wallet app opens over the browser, one approval (connect + free sign-in),
      // then it closes and the player is back in this same tab.
      send('wallet_progress', { stage: 'connecting', text: 'APPROVE IN YOUR WALLET APP - YOU COME RIGHT BACK HERE' });
      try { address = saved && saved.wallet === def.id ? await adapter.connect(true) : ''; } catch (_) { address = ''; }
      if (address && saved.address === address) {
        ({ token, expiresAt } = saved);
      } else {
        ({ address, token, expiresAt } = await signInOnce(adapter));
      }
    } else {
      send('wallet_progress', { stage: 'connecting', text: `APPROVE THE CONNECTION IN ${def.name.toUpperCase()}` });
      address = await adapter.connect(false);
      if (saved && saved.address === address) {
        ({ token, expiresAt } = saved);
      } else {
        ({ token, expiresAt } = await signIn(adapter, address));
      }
    }
    state.adapter = adapter; state.def = def; state.address = address; state.token = token;
    saveSession({ wallet: def.id, address, token, expiresAt });
    watchAccount(adapter);
    await pushState(true);
  } catch (e) {
    try { await (await waitForAdapter(def, 0))?.disconnect(); } catch (_) {}
    if (!state.token) forget();
    send('wallet_error', { code: 'failed', wallet: def.id, error: errorText(e) });
    send('wallet_state', walletState());
  } finally {
    busy = false;
  }
}

/** Back on the site with a saved login: the player stays signed in after a refresh.
 *  The saved session (signed once, valid 7 days) is the login, so it is restored at once,
 *  even when the wallet will not reconnect without a click (many will not, silently).
 *  The wallet itself is reattached quietly in the background when it allows it. */
function restore() {
  const s = loadSession();
  if (!s) return;
  const def = WALLETS.find((w) => w.id === s.wallet);
  if (!def) { clearSession(); return; }
  state.def = def; state.address = s.address; state.token = s.token;
  reattach(def, s.address);          // no await: do not hold the first answer to the game
}

async function reattach(def, expected) {
  const adapter = await waitForAdapter(def);
  if (!adapter || state.address !== expected || state.adapter) return;
  try {
    const address = await adapter.connect(true);
    if (state.address !== expected) return;           // signed out / switched meanwhile
    if (address !== expected) {                        // the wallet is on another account now
      forget();
      send('wallet_error', { code: 'account_changed', error: 'WALLET ACCOUNT CHANGED. CONNECT AGAIN' });
      send('wallet_state', walletState());
      return;
    }
    state.adapter = adapter;
    watchAccount(adapter);
  } catch (_) { /* fine: ensureWallet() asks for the click when a signature is needed */ }
}

/** For anything that needs a new signature or payment (shop, claims, entry fees):
 *  make sure the wallet is attached, asking for the click only now. */
async function ensureWallet() {
  if (state.adapter) return state.adapter;
  if (!state.def || !state.address) throw new Error('CONNECT YOUR WALLET FIRST');
  const adapter = await waitForAdapter(state.def, 1500);
  if (adapter && adapter.kind === 'mwa') {
    try {
      const silent = await adapter.connect(true);          // cached approval: no app switch
      if (silent === state.address) { state.adapter = adapter; return adapter; }
    } catch (_) { /* falls through to a normal connect */ }
  }
  if (!adapter) {
    if (isMobile() && DL.supportsDeeplink(state.def.id)) throw new Error('DISCONNECT, THEN CONNECT AGAIN TO PAY FROM THIS BROWSER');
    throw new Error(`${state.def.name.toUpperCase()} IS NOT AVAILABLE HERE`);
  }
  const address = await adapter.connect(false);
  if (address !== state.address) throw new Error('WALLET ACCOUNT CHANGED. CONNECT AGAIN');
  state.adapter = adapter;
  watchAccount(adapter);
  return adapter;
}
window.solarKartEnsureWallet = ensureWallet;   // for the shop / claims step

async function disconnect() {
  const a = state.adapter;
  forget();
  if (a) await a.disconnect();
  send('wallet_state', walletState());
}

function walletList() {
  const mobile = isMobile();
  const inWalletApp = anyWalletPresent();
  const wallets = WALLETS.map((d) => {
    const a = adapterFor(d);
    let action = 'install';
    if (a) action = a.kind === 'mwa' ? 'open_app' : 'connect';
    else if (mobile && !inWalletApp) action = 'open_app';
    return { id: d.id, name: d.name, action, icon: a?.icon || '', install: d.install };
  });
  send('wallet_list', { wallets, mobile });
}

// ------------------------------------------------------------------ page popup
// A small card over the game for wallet steps that need the player's tap (a wallet app may
// only be opened from a tap) and for "connected" / "cancelled" notes after coming back.
const pop = {
  root: document.getElementById('wpop'), title: document.getElementById('wpopTitle'),
  text: document.getElementById('wpopText'), btn: document.getElementById('wpopBtn'),
  close: document.getElementById('wpopClose'), timer: 0, onClose: null,
};
function popup({ title, text, button = '', onTap = null, onClose = null, autoHide = 0, tone = 'info', keepOpen = false }) {
  if (!pop.root) { if (onTap) onTap(); return; }
  clearTimeout(pop.timer);
  pop.title.textContent = title;
  pop.text.textContent = text || '';
  pop.root.dataset.tone = tone;
  pop.btn.hidden = !button;
  pop.btn.textContent = button;
  pop.btn.onclick = onTap ? () => {
    pop.btn.disabled = true;
    pop.btn.textContent = keepOpen ? 'ONE MOMENT…' : 'OPENING…';
    onTap();
    if (!keepOpen) setTimeout(() => hidePopup(false), 1500);
  } : null;
  pop.btn.disabled = false;
  pop.onClose = onClose;
  pop.close.onclick = () => hidePopup(true);
  pop.root.hidden = false;
  if (autoHide) pop.timer = setTimeout(() => hidePopup(false), autoHide);
}
function hidePopup(cancelled) {
  if (!pop.root || pop.root.hidden) return;
  pop.root.hidden = true;
  const cb = pop.onClose;
  pop.onClose = null;
  if (cancelled && cb) cb();
}

// Messages for the game that happen before it has loaded (wallet returns): sent when it is ready.
const queued = [];
function sendWhenReady(type, data) {
  if (gameReady) send(type, data); else queued.push([type, data]);
}

// The site's network (devnet / mainnet), for the wallet's connect screen. Read once at start:
// the connect link must open inside the player's tap, so it can't wait for the server then.
let siteNetwork = 'devnet';

// Android browsers: load + register the Mobile Wallet Adapter (only there: 210 KB).
const siteReady = fetch('/api/nonce').then((r) => (r.ok ? r.json() : null)).then((d) => (d && d.network) || 'devnet').catch(() => 'devnet');
siteReady.then((n) => { siteNetwork = n; });
let mwaReady = Promise.resolve();
if (isAndroid() && !anyWalletPresent()) {
  mwaReady = Promise.all([import('/vendor/mwa.js'), siteReady]).then(([m, net]) => {
    m.register({
      name: 'Solar Kart', uri: location.origin, icon: 'game/index.icon.png',
      chains: [net === 'mainnet' ? 'solana:mainnet' : `solana:${net}`],
    });
  }).catch((e) => console.warn('Mobile Wallet Adapter unavailable', e));
}

// Signing in or out in another tab of this site (an iPhone wallet answers in a new tab):
// every open tab follows, so whichever tab the player looks at shows the right state.
window.addEventListener('storage', (e) => {
  if (e.key !== SESSION_KEY) return;
  const s = loadSession();
  if (s && s.address !== state.address) {
    restore();
    pushState(true);
    popup({ title: `${(state.def?.name || 'WALLET').toUpperCase()} CONNECTED`, text: 'Signed in from another tab. You can close the other Solar Kart tab.', tone: 'good', autoHide: 3500 });
  } else if (!s && state.token) {
    state.adapter = null; state.def = null; state.address = ''; state.token = ''; state.history = null;
    pushState(false);
  }
});

/** The page just reloaded because a wallet app sent the player back. Finish that step. */
async function handleWalletReturn() {
  const ret = DL.readReturn();
  if (!ret) return;
  const def = WALLETS.find((w) => w.id === ret.wallet);
  const name = (def ? def.name : 'Wallet').toUpperCase();
  if (!ret.ok) {
    if (ret.retry === 'connect' && def && DL.supportsDeeplink(def.id)) {
      // Recoverable: start again from THIS browser (one tap; the wallet then returns here).
      popup({
        title: `${name}: ONE MORE STEP`, text: ret.error, tone: 'info',
        button: `CONNECT ${name}`,
        onTap: () => DL.connect(def.id, ret.retryCluster || ''),
        onClose: () => sendWhenReady('wallet_error', { code: 'failed', wallet: def.id, error: 'CONNECTION NOT FINISHED' }),
      });
      return;
    }
    if (ret.step === 'pay' && ret.pending) {
      const item = String(ret.pending.item || '');
      const err = { message: ret.error };
      if (ret.pending.mode === 'sign' && !isCancel(err) && def) {
        // This wallet couldn't "sign only": offer the other way (the wallet sends it itself).
        console.warn('Solar Kart: wallet error', ret.error);
        popup({
          title: 'ONE MORE STEP', tone: 'info',
          text: `${def.name} needs to send this payment itself. Tap below and approve once more.`,
          button: 'CONTINUE',
          onTap: () => shopPurchase({ item_id: item }, 'send'),
          onClose: () => sendWhenReady('shop_result', { item_id: item, ok: false, error: 'PAYMENT CANCELLED' }),
          keepOpen: true,
        });
        return;
      }
      const msg = payError(err);
      popup({ title: 'PAYMENT', text: msg, tone: 'bad', autoHide: 5000 });
      sendWhenReady('shop_result', { item_id: item, ok: false, error: msg });
      return;
    }
    // Raw wallet text goes to the console; players get a short line.
    let msg = ret.error;
    if (ret.raw) {
      console.warn('Solar Kart: wallet error', ret.raw);
      msg = /CANCELLED/.test(ret.error) ? ret.error : `${name} COULD NOT CONNECT. TRY AGAIN`;
    }
    popup({ title: name, text: msg, tone: 'bad', autoHide: 5000 });
    sendWhenReady('wallet_error', { code: 'failed', wallet: ret.wallet, error: msg });
    return;
  }
  if (ret.step === 'connect') {
    const saved = loadSession();
    if (saved && saved.address === ret.address && saved.wallet === def.id) {    // signed in before: done
      state.def = def; state.address = saved.address; state.token = saved.token;
      popup({ title: `${name} CONNECTED`, text: 'You are signed in. Have fun!', tone: 'good', autoHide: 2500 });
      return;
    }
    // One more free step: sign the sign-in message (proves the wallet is yours).
    let message = '';
    try {
      const n = await fetch('/api/nonce').then((r) => r.ok ? r.json() : Promise.reject(new Error('SERVER NOT READY')));
      message = [
        `${location.host} wants you to sign in with your Solana account:`,
        ret.address, '',
        'Sign in to Solar Kart. This is free and does not send a transaction.', '',
        `URI: ${location.origin}`, 'Version: 1', `Nonce: ${n.nonce}`, `Issued At: ${n.issuedAt}`,
      ].join('\n');
    } catch (e) {
      popup({ title: 'SIGN-IN', text: errorText(e), tone: 'bad', autoHide: 5000 });
      return;
    }
    popup({
      title: `${name} CONNECTED ✓`,
      text: 'Last step: sign in (free, no transaction). You come right back.',
      button: `SIGN IN WITH ${name}`,
      onTap: () => DL.signMessage(message),
      onClose: () => { DL.clear(); sendWhenReady('wallet_error', { code: 'failed', wallet: def.id, error: 'SIGN-IN CANCELLED' }); },
    });
    return;
  }
  if (ret.step === 'sign') {
    popup({ title: 'SIGNING IN…', text: 'Checking your signature.', tone: 'info' });
    try {
      const r = await fetch('/api/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ address: ret.address, message: ret.pending?.message || '', signature: bytesToBase64(DL.b58decode(ret.signature)) }),
      });
      const d = await r.json().catch(() => ({}));
      if (!r.ok) throw new Error(d.error || 'SIGN-IN FAILED');
      state.def = def; state.address = ret.address; state.token = d.token;
      saveSession({ wallet: def.id, address: ret.address, token: d.token, expiresAt: d.expiresAt });
      popup({ title: `${name} CONNECTED`, text: 'You are signed in. Have fun!', tone: 'good', autoHide: 2500 });
      if (gameReady) pushState(true);
    } catch (e) {
      popup({ title: 'SIGN-IN FAILED', text: errorText(e), tone: 'bad', autoHide: 5000 });
      sendWhenReady('wallet_error', { code: 'failed', wallet: def.id, error: errorText(e) });
    }
    return;
  }
  if (ret.step === 'pay' && ret.pending) {
    const item = String(ret.pending.item || '');
    popup({ title: 'SENDING PAYMENT…', text: 'One moment.', tone: 'info' });
    try {
      const body = ret.transaction
        ? { action: 'submit', order: ret.pending.order, tx: bytesToBase64(DL.b58decode(ret.transaction)) }
        : { action: 'pay', order: ret.pending.order, signature: ret.signature };
      const r = await fetch('/api/shop', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', Authorization: 'Bearer ' + state.token },
        body: JSON.stringify(body),
      });
      const d = await r.json().catch(() => ({}));
      if (!r.ok || d.error) throw new Error(d.error || `PAYMENT FAILED (${r.status})`);
      state.sga = Math.max(0, state.sga - (Number(d.price) || 0));
      popup({ title: 'PAYMENT DONE ✓', text: 'Your item is unlocked.', tone: 'good', autoHide: 2500 });
      markOwned(item);
      sendWhenReady('shop_result', { item_id: item, ok: true, price: d.price, signature: d.signature });
      settleBalance();
    } catch (e) {
      const msg = payError(e);
      popup({ title: 'PAYMENT', text: msg, tone: 'bad', autoHide: 6000 });
      sendWhenReady('shop_result', { item_id: item, ok: false, error: msg });
    }
  }
}

// ------------------------------------------------------------------ messages from the game
restore();
handleWalletReturn();
const params = new URL(location.href).searchParams;
let pendingConnect = params.get('connect');
if (pendingConnect) {
  const clean = new URL(location.href);
  clean.searchParams.delete('connect');
  history.replaceState(null, '', clean.toString());
}

window.addEventListener('message', async (ev) => {
  if (ev.source !== iframe?.contentWindow || ev.origin !== location.origin) return;
  const msg = ev.data;
  if (!msg || msg.source !== GAME_SOURCE || typeof msg.type !== 'string') return;
  const data = (msg.data && typeof msg.data === 'object') ? msg.data : {};
  if (!gameReady) {
    gameReady = true;
    setTimeout(() => { for (const [t, d] of queued.splice(0)) send(t, d); }, 300);
    if (pendingConnect && !state.token) {            // arrived from a wallet app's "open in browser"
      const id = pendingConnect;
      pendingConnect = null;
      setTimeout(() => connect(id), 400);
    }
  }
  switch (msg.type) {
    case 'wallet_list': return walletList();
    case 'wallet_connect': return connect(String(data.wallet || ''));
    case 'wallet_disconnect': return disconnect();
    case 'wallet_refresh': return pushState(true);
    case 'claim_rewards': return claimRewards(data);
    case 'shop_purchase': return shopPurchase(data);
    case 'leaderboard_request': return leaderboard(data);
    case 'exit_game': location.href = 'https://solanagames.app'; return undefined;
    default: return undefined;   // shop, claims, leaderboard: next steps
  }
});

window.addEventListener('focus', () => { if (state.address) pushState(true); });
