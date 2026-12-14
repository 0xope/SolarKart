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
// The player pays the treasury in coins; the TREASURY pays the network fee, so players
// need no SOL. The server builds the payment, the player's wallet signs it (sign only),
// then the server checks it is exactly the payment it built, adds the treasury
// signature and sends it.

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

/** Unsigned payment message: player -> treasury, `rawAmount`, with a memo naming the order. */
export function buildPaymentMessage({ treasuryPub, player, mint, tokenProgram, decimals, rawAmount, memo, blockhash }) {
  const from = associatedTokenAddress(player, mint, tokenProgram);
  const to = associatedTokenAddress(treasuryPub, mint, tokenProgram);
  // [fee payer (signer, writable), player (signer, read-only), writable, read-only...]
  const accounts = [treasuryPub, player, from, to, mint, tokenProgram, key(MEMO_PROGRAM)];
  const amount = Buffer.alloc(8); amount.writeBigUInt64LE(BigInt(rawAmount));
  const memoBytes = [...Buffer.from(memo, 'utf8')];
  const ixs = [
    { program: 5, keys: [2, 4, 3, 1], data: [12, ...amount, decimals] },   // TransferChecked
    { program: 6, keys: [], data: memoBytes },                              // Memo
  ];
  const msg = [2, 1, 3, ...compact(accounts.length)];
  for (const a of accounts) msg.push(...a);
  msg.push(...key(blockhash), ...compact(ixs.length));
  for (const ix of ixs) msg.push(ix.program, ...compact(ix.keys.length), ...ix.keys, ...compact(ix.data.length), ...ix.data);
  return { message: Buffer.from(msg), playerTokenAccount: encodeBase58(from) };
}

/** Full transaction bytes with two empty signature slots (what the wallet signs). */
export function unsignedTransaction(message) {
  return Buffer.concat([Buffer.from(compact(2)), Buffer.alloc(128), message]);
}

export function sha256hex(buf) { return createHash('sha256').update(buf).digest('hex'); }

/** Splits a 2-signer transaction. Returns { message, sigs: [treasury, player] } or null. */
export function parseTwoSignerTx(bytes) {
  if (!bytes || bytes.length < 1 + 128 + 3 || bytes[0] !== 2) return null;
  return { sigs: [bytes.subarray(1, 65), bytes.subarray(65, 129)], message: bytes.subarray(129) };
}

export function verifySignature(message, signature, publicKey) {
  const spki = Buffer.concat([Buffer.from('302a300506032b6570032100', 'hex'), Buffer.from(publicKey)]);
  try { return edVerify(null, message, createPublicKey({ key: spki, format: 'der', type: 'spki' }), signature); }
  catch { return false; }
}

/** Treasury signs `message` and the full transaction is sent + confirmed. */
export async function cosignAndSend({ rpcUrl, message, playerSig, treasury }) {
  const treasurySig = edSign(null, message, treasury.privateKey);
  const bytes = Buffer.concat([Buffer.from(compact(2)), treasurySig, Buffer.from(playerSig), message]);
  let signature;
  try {
    signature = await rpc(rpcUrl, 'sendTransaction', [bytes.toString('base64'), { encoding: 'base64', preflightCommitment: 'confirmed', maxRetries: 3 }]);
  } catch (e) {
    if (/already been processed/i.test(String(e.message))) signature = encodeBase58(treasurySig);
    else throw e;
  }
  await waitConfirmed(rpcUrl, signature);
  return { signature };
}

async function waitConfirmed(rpcUrl, signature) {
  const deadline = Date.now() + 25000;
  while (Date.now() < deadline) {
    const st = await rpc(rpcUrl, 'getSignatureStatuses', [[signature]]);
    const s = st && st.value && st.value[0];
    if (s && s.err) throw new Error('Payment failed on-chain');
    if (s && (s.confirmationStatus === 'confirmed' || s.confirmationStatus === 'finalized')) return;
    await new Promise((r) => setTimeout(r, 800));
  }
  throw new Error('Payment not confirmed in time (check your wallet in a minute)');
}
