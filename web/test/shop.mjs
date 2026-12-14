// Tests /api/shop (order -> wallet signs + sends -> server checks on-chain) against a fake Solana RPC.
import http from 'node:http';
import assert from 'node:assert/strict';
import { Keypair, Transaction, SystemInstruction } from '@solana/web3.js';
import { TOKEN_PROGRAM_ID, getAssociatedTokenAddressSync } from '@solana/spl-token';
import { encodeBase58 } from '../lib/base58.js';

const treasury = Keypair.generate();
const mint = Keypair.generate().publicKey;
const player = Keypair.generate();
const playerAta = getAssociatedTokenAddressSync(mint, player.publicKey).toBase58();
const treasuryAta = getAssociatedTokenAddressSync(mint, treasury.publicKey).toBase58();
let tokens = '5000000', lamports = 0;
const sent = [];
const chain = new Map();     // signature -> parsed tx
const server = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    const { id, method, params } = JSON.parse(b);
    const ctx = { slot: 1 }; let result = null;
    if (method === 'getAccountInfo') result = { context: ctx, value: { data: { parsed: { info: { decimals: 6 } } }, owner: TOKEN_PROGRAM_ID.toBase58() } };
    else if (method === 'getLatestBlockhash') result = { context: ctx, value: { blockhash: encodeBase58(Buffer.alloc(32, 9)), lastValidBlockHeight: 100 } };
    else if (method === 'getTokenAccountBalance') { assert.equal(params[0], playerAta); result = { context: ctx, value: { amount: tokens, decimals: 6 } }; }
    else if (method === 'getBalance') result = { context: ctx, value: lamports };
    else if (method === 'sendTransaction') {           // only the treasury's SOL top-up comes through here
      const tx = Transaction.from(Buffer.from(params[0], 'base64'));
      assert.ok(tx.verifySignatures());
      sent.push(tx); lamports += 2000000;
      result = encodeBase58(tx.signatures[0].signature);
    }
    else if (method === 'getSignatureStatuses') result = { context: ctx, value: [{ err: null, confirmationStatus: 'confirmed' }] };
    else if (method === 'getTransaction') result = chain.get(params[0]) || null;
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ jsonrpc: '2.0', id, result }));
  });
});
await new Promise((r) => server.listen(0, r));
process.env.SESSION_SECRET = 'y'.repeat(40);
process.env.SOLANA_RPC_URL = `http://127.0.0.1:${server.address().port}`;
process.env.SGA_MINT_ADDRESS = mint.toBase58();
process.env.TREASURY_SECRET_KEY = encodeBase58(treasury.secretKey);
const { default: shop } = await import('../api/shop.js');
const { makeSession } = await import('../lib/tokens.js');

async function call(token, body) {
  const req = { method: 'POST', headers: token ? { authorization: 'Bearer ' + token } : {}, body };
  let status, out;
  const res = { setHeader() {}, end(s) { out = JSON.parse(s); }, set statusCode(v) { status = v; } };
  await shop(req, res);
  return { status, out };
}
/** What the wallet does: sign + send. The fake chain stores it the way getTransaction(jsonParsed) shows it. */
function walletSignAndSend(txB64, { amount } = {}) {
  const tx = Transaction.from(Buffer.from(txB64, 'base64'));
  tx.sign(player);
  assert.ok(tx.verifySignatures());
  const t = tx.instructions[0], m = tx.instructions[1];
  const raw = (amount ?? t.data.readBigUInt64LE(1)).toString();
  const sig = encodeBase58(tx.signature);
  chain.set(sig, { meta: { err: null }, transaction: { message: { instructions: [
    { program: 'spl-token', parsed: { type: 'transferChecked', info: { authority: t.keys[3].pubkey.toBase58(), source: t.keys[0].pubkey.toBase58(), destination: t.keys[2].pubkey.toBase58(), mint: t.keys[1].pubkey.toBase58(), tokenAmount: { amount: raw, decimals: 6 } } } },
    { program: 'spl-memo', parsed: m.data.toString('utf8') },
  ] } } });
  return sig;
}
const tok = makeSession(player.publicKey.toBase58());

assert.equal((await call('', { action: 'order', item: 'skin_x' })).status, 401);
assert.equal((await call(tok, { action: 'order', item: '../bad' })).status, 400);
let r = await call(tok, { action: 'order', item: 'skin_neon' });
assert.equal(r.status, 200, JSON.stringify(r.out));
assert.equal(sent.length, 1, 'player had no SOL: treasury topped up');
assert.equal(SystemInstruction.decodeTransfer(sent[0].instructions[0]).lamports, 2000000n);
assert.equal(SystemInstruction.decodeTransfer(sent[0].instructions[0]).toPubkey.toBase58(), player.publicKey.toBase58());

// What the wallet shows: a plain payment, the player pays the fee, nobody else signs.
const unsigned = Transaction.from(Buffer.from(r.out.tx, 'base64'));
assert.equal(unsigned.feePayer.toBase58(), player.publicKey.toBase58());
assert.equal(unsigned.signatures.length, 1, 'only the player signs');
const ix = unsigned.instructions[0];
assert.equal(ix.data[0], 12);
assert.equal(ix.data.readBigUInt64LE(1), 1000000n);
assert.equal(ix.keys[0].pubkey.toBase58(), playerAta);
assert.equal(ix.keys[2].pubkey.toBase58(), treasuryAta);
assert.match(unsigned.instructions[1].data.toString(), /^solarkart:buy:skin_neon:[0-9a-f]{12}$/);

// paying less is refused
const cheap = walletSignAndSend(r.out.tx, { amount: 1n });
assert.equal((await call(tok, { action: 'pay', order: r.out.order, signature: cheap })).status, 502);
// someone else's order
const other = makeSession(Keypair.generate().publicKey.toBase58());
const good = walletSignAndSend(r.out.tx);
assert.equal((await call(other, { action: 'pay', order: r.out.order, signature: good })).status, 400);
// a payment for another order (different memo) can't unlock this one
const r2 = await call(tok, { action: 'order', item: 'kart_viper' });
assert.equal(sent.length, 1, 'no second top-up: player has SOL now');
assert.equal((await call(tok, { action: 'pay', order: r2.out.order, signature: good })).status, 502);
// the real payment
r = await call(tok, { action: 'pay', order: r.out.order, signature: good });
assert.equal(r.status, 200, JSON.stringify(r.out));
assert.equal(r.out.item, 'skin_neon');

tokens = '0';
assert.equal((await call(tok, { action: 'order', item: 'skin_neon' })).status, 402, 'not enough SGA');
server.close();
console.log('shop tests passed');
