// Plays the wallet app's side of "connect and come back" (deeplink.js) with real TweetNaCl
// crypto, including the ways real returns went wrong: an answer glued on with a second "?",
// a double tap, an old answer arriving late, and an answer opened in another browser.
import { generateKeyPairSync, sign as edSign, webcrypto } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
const self = { crypto: webcrypto };
vm.runInNewContext(readFileSync(new URL('../vendor/nacl.min.js', import.meta.url), 'utf8'), { self, Uint8Array, Float64Array, Uint32Array, Int32Array, Math, Error });
const nacl = self.nacl;

const store = new Map();
let href = 'https://solarkart.example/';
globalThis.window = { nacl };
globalThis.localStorage = { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) };
globalThis.history = { replaceState: (_a, _b, u) => { href = new URL(u, href).toString(); } };
globalThis.location = {
  get href() { return href; }, set href(v) { href = v; },
  get origin() { return new URL(href).origin; }, get host() { return new URL(href).host; },
  get pathname() { return new URL(href).pathname; },
};
const DL = await import('../deeplink.js');
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const resetTaps = () => wait(4100);   // DL ignores a second trip within 4 s (double tap)

const userKeys = generateKeyPairSync('ed25519');
const userAddress = DL.b58encode(Buffer.from(userKeys.publicKey.export({ format: 'jwk' }).x, 'base64url'));
const walletKp = nacl.box.keyPair();
let walletShared = null;
// The wallet answers. glue: "?" = a wallet that always adds "?" (broken), "&" = correct.
function walletAnswer(reqUrl, answer, extra = {}, glue = 'auto') {
  const u = new URL(reqUrl);
  const back = u.searchParams.get('redirect_link');
  const nonce = nacl.randomBytes(24);
  const data = nacl.box.after(new TextEncoder().encode(JSON.stringify(answer)), nonce, walletShared);
  const q = new URLSearchParams({ ...extra, nonce: DL.b58encode(nonce), data: DL.b58encode(data) });
  const sep = glue === 'auto' ? (back.includes('?') ? '&' : '?') : glue;
  return back + sep + q.toString();
}
function walletRead(reqUrl) {
  const u = new URL(reqUrl);
  const p = nacl.box.open.after(DL.b58decode(u.searchParams.get('payload')), DL.b58decode(u.searchParams.get('nonce')), walletShared);
  return JSON.parse(new TextDecoder().decode(p));
}
let pass = 0;
const ok = (c, what) => { assert.ok(c, what); pass++; console.log('  ok ' + what); };
const SESSION = 'opaque-session-123';

for (const b of [new Uint8Array([0, 0, 1, 2, 255]), nacl.randomBytes(32), new Uint8Array([0])]) {
  assert.ok(Buffer.from(DL.b58decode(DL.b58encode(b))).equals(Buffer.from(b)));
}
ok(DL.b58encode(Buffer.from('Hello World!')) === '2NEpo7TZRRrLZSi2U', 'base58 matches the standard');

// 1. connect (Solflare, broken "?" glue)
DL.connect('solflare', 'devnet');
let c = new URL(href);
ok(c.origin === 'https://solflare.com' && c.pathname === '/ul/v1/connect', 'opens Solflare connect');
ok(/^https:\/\/solarkart\.example\/w\/connect\/solflare\/[1-9A-Za-z]+$/.test(c.searchParams.get('redirect_link')), 'return address is a path (no "?" to clash with)');
walletShared = nacl.box.before(DL.b58decode(c.searchParams.get('dapp_encryption_public_key')), walletKp.secretKey);
href = walletAnswer(href, { public_key: userAddress, session: SESSION }, { solflare_encryption_public_key: DL.b58encode(walletKp.publicKey) }, '?');
let r = DL.readReturn();
ok(r.ok && r.step === 'connect' && r.address === userAddress && r.wallet === 'solflare', 'Solflare answer read (even glued on with "?")');
ok(href === 'https://solarkart.example/', 'answer removed from the address bar');
ok(DL.hasSession('solflare', userAddress), 'session kept');

// 2. the same answer opened again (refresh / second tab): no crash, offers connect again
href = walletAnswer('https://x/?redirect_link=' + encodeURIComponent('https://solarkart.example/w/connect/solflare/AAAAAAAA'), { public_key: userAddress, session: SESSION });
r = DL.readReturn();
ok(!r.ok && r.retry === 'connect' && r.wallet === 'solflare', 'unknown / used answer: "connect again" offered');

// 3. double tap: second tap ignored, first answer still readable
await resetTaps();
DL.connect('phantom', 'devnet'); const first = href;
DL.connect('phantom', 'devnet');
ok(href === first, 'double tap ignored (one trip to the wallet)');
walletShared = nacl.box.before(DL.b58decode(new URL(first).searchParams.get('dapp_encryption_public_key')), walletKp.secretKey);
const lateAnswer = walletAnswer(first, { public_key: userAddress, session: SESSION }, { phantom_encryption_public_key: DL.b58encode(walletKp.publicKey) });
// 4. ...and a NEW connect started before the old answer arrives: the old one still decrypts
await resetTaps();
DL.connect('phantom', 'devnet');
href = lateAnswer;
r = DL.readReturn();
ok(r.ok && r.wallet === 'phantom', 'late answer read with ITS OWN key (no "could not read")');

// 5. sign-in
await resetTaps();
const msg = `solarkart.example wants you to sign in with your Solana account:\n${userAddress}\n\nhi`;
DL.signMessage(msg);
ok(new URL(href).pathname === '/ul/v1/signMessage', 'opens signMessage');
const req = walletRead(href);
ok(req.session === SESSION && new TextDecoder().decode(DL.b58decode(req.message)) === msg, 'wallet gets the session + exact message');
href = walletAnswer(href, { signature: DL.b58encode(edSign(null, Buffer.from(msg), userKeys.privateKey)) });
r = DL.readReturn();
const { verifySignature } = await import('../lib/signin.js');
ok(r.ok && r.step === 'sign' && r.pending.message === msg && verifySignature(userAddress, new TextEncoder().encode(msg), DL.b58decode(r.signature)), 'signature back + server accepts it');

// 6. pay: the wallet only signs (signTransaction), the transaction comes back
await resetTaps();
const tx = nacl.randomBytes(200);
DL.signTransaction(tx, { order: 'ORDER', item: 'skin_x', price: 1 });
ok(new URL(href).pathname === '/ul/v1/signTransaction', 'payment asks the wallet to SIGN only');
const preq = walletRead(href);
ok(Buffer.from(DL.b58decode(preq.transaction)).equals(Buffer.from(tx)), 'wallet gets the exact transaction');
href = walletAnswer(href, { transaction: DL.b58encode(tx) });
r = DL.readReturn();
ok(r.ok && r.step === 'pay' && r.transaction && r.pending.order === 'ORDER', 'signed transaction + order back');

// 7. cancelled in the wallet
await resetTaps();
DL.signTransaction(tx, { order: 'O2', item: 'y' });
href = new URL(href).searchParams.get('redirect_link') + '?errorCode=4001&errorMessage=User%20rejected';
r = DL.readReturn();
ok(!r.ok && r.error === 'YOU CANCELLED IN THE WALLET' && r.pending.item === 'y', 'cancel reported');

// 8. answer opened in another browser app (nothing stored there)
await resetTaps();
DL.connect('phantom', 'devnet');
const other = new URL(href).searchParams.get('redirect_link') + '?phantom_encryption_public_key=x&nonce=y&data=z';
DL.clear();
href = other;
r = DL.readReturn();
ok(!r.ok && r.retry === 'connect' && r.wallet === 'phantom' && /DIFFERENT BROWSER/.test(r.error), 'other browser: explained + one-tap connect again');

// 10. no network is asked for (the wallet connects on its own network) ...
await resetTaps();
DL.connect('solflare');
ok(!new URL(href).searchParams.has('cluster'), 'connect asks for no network');
// ... and Solflare refusing over the network -> one-tap retry asking for devnet
href = new URL(href).searchParams.get('redirect_link') + '?errorCode=-32000&errorMessage=' + encodeURIComponent('Dapp connection cluster differs from wallet current endpoint.');
r = DL.readReturn();
ok(!r.ok && r.retry === 'connect' && r.retryCluster === 'devnet' && !/CLUSTER/.test(r.error), 'network refusal: friendly + retry on devnet');
await resetTaps();
DL.connect('solflare', r.retryCluster);
ok(new URL(href).searchParams.get('cluster') === 'devnet', 'retry asks for devnet');
href = new URL(href).searchParams.get('redirect_link') + '?errorCode=-32000&errorMessage=' + encodeURIComponent('Dapp connection cluster differs from wallet current endpoint.');
r = DL.readReturn();
ok(r.retryCluster === '', 'refused again: next retry asks for no network (no loop on one value)');

// 9. a normal page load is not a wallet return
href = 'https://solarkart.example/?connect=phantom';
ok(DL.readReturn() === null, 'normal page load ignored');
console.log(`deeplink: ${pass} checks passed`);
