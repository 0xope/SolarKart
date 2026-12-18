// "Wallet signs, server sends" shop payments (lib/payout.js sendSignedPayment): a real
// payment transaction, signed by the player, sent by the server; wrong payer / bad
// signature / expired approvals are refused with clear messages.
// Optional cross-check with the official library when SOLANA_WEB3 points at it.
import assert from 'node:assert/strict';
import { generateKeyPairSync, sign as edSign } from 'node:crypto';
import { encodeBase58 } from '../lib/base58.js';
process.env.TREASURY_SECRET_KEY ||= '';
const pay = await import('../lib/payout.js');

const keyPair = () => {
  const k = generateKeyPairSync('ed25519');
  return { k, pub: Buffer.from(k.publicKey.export({ format: 'jwk' }).x, 'base64url') };
};
const player = keyPair(); const treasury = keyPair(); const other = keyPair();
const mint = keyPair().pub;
const TOKEN = 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';
const { message } = pay.buildPaymentMessage({
  treasuryPub: treasury.pub, player: player.pub, mint, tokenProgram: Uint8Array.from(Buffer.from(await import('../lib/base58.js').then((m) => m.decodeBase58(TOKEN)))),
  decimals: 6, rawAmount: 1000000n, memo: 'solarkart:buy:skin_x:abc', blockhash: encodeBase58(Buffer.alloc(32, 7)),
});
const unsigned = pay.unsignedTransaction(message);
const signedBy = (kp) => { const t = Buffer.from(unsigned); edSign(null, message, kp.k.privateKey).copy(t, 1); return t; };

let sent = null; let rpcError = null;
globalThis.fetch = async (_url, opt) => {
  const b = JSON.parse(opt.body);
  const out = (result) => ({ ok: true, json: async () => ({ result }) });
  if (b.method === 'sendTransaction') {
    if (rpcError) return { ok: true, json: async () => ({ error: { code: -32002, message: rpcError } }) };
    sent = Buffer.from(b.params[0], 'base64'); return out('SIG123');
  }
  if (b.method === 'getSignatureStatuses') return out({ value: [{ confirmationStatus: 'confirmed', err: null }] });
  return out(null);
};
const wallet = encodeBase58(player.pub);
let pass = 0; const ok = (c, w) => { assert.ok(c, w); pass++; console.log('  ok ' + w); };

const good = signedBy(player);
ok(await pay.sendSignedPayment({ rpcUrl: 'x', txBytes: good, wallet }) === 'SIG123' && sent.equals(good), 'signed payment sent by the server, unchanged');
await assert.rejects(pay.sendSignedPayment({ rpcUrl: 'x', txBytes: signedBy(player), wallet: encodeBase58(other.pub) }), /ANOTHER WALLET/); ok(true, 'payment from another wallet refused');
await assert.rejects(pay.sendSignedPayment({ rpcUrl: 'x', txBytes: signedBy(other), wallet }), /SIGNATURE IS NOT VALID/); ok(true, 'bad signature refused');
await assert.rejects(pay.sendSignedPayment({ rpcUrl: 'x', txBytes: Buffer.from(unsigned), wallet }), /SIGNATURE IS NOT VALID/); ok(true, 'unsigned transaction refused');
rpcError = 'Transaction simulation failed: Blockhash not found';
await assert.rejects(pay.sendSignedPayment({ rpcUrl: 'x', txBytes: good, wallet }), /TOOK TOO LONG/); ok(true, 'expired approval: "took too long, try again"');
rpcError = 'Transaction simulation failed: Error processing Instruction 0: custom program error: 0x1';
await assert.rejects(pay.sendSignedPayment({ rpcUrl: 'x', txBytes: good, wallet }), /NOT ENOUGH/); ok(true, 'empty balance: "not enough SGA or SOL"');

if (process.env.SOLANA_WEB3) {
  const { Transaction, VersionedTransaction } = await import(process.env.SOLANA_WEB3);
  const t = Transaction.from(good);
  ok(t.feePayer.toBase58() === wallet && t.verifySignatures(), 'official library: same payer, signature valid');
  const v = VersionedTransaction.deserialize(good);
  ok(v.message.staticAccountKeys[0].toBase58() === wallet, 'official library: versioned parse agrees');
}
console.log(`shop submit: ${pass} checks passed`);
