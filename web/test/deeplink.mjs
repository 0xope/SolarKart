// Plays the wallet app's side of "connect and come back" (deeplink.js) with real
// TweetNaCl crypto, and checks that the sign-in signature passes the server check.
import { generateKeyPairSync, sign as edSign, webcrypto } from 'node:crypto';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import assert from 'node:assert/strict';
// load the vendored file exactly as the browser does (a plain script that sets self.nacl)
const self = { crypto: webcrypto };
vm.runInNewContext(readFileSync(new URL('../vendor/nacl.min.js', import.meta.url), 'utf8'), { self, Uint8Array, Float64Array, Uint32Array, Int32Array, Math, Error });
const nacl = self.nacl;

// --- a tiny browser
const store = new Map();
let href = 'https://solarkart.example/';
globalThis.window = { nacl };
globalThis.localStorage = { getItem: (k) => store.get(k) ?? null, setItem: (k, v) => store.set(k, String(v)), removeItem: (k) => store.delete(k) };
globalThis.history = { replaceState: (_a, _b, u) => { href = new URL(u, href).toString(); } };
globalThis.location = {
  get href() { return href; }, set href(v) { href = v; },
  get origin() { return new URL(href).origin; }, get host() { return new URL(href).host; },
};
const DL = await import('../deeplink.js');

// --- the wallet app
const userKeys = generateKeyPairSync('ed25519');
const userPub = userKeys.publicKey.export({ format: 'jwk' }).x;
const userAddress = DL.b58encode(Buffer.from(userPub, 'base64url'));
const walletKp = nacl.box.keyPair();
let walletShared = null;
const SESSION = 'opaque-session-123';
function walletAnswer(reqUrl, answer) {
  const u = new URL(reqUrl);
  const back = new URL(u.searchParams.get('redirect_link'));
  const nonce = nacl.randomBytes(24);
  const data = nacl.box.after(new TextEncoder().encode(JSON.stringify(answer)), nonce, walletShared);
  back.searchParams.set('nonce', DL.b58encode(nonce));
  back.searchParams.set('data', DL.b58encode(data));
  return back;
}
function walletRead(reqUrl) {
  const u = new URL(reqUrl);
  const p = nacl.box.open.after(DL.b58decode(u.searchParams.get('payload')), DL.b58decode(u.searchParams.get('nonce')), walletShared);
  return JSON.parse(new TextDecoder().decode(p));
}

let pass = 0;
const ok = (c, what) => { assert.ok(c, what); pass++; };

// base58 round trip, leading zeros too
for (const b of [new Uint8Array([0, 0, 1, 2, 255]), nacl.randomBytes(32), new Uint8Array([0])]) {
  ok(Buffer.from(DL.b58decode(DL.b58encode(b))).equals(Buffer.from(b)), 'base58 round trip');
}

// 1. connect
DL.connect('phantom', 'devnet');
const c = new URL(href);
ok(c.origin === 'https://phantom.app' && c.pathname === '/ul/v1/connect', 'opens Phantom connect');
ok(c.searchParams.get('redirect_link') === 'https://solarkart.example/?dl=connect', 'comes back to the site');
ok(c.searchParams.get('cluster') === 'devnet' && c.searchParams.get('app_url') === 'https://solarkart.example', 'cluster + app_url');
walletShared = nacl.box.before(DL.b58decode(c.searchParams.get('dapp_encryption_public_key')), walletKp.secretKey);
const back1 = walletAnswer(href, { public_key: userAddress, session: SESSION });
back1.searchParams.set('phantom_encryption_public_key', DL.b58encode(walletKp.publicKey));
href = back1.toString();
const r1 = DL.readReturn();
ok(r1.ok && r1.step === 'connect' && r1.address === userAddress, 'connect answer read: ' + JSON.stringify(r1));
ok(href === 'https://solarkart.example/', 'answer removed from the address bar');
ok(DL.hasSession('phantom', userAddress), 'session kept');

// 2. sign-in message
const msg = `solarkart.example wants you to sign in with your Solana account:\n${userAddress}\n\nhi`;
DL.signMessage(msg);
const s = new URL(href);
ok(s.pathname === '/ul/v1/signMessage', 'opens signMessage');
const req = walletRead(href);
ok(req.session === SESSION && req.display === 'utf8', 'request carries the session');
const signed = new TextDecoder().decode(DL.b58decode(req.message));
ok(signed === msg, 'wallet sees the exact message');
const sig = edSign(null, Buffer.from(signed), userKeys.privateKey);
href = walletAnswer(href, { signature: DL.b58encode(sig) }).toString();
const r2 = DL.readReturn();
ok(r2.ok && r2.step === 'sign' && r2.pending.message === msg, 'signature back with the message');
const { verifySignature } = await import('../lib/signin.js');
ok(verifySignature(userAddress, new TextEncoder().encode(msg), DL.b58decode(r2.signature)), 'server accepts the signature');

// 3. pay
const tx = nacl.randomBytes(200);
DL.signAndSend(tx, { order: 'ORDER', item: 'skin_x', price: 1 });
ok(new URL(href).pathname === '/ul/v1/signAndSendTransaction', 'opens signAndSendTransaction');
const preq = walletRead(href);
ok(Buffer.from(DL.b58decode(preq.transaction)).equals(Buffer.from(tx)), 'wallet gets the exact transaction');
href = walletAnswer(href, { signature: '5'.repeat(88) }).toString();
const r3 = DL.readReturn();
ok(r3.ok && r3.step === 'pay' && r3.pending.order === 'ORDER' && r3.pending.item === 'skin_x', 'payment answer + order back');

// 4. cancelled in the wallet
DL.signAndSend(tx, { order: 'O2', item: 'y' });
const cancel = new URL(new URL(href).searchParams.get('redirect_link'));
cancel.searchParams.set('errorCode', '4001'); cancel.searchParams.set('errorMessage', 'User rejected the request.');
href = cancel.toString();
const r4 = DL.readReturn();
ok(!r4.ok && r4.error === 'YOU CANCELLED IN THE WALLET' && r4.pending.item === 'y', 'cancel reported');

// 5. came back in another browser (nothing saved)
DL.clear();
href = 'https://solarkart.example/?dl=connect&data=x&nonce=y';
const r5 = DL.readReturn();
ok(!r5.ok && /SAME BROWSER/.test(r5.error), 'other browser explained');

// 6. Solflare uses its own key name
DL.connect('solflare', 'mainnet');
const sc = new URL(href);
ok(sc.origin === 'https://solflare.com' && sc.searchParams.get('cluster') === 'mainnet-beta', 'Solflare connect');
walletShared = nacl.box.before(DL.b58decode(sc.searchParams.get('dapp_encryption_public_key')), walletKp.secretKey);
const b6 = walletAnswer(href, { public_key: userAddress, session: 's2' });
b6.searchParams.set('solflare_encryption_public_key', DL.b58encode(walletKp.publicKey));
href = b6.toString();
ok(DL.readReturn().ok, 'Solflare connect answer read');
console.log(`deeplink: ${pass} checks passed`);
