// Run: npm test   (needs Node 20+, no packages)
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign as edSign } from 'node:crypto';
process.env.SESSION_SECRET = 'test-secret-test-secret-test-secret-123456';
const { encodeBase58, decodeBase58, isSolanaAddress } = await import('../lib/base58.js');
const { makeNonce, makeSession, readToken } = await import('../lib/tokens.js');
const { buildMessage, checkLogin } = await import('../lib/signin.js');
const login = (await import('../api/login.js')).default;
const nonceApi = (await import('../api/nonce.js')).default;

let n = 0;
const ok = (name, fn) => { fn(); n++; console.log('  ok', name); };

// a real ed25519 key pair, like a wallet's
const { publicKey, privateKey } = generateKeyPairSync('ed25519');
const pub = Buffer.from(publicKey.export({ format: 'jwk' }).x, 'base64url');
const address = encodeBase58(pub);
const origin = 'https://solarkart.vercel.app';
const signMsg = (m, key = privateKey) => edSign(null, Buffer.from(m), key).toString('base64');

ok('base58 round trip + known address', () => {
  assert.deepEqual(decodeBase58(address), Uint8Array.from(pub));
  assert.equal(isSolanaAddress('11111111111111111111111111111111'), true);   // System Program
  assert.equal(isSolanaAddress('0OIl'), false);
  assert.equal(isSolanaAddress('abc'), false);
  assert.equal(encodeBase58(decodeBase58('So11111111111111111111111111111111111111112')), 'So11111111111111111111111111111111111111112');
  assert.equal(isSolanaAddress('So11111111111111111111111111111111111111112'), true);
});

ok('tokens: valid, forged, expired, wrong type', () => {
  const s = makeSession(address);
  assert.equal(readToken(s, 'session').sub, address);
  assert.equal(readToken(s, 'nonce'), null);
  assert.equal(readToken(s.slice(0, -2) + 'xx', 'session'), null);
  assert.equal(readToken(makeSession(address, 1000), 'session'), null);
});

const msgFor = (o = {}) => buildMessage({ domain: 'solarkart.vercel.app', address, origin, nonce: makeNonce(), issuedAt: new Date().toISOString(), ...o });

ok('login accepted with a real signature', () => {
  const m = msgFor();
  assert.deepEqual(checkLogin({ address, message: m, signature: signMsg(m) }, [origin]), { ok: true, address });
});

ok('login refused: other key, changed message, other site, old nonce, other address', () => {
  const m = msgFor();
  const other = generateKeyPairSync('ed25519').privateKey;
  assert.equal(checkLogin({ address, message: m, signature: signMsg(m, other) }, [origin]).ok, false);
  assert.equal(checkLogin({ address, message: m + 'x', signature: signMsg(m) }, [origin]).ok, false);
  assert.equal(checkLogin({ address, message: m, signature: signMsg(m) }, ['https://evil.example']).ok, false);
  const old = msgFor({ nonce: makeNonce(1000) });
  assert.equal(checkLogin({ address, message: old, signature: signMsg(old) }, [origin]).ok, false);
  const otherAddr = encodeBase58(Buffer.alloc(32, 7));
  assert.equal(checkLogin({ address: otherAddr, message: m, signature: signMsg(m) }, [origin]).ok, false);
});

// API routes with fake req/res
function fakeRes() {
  return { statusCode: 0, headers: {}, body: '', setHeader(k, v) { this.headers[k] = v; }, end(b) { this.body = b; } };
}
{
  const res = fakeRes();
  nonceApi({ method: 'GET', headers: {} }, res);
  const { nonce } = JSON.parse(res.body);
  ok('GET /api/nonce', () => assert.equal(res.statusCode, 200));
  const m = buildMessage({ domain: 'solarkart.vercel.app', address, origin, nonce, issuedAt: 'now' });
  const res2 = fakeRes();
  await login({ method: 'POST', headers: { host: 'solarkart.vercel.app', 'x-forwarded-proto': 'https' },
    body: { address, message: m, signature: signMsg(m) } }, res2);
  const d = JSON.parse(res2.body);
  ok('POST /api/login -> session token', () => {
    assert.equal(res2.statusCode, 200);
    assert.equal(readToken(d.token, 'session').sub, address);
  });
  const res3 = fakeRes();
  await login({ method: 'POST', headers: { host: 'evil.example' }, body: { address, message: m, signature: signMsg(m) } }, res3);
  ok('POST /api/login from another site -> 401', () => assert.equal(res3.statusCode, 401));
}
console.log(`\n${n} checks passed`);
