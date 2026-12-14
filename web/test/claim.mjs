// Tests /api/claim against a fake Solana RPC (no network needed).
import http from 'node:http';
import assert from 'node:assert/strict';
import { Keypair, PublicKey, Transaction } from '@solana/web3.js';
import { TOKEN_PROGRAM_ID, getAssociatedTokenAddressSync } from '@solana/spl-token';
import { encodeBase58 } from '../lib/base58.js';

const treasury = Keypair.generate();
const mint = Keypair.generate().publicKey;
const player = Keypair.generate().publicKey;

const sent = [];
const mintData = Buffer.alloc(82); mintData.writeUInt8(6, 44); mintData.writeUInt8(1, 45);   // 6 decimals, initialized
const server = http.createServer((req, res) => {
  let b = ''; req.on('data', (c) => b += c); req.on('end', () => {
    const { id, method, params } = JSON.parse(b);
    const ctx = { slot: 1 };
    let result;
    if (method === 'getAccountInfo') result = { context: ctx, value: { data: { parsed: { info: { decimals: 6 }, type: 'mint' }, program: 'spl-token' }, executable: false, lamports: 1, owner: TOKEN_PROGRAM_ID.toBase58(), rentEpoch: 0 } };
    else if (method === 'getLatestBlockhash') result = { context: ctx, value: { blockhash: encodeBase58(Buffer.alloc(32, 7)), lastValidBlockHeight: 100 } };
    else if (method === 'sendTransaction') { sent.push(Buffer.from(params[0], 'base64')); result = 'SIG' + sent.length; }
    else if (method === 'getSignatureStatuses') result = { context: ctx, value: [{ slot: 1, confirmations: 1, err: null, confirmationStatus: 'confirmed' }] };
    res.setHeader('content-type', 'application/json');
    res.end(JSON.stringify({ jsonrpc: '2.0', id, result }));
  });
});
await new Promise((r) => server.listen(0, r));

process.env.SESSION_SECRET = 'x'.repeat(40);
process.env.SOLANA_RPC_URL = `http://127.0.0.1:${server.address().port}`;
process.env.SGA_MINT_ADDRESS = mint.toBase58();
process.env.TREASURY_SECRET_KEY = JSON.stringify(Array.from(treasury.secretKey));
process.env.CLAIM_MAX = '500';
process.env.CLAIM_COOLDOWN_S = '30';

const { default: claim } = await import('../api/claim.js');
// a base58 key (wallet export format) also loads
const { loadTreasury } = await import('../lib/payout.js');
assert.equal(loadTreasury(encodeBase58(treasury.secretKey)).address, treasury.publicKey.toBase58());
const { makeSession } = await import('../lib/tokens.js');

async function call(token, body, method = 'POST') {
  const req = { method, headers: token ? { authorization: 'Bearer ' + token } : {}, body };
  let status, out;
  const res = { setHeader() {}, end(s) { out = JSON.parse(s); }, set statusCode(v) { status = v; } };
  await claim(req, res);
  return { status, out };
}

let r = await call('', { coins: 10 });
assert.equal(r.status, 401, 'no login is refused');
r = await call(makeSession(player.toBase58()), { coins: 0 });
assert.equal(r.status, 400, 'zero coins refused');
r = await call(makeSession(player.toBase58()), { coins: 9999 });
assert.equal(r.status, 200, JSON.stringify(r.out));
assert.equal(r.out.amount, 500, 'capped at CLAIM_MAX');
assert.equal(r.out.signature, 'SIG1');
r = await call(makeSession(player.toBase58()), { coins: 5 });
assert.equal(r.status, 429, 'cooldown');
assert.equal(sent.length, 1);

// Inspect the transaction that went to the "chain".
const tx = Transaction.from(sent[0]);
assert.ok(tx.verifySignatures(), 'signed by the treasury');
assert.equal(tx.feePayer.toBase58(), treasury.publicKey.toBase58());
assert.equal(tx.instructions.length, 2, 'create token account + transfer');
const ix = tx.instructions[1];
assert.equal(ix.data[0], 12, 'TransferChecked');
assert.equal(ix.data.readBigUInt64LE(1), 500n * 10n ** 6n, 'amount in raw units');
assert.equal(ix.data[9], 6, 'decimals');
const dest = getAssociatedTokenAddressSync(mint, player);
assert.equal(ix.keys[2].pubkey.toBase58(), dest.toBase58(), 'goes to the player token account');
assert.equal(ix.keys[0].pubkey.toBase58(), getAssociatedTokenAddressSync(mint, treasury.publicKey).toBase58(), 'from the treasury token account');
assert.equal(tx.instructions[0].programId.toBase58(), 'ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL');
assert.equal(tx.instructions[0].keys[1].pubkey.toBase58(), dest.toBase58());
assert.ok(tx.instructions[0].keys[0].isSigner && tx.instructions[0].keys[0].isWritable, 'treasury pays');
// address derivation matches the official library for many random wallets
const { associatedTokenAddress } = await import('../lib/payout.js');
for (let i = 0; i < 300; i++) {
  const o = Keypair.generate().publicKey, m = Keypair.generate().publicKey;
  assert.equal(new PublicKey(associatedTokenAddress(o.toBytes(), m.toBytes(), TOKEN_PROGRAM_ID.toBytes())).toBase58(), getAssociatedTokenAddressSync(m, o).toBase58());
}
// Another player is not blocked by the cooldown.
const other = Keypair.generate().publicKey;
r = await call(makeSession(other.toBase58()), { coins: 3 });
assert.equal(r.status, 200);
server.close();
console.log('claim tests passed');
