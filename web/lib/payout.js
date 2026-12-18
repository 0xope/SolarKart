// Sends test coins (SPL tokens) from the treasury wallet to a player.
// No npm packages: built with Node's own crypto (the Solana libraries fail to load on Vercel).
// Server only. TREASURY_SECRET_KEY must never reach the game, the browser or GitHub.
import { createHash, createPrivateKey, createPublicKey, sign as edSign, verify as edVerify } from 'node:crypto';
import { decodeBase58, encodeBase58 } from './base58.js';

const TOKEN_PROGRAM = 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';
const TOKEN_2022_PROGRAM = 'TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb';
const ATA_PROGRAM = 'ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL';
const SYSTEM_PROGRAM = '11111111111111111111111111111111';
const MEMO_PROGRAM = 'MemoSq4gqABAXKb96qnH8TysNcWxMyWCqXgDLGmfcHr';
const key = (s) => Uint8Array.from(decodeBase58(s, 128) || []);

// ---- ed25519 "is this 32-byte value a curve point?" (needed to find token account addresses)
const P = 2n ** 255n - 19n;
const D = (-121665n * inv(121666n)) % P;
const SQRT_M1 = pow(2n, (P - 1n) / 4n);
function mod(a) { const r = a % P; return r >= 0n ? r : r + P; }
function pow(b, e) { let r = 1n; b = mod(b); while (e > 0n) { if (e & 1n) r = r * b % P; b = b * b % P; e >>= 1n; } return r; }
function inv(a) { return pow(a, P - 2n); }
export function isOnCurve(bytes) {
  const b = Uint8Array.from(bytes);
  const sign = b[31] >> 7; b[31] &= 0x7f;
  let y = 0n; for (let i = 31; i >= 0; i--) y = (y << 8n) | BigInt(b[i]);
  if (y >= P) return false;
  const u = mod(y * y - 1n), v = mod(D * y * y + 1n);
  let x = mod(u * pow(v, 3n) * pow(u * pow(v, 7n), (P - 5n) / 8n));
  const vx2 = mod(v * x * x);
  if (vx2 === mod(-u)) x = mod(x * SQRT_M1);
  else if (vx2 !== u) return false;
  return !(x === 0n && sign === 1);
}

export function findProgramAddress(seeds, programId) {
  for (let bump = 255; bump >= 0; bump--) {
    const h = createHash('sha256');
    for (const s of seeds) h.update(s);
    h.update(Uint8Array.of(bump)).update(programId).update(Buffer.from('ProgramDerivedAddress'));
    const out = h.digest();
    if (!isOnCurve(out)) return Uint8Array.from(out);
  }
  throw new Error('No program address');
}

/** The player's (or treasury's) token account for this coin. */
export function associatedTokenAddress(owner, mint, tokenProgram) {
  return findProgramAddress([owner, tokenProgram, mint], key(ATA_PROGRAM));
}

// ---- keys + signing
/** Treasury key from the env: wallet "private key" export (base58) or a JSON array of 64 numbers. */
export function loadTreasury(raw = process.env.TREASURY_SECRET_KEY || '') {
  const s = raw.trim();
  if (!s) throw new Error('TREASURY_SECRET_KEY is not set');
  const bytes = s.startsWith('[') ? Uint8Array.from(JSON.parse(s)) : Uint8Array.from(decodeBase58(s, 128) || []);
  if (bytes.length !== 64) throw new Error('TREASURY_SECRET_KEY must be a 64-byte key');
  const pkcs8 = Buffer.concat([Buffer.from('302e020100300506032b657004220420', 'hex'), bytes.subarray(0, 32)]);
  const privateKey = createPrivateKey({ key: pkcs8, format: 'der', type: 'pkcs8' });
  const publicKey = bytes.subarray(32, 64);
  // the two halves must belong together
  const check = createPrivateKey({ key: pkcs8, format: 'der', type: 'pkcs8' });
  const derived = Buffer.from(check.export({ format: 'jwk' }).x, 'base64url');
  if (!derived.equals(Buffer.from(publicKey))) throw new Error('TREASURY_SECRET_KEY is not a valid wallet key');
  return { publicKey, privateKey, address: encodeBase58(publicKey) };
}

function compact(n) {           // Solana "shortvec" length
  const out = [];
  for (;;) { let b = n & 0x7f; n >>= 7; if (n) { out.push(b | 0x80); } else { out.push(b); return out; } }
}

/** Builds + signs the transfer (pure: no network). Creates the player's token account if missing. */
export function buildTransfer({ treasury, mint, tokenProgram, decimals, recipient, rawAmount, blockhash }) {
  const from = associatedTokenAddress(treasury.publicKey, mint, tokenProgram);
  const to = associatedTokenAddress(recipient, mint, tokenProgram);
  // account order: signer+writable, writable, read-only
  const accounts = [treasury.publicKey, from, to, recipient, mint, key(SYSTEM_PROGRAM), tokenProgram, key(ATA_PROGRAM)];
  const [PAYER, FROM, TO, OWNER, MINT, SYS, TOKEN, ATA] = accounts.map((_, i) => i);
  const amount = Buffer.alloc(8); amount.writeBigUInt64LE(BigInt(rawAmount));
  const ixs = [
    { program: ATA, keys: [PAYER, TO, OWNER, MINT, SYS, TOKEN], data: [1] },                     // CreateIdempotent
    { program: TOKEN, keys: [FROM, MINT, TO, PAYER], data: [12, ...amount, decimals] },            // TransferChecked
  ];
  const msg = [1, 0, 5, ...compact(accounts.length)];
  for (const a of accounts) msg.push(...a);
  msg.push(...key(blockhash), ...compact(ixs.length));
  for (const ix of ixs) msg.push(ix.program, ...compact(ix.keys.length), ...ix.keys, ...compact(ix.data.length), ...ix.data);
  const message = Buffer.from(msg);
  const signature = edSign(null, message, treasury.privateKey);
  return { bytes: Buffer.concat([Buffer.from(compact(1)), signature, message]), signature: encodeBase58(signature) };
}

export async function rpc(url, method, params) {
  const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) });
  if (!r.ok) throw new Error(`RPC HTTP ${r.status}`);
  const d = await r.json();
  if (d.error) throw new Error(d.error.message || 'RPC error');
  return d.result;
}

/** Sends `amount` whole coins of `mintAddress` to `recipientAddress`. Returns { signature }. */
export async function sendTokens({ rpcUrl, mintAddress, recipientAddress, amount, treasury = loadTreasury() }) {
  if (recipientAddress === treasury.address) throw new Error('Cannot send to the treasury itself');
  const info = await rpc(rpcUrl, 'getAccountInfo', [mintAddress, { encoding: 'jsonParsed', commitment: 'confirmed' }]);
  const acc = info && info.value;
  if (!acc) throw new Error('Coin not found on this network (check SGA_MINT_ADDRESS / SOLANA_RPC_URL)');
  if (acc.owner !== TOKEN_PROGRAM && acc.owner !== TOKEN_2022_PROGRAM) throw new Error('SGA_MINT_ADDRESS is not a token');
  const decimals = Number(acc.data && acc.data.parsed && acc.data.parsed.info && acc.data.parsed.info.decimals);
  if (!Number.isInteger(decimals)) throw new Error('Could not read the coin decimals');
  const bh = await rpc(rpcUrl, 'getLatestBlockhash', [{ commitment: 'confirmed' }]);
  const tx = buildTransfer({
    treasury, mint: key(mintAddress), tokenProgram: key(acc.owner), decimals, recipient: key(recipientAddress),
    rawAmount: BigInt(amount) * 10n ** BigInt(decimals), blockhash: bh.value.blockhash,
  });
  const signature = await rpc(rpcUrl, 'sendTransaction', [tx.bytes.toString('base64'), { encoding: 'base64', preflightCommitment: 'confirmed', maxRetries: 3 }]);
  const deadline = Date.now() + 25000;          // poll: works on serverless
  while (Date.now() < deadline) {
    const st = await rpc(rpcUrl, 'getSignatureStatuses', [[signature]]);
    const s = st && st.value && st.value[0];
    if (s && s.err) throw new Error('Transfer failed on-chain');
    if (s && (s.confirmationStatus === 'confirmed' || s.confirmationStatus === 'finalized')) return { signature };
    await new Promise((r) => setTimeout(r, 800));
  }
  throw new Error('Transfer not confirmed in time (check the wallet in a minute)');
}

// ------------------------------------------------------------------ shop payments
// Normal Solana dapp pattern (what wallet safety checks expect): the server builds a plain
// payment player -> treasury with a memo naming the order; the PLAYER's wallet signs and
// sends it and pays the tiny network fee. The server then reads the confirmed transaction
// from the chain and checks it. If the player has no SOL, the treasury first sends a little.

/** Reads the coin's token program + decimals. */
export async function mintInfo(rpcUrl, mintAddress) {
  const info = await rpc(rpcUrl, 'getAccountInfo', [mintAddress, { encoding: 'jsonParsed', commitment: 'confirmed' }]);
  const acc = info && info.value;
  if (!acc) throw new Error('Coin not found on this network (check SGA_MINT_ADDRESS / SOLANA_RPC_URL)');
  if (acc.owner !== TOKEN_PROGRAM && acc.owner !== TOKEN_2022_PROGRAM) throw new Error('SGA_MINT_ADDRESS is not a token');
  const decimals = Number(acc.data && acc.data.parsed && acc.data.parsed.info && acc.data.parsed.info.decimals);
  if (!Number.isInteger(decimals)) throw new Error('Could not read the coin decimals');
  return { tokenProgram: acc.owner, decimals };
}

function message(header, accounts, ixs, blockhash) {
  const msg = [...header, ...compact(accounts.length)];
  for (const a of accounts) msg.push(...a);
  msg.push(...key(blockhash), ...compact(ixs.length));
  for (const ix of ixs) msg.push(ix.program, ...compact(ix.keys.length), ...ix.keys, ...compact(ix.data.length), ...ix.data);
  return Buffer.from(msg);
}

/** Unsigned payment: player (fee payer + signer) -> treasury token account, with a memo. */
export function buildPaymentMessage({ treasuryPub, player, mint, tokenProgram, decimals, rawAmount, memo, blockhash }) {
  const from = associatedTokenAddress(player, mint, tokenProgram);
  const to = associatedTokenAddress(treasuryPub, mint, tokenProgram);
  const accounts = [player, from, to, mint, tokenProgram, key(MEMO_PROGRAM)];
  const amount = Buffer.alloc(8); amount.writeBigUInt64LE(BigInt(rawAmount));
  const msg = message([1, 0, 3], accounts, [
    { program: 4, keys: [1, 3, 2, 0], data: [12, ...amount, decimals] },   // TransferChecked
    { program: 5, keys: [], data: [...Buffer.from(memo, 'utf8')] },          // Memo
  ], blockhash);
  return { message: msg, playerTokenAccount: encodeBase58(from), treasuryTokenAccount: encodeBase58(to) };
}

/** Transaction bytes with one empty signature slot (the wallet fills it in). */
export function unsignedTransaction(msg) {
  return Buffer.concat([Buffer.from(compact(1)), Buffer.alloc(64), msg]);
}

/** Treasury sends `lamports` SOL to `to` (fee money for players with none). */
export async function sendSol({ rpcUrl, treasury, to, lamports }) {
  const bh = await rpc(rpcUrl, 'getLatestBlockhash', [{ commitment: 'confirmed' }]);
  const data = Buffer.alloc(12); data.writeUInt32LE(2, 0); data.writeBigUInt64LE(BigInt(lamports), 4);
  const msg = message([1, 0, 1], [treasury.publicKey, to, key(SYSTEM_PROGRAM)],
    [{ program: 2, keys: [0, 1], data: [...data] }], bh.value.blockhash);
  const sig = edSign(null, msg, treasury.privateKey);
  const signature = await rpc(rpcUrl, 'sendTransaction', [Buffer.concat([Buffer.from(compact(1)), sig, msg]).toString('base64'),
    { encoding: 'base64', preflightCommitment: 'confirmed' }]);
  await waitConfirmed(rpcUrl, signature);
  return signature;
}

async function waitConfirmed(rpcUrl, signature) {
  const deadline = Date.now() + 25000;
  while (Date.now() < deadline) {
    const st = await rpc(rpcUrl, 'getSignatureStatuses', [[signature]]);
    const s = st && st.value && st.value[0];
    if (s && s.err) throw new Error('Transaction failed on-chain');
    if (s && (s.confirmationStatus === 'confirmed' || s.confirmationStatus === 'finalized')) return;
    await new Promise((r) => setTimeout(r, 800));
  }
  throw new Error('Not confirmed in time (check your wallet in a minute)');
}

/** A payment the player's wallet SIGNED (not sent): the server sends it on the game's own
 *  network. This way it works whatever network the player's wallet app is set to (the
 *  wallet sending it itself fails "Transaction simulation failed" when the wallet is on
 *  mainnet and the game on devnet). Checks only that it is one plain transaction from this
 *  player; what it pays is checked on-chain afterwards by checkPayment.
 *  Returns the transaction signature (base58). */
export async function sendSignedPayment({ rpcUrl, txBytes, wallet }) {
  const tx = Buffer.from(txBytes);
  if (tx.length < 1 + 64 + 3 + 32 || tx.length > 1232) throw new Error('BAD PAYMENT');
  if (tx[0] !== 1) throw new Error('BAD PAYMENT');                   // exactly one signature
  const sig = tx.subarray(1, 65);
  const msg = tx.subarray(65);
  let at = 3;                                                       // legacy message: header(3), then keys
  if (msg[0] & 0x80) at = 4;                                        // v0 message: version byte first
  const nKeys = msg[at];                                            // (< 128 keys: one-byte length)
  if (!nKeys || nKeys > 127) throw new Error('BAD PAYMENT');
  const payer = msg.subarray(at + 1, at + 33);
  if (encodeBase58(payer) !== wallet) throw new Error('THAT PAYMENT IS FROM ANOTHER WALLET');
  const pub = createPublicKey({ key: { kty: 'OKP', crv: 'Ed25519', x: Buffer.from(payer).toString('base64url') }, format: 'jwk' });
  if (!edVerify(null, msg, pub, sig)) throw new Error('THE WALLET SIGNATURE IS NOT VALID');
  let signature;
  try {
    signature = await rpc(rpcUrl, 'sendTransaction', [tx.toString('base64'), { encoding: 'base64', preflightCommitment: 'confirmed', maxRetries: 3 }]);
  } catch (e) {
    const m = String((e && e.message) || e);
    if (/blockhash not found|block height exceeded/i.test(m)) throw new Error('THE PAYMENT TOOK TOO LONG TO APPROVE. TRY AGAIN');
    if (/insufficient|0x1\b|custom program error: 0x1/i.test(m)) throw new Error('NOT ENOUGH SGA OR SOL FOR THIS PAYMENT');
    throw new Error('THE NETWORK REFUSED THE PAYMENT: ' + m.slice(0, 90));
  }
  await waitConfirmed(rpcUrl, signature);
  return signature;
}

/** Reads a sent payment from the chain and checks it paid what the order says. */
export async function checkPayment({ rpcUrl, signature, wallet, mintAddress, treasuryTokenAccount, rawAmount, memo }) {
  const deadline = Date.now() + 25000;
  let tx = null;
  while (Date.now() < deadline) {
    tx = await rpc(rpcUrl, 'getTransaction', [signature, { encoding: 'jsonParsed', commitment: 'confirmed', maxSupportedTransactionVersion: 0 }]);
    if (tx) break;
    await new Promise((r) => setTimeout(r, 1000));
  }
  if (!tx) throw new Error('Payment not found yet (check your wallet in a minute)');
  if (tx.meta && tx.meta.err) throw new Error('Payment failed on-chain');
  const ixs = (tx.transaction && tx.transaction.message && tx.transaction.message.instructions) || [];
  const memoOk = ixs.some((ix) => (ix.program === 'spl-memo' || ix.programId === MEMO_PROGRAM) && ix.parsed === memo);
  const paid = ixs.some((ix) => {
    const p = ix.parsed;
    if (!p || p.type !== 'transferChecked' || !p.info) return false;
    const i = p.info;
    return i.authority === wallet && i.mint === mintAddress && i.destination === treasuryTokenAccount &&
      BigInt((i.tokenAmount && i.tokenAmount.amount) || 0) >= BigInt(rawAmount);
  });
  if (!memoOk || !paid) throw new Error('That transaction is not this payment');
  return true;
}
