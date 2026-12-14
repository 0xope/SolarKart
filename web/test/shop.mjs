// Tests /api/shop (order -> wallet signs -> pay) against a fake Solana RPC.
import http from 'node:http';
import assert from 'node:assert/strict';
import { sign as edSign } from 'node:crypto';
import { Keypair, Transaction } from '@solana/web3.js';
import { TOKEN_PROGRAM_ID, getAssociatedTokenAddressSync } from '@solana/spl-token';
import { encodeBase58 } from '../lib/base58.js';

const treasury = Keypair.generate();
const mint = Keypair.generate().publicKey;
const player = Keypair.generate();
let balance = '5000000';               // 5 coins (6 decimals)
const sent = [];
const server = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    const { id, method, params } = JSON.parse(b);
    const ctx = { slot: 1 }; let result; let error;
    if (method === 'getAccountInfo') result = { context: ctx, value: { data: { parsed: { info: { decimals: 6 } } }, owner: TOKEN_PROGRAM_ID.toBase58() } };
    else if (method === 'getLatestBlockhash') result = { context: ctx, value: { blockhash: encodeBase58(Buffer.alloc(32, 9)), lastValidBlockHeight: 100 } };
    else if (method === 'getTokenAccountBalance') {
      assert.equal(params[0], getAssociatedTokenAddressSync(mint, player.publicKey).toBase58());
      result = { context: ctx, value: { amount: balance, decimals: 6 } };
    }
    else if (method === 'sendTransaction') { sent.push(Buffer.from(params[0], 'base64')); result = Transaction.from(sent.at(-1)).signatures[0].signature && encodeBase58(Transaction.from(sent.at(-1)).signatures[0].signature); }
    else if (method === 'getSignatureStatuses') result = { context: ctx, value: [{ err: null, confirmationStatus: 'confirmed' }] };
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify(error ? { jsonrpc: '2.0', id, error } : { jsonrpc: '2.0', id, result }));
  });
});
await new Promise((r) => server.listen(0, r));
process.env.SESSION_SECRET = 'y'.repeat(40);
process.env.SOLANA_RPC_URL = `http://127.0.0.1:${server.address().port}`;
process.env.SGA_MINT_ADDRESS = mint.toBase58();
process.env.TREASURY_SECRET_KEY = encodeBase58(treasury.secretKey);
const { default: shop } = await import('../api/shop.js');
const { makeSession } = await import('../lib/tokens.js');
const { loadTreasury } = await import('../lib/payout.js');

async function call(token, body) {
  const req = { method: 'POST', headers: token ? { authorization: 'Bearer ' + token } : {}, body };
  let status, out;
  const res = { setHeader() {}, end(s) { out = JSON.parse(s); }, set statusCode(v) { status = v; } };
  await shop(req, res);
  return { status, out };
}
const tok = makeSession(player.publicKey.toBase58());
const walletSign = (txB64) => {          // what the wallet does: fill in the player's signature slot
  const bytes = Buffer.from(txB64, 'base64');
  const msg = bytes.subarray(129);
  const key = loadTreasury(encodeBase58(player.secretKey)).privateKey;
  bytes.set(edSign(null, msg, key), 65);
  return bytes;
};

assert.equal((await call('', { action: 'order', item: 'skin_x' })).status, 401);
assert.equal((await call(tok, { action: 'order', item: '../bad' })).status, 400);
let r = await call(tok, { action: 'order', item: 'skin_neon' });
assert.equal(r.status, 200, JSON.stringify(r.out));
assert.equal(r.out.price, 1);
// what the wallet will be shown
const unsigned = Transaction.from(Buffer.from(r.out.tx, 'base64'));
assert.equal(unsigned.feePayer.toBase58(), treasury.publicKey.toBase58(), 'treasury pays the fee');
const ix = unsigned.instructions[0];
assert.equal(ix.data[0], 12);
assert.equal(ix.data.readBigUInt64LE(1), 1000000n, '1 coin');
assert.equal(ix.keys[0].pubkey.toBase58(), getAssociatedTokenAddressSync(mint, player.publicKey).toBase58(), 'from player');
assert.equal(ix.keys[2].pubkey.toBase58(), getAssociatedTokenAddressSync(mint, treasury.publicKey).toBase58(), 'to treasury');
assert.equal(ix.keys[3].pubkey.toBase58(), player.publicKey.toBase58());
assert.ok(ix.keys[3].isSigner && !ix.keys[3].isWritable);
assert.match(unsigned.instructions[1].data.toString(), /^solarkart:buy:skin_neon:/);

// tampered: wallet changed the message
const bad = walletSign(r.out.tx); bad[bad.length - 1] ^= 1;
assert.equal((await call(tok, { action: 'pay', order: r.out.order, tx: bad.toString('base64') })).status, 400);
// unsigned
assert.equal((await call(tok, { action: 'pay', order: r.out.order, tx: r.out.tx })).status, 400);
// someone else's order
const other = makeSession(Keypair.generate().publicKey.toBase58());
assert.equal((await call(other, { action: 'pay', order: r.out.order, tx: walletSign(r.out.tx).toString('base64') })).status, 400);
assert.equal(sent.length, 0, 'nothing sent yet');

r = await call(tok, { action: 'pay', order: r.out.order, tx: walletSign(r.out.tx).toString('base64') });
assert.equal(r.status, 200, JSON.stringify(r.out));
assert.equal(r.out.item, 'skin_neon');
const final = Transaction.from(sent[0]);
assert.ok(final.verifySignatures(), 'both signatures valid');

balance = '0';
assert.equal((await call(tok, { action: 'order', item: 'skin_neon' })).status, 402, 'not enough');
server.close();
console.log('shop tests passed');
