// Sends test coins (SPL tokens) from the treasury wallet to a player.
// Server only. TREASURY_SECRET_KEY must never reach the game, the browser or GitHub.
import { Connection, Keypair, PublicKey, Transaction } from '@solana/web3.js';
import {
  getAssociatedTokenAddressSync, createAssociatedTokenAccountIdempotentInstruction,
  createTransferCheckedInstruction, unpackMint, TOKEN_PROGRAM_ID, TOKEN_2022_PROGRAM_ID,
} from '@solana/spl-token';
import { decodeBase58 } from './base58.js';

/** Treasury key from the env: Phantom/Solflare "private key" (base58) or a JSON array of 64 numbers. */
export function loadTreasury(raw = process.env.TREASURY_SECRET_KEY || '') {
  const s = raw.trim();
  if (!s) throw new Error('TREASURY_SECRET_KEY is not set');
  const bytes = s.startsWith('[') ? Uint8Array.from(JSON.parse(s)) : Uint8Array.from(decodeBase58(s));
  if (bytes.length !== 64) throw new Error('TREASURY_SECRET_KEY must be a 64-byte key');
  return Keypair.fromSecretKey(bytes);
}

/** Builds + signs the transfer (pure: no network). Creates the player's token account if missing. */
export function buildTransfer({ treasury, mint, tokenProgram, decimals, recipient, rawAmount, blockhash, lastValidBlockHeight }) {
  const from = getAssociatedTokenAddressSync(mint, treasury.publicKey, false, tokenProgram);
  const to = getAssociatedTokenAddressSync(mint, recipient, true, tokenProgram);
  const tx = new Transaction({ feePayer: treasury.publicKey, blockhash, lastValidBlockHeight });
  tx.add(createAssociatedTokenAccountIdempotentInstruction(treasury.publicKey, to, recipient, mint, tokenProgram));
  tx.add(createTransferCheckedInstruction(from, mint, to, treasury.publicKey, rawAmount, decimals, [], tokenProgram));
  tx.sign(treasury);
  return tx;
}

/** Sends `amount` whole coins of `mintAddress` to `recipientAddress`. Returns { signature }. */
export async function sendTokens({ rpcUrl, mintAddress, recipientAddress, amount, treasury = loadTreasury() }) {
  const conn = new Connection(rpcUrl, 'confirmed');
  const mint = new PublicKey(mintAddress);
  const recipient = new PublicKey(recipientAddress);
  const info = await conn.getAccountInfo(mint, 'confirmed');
  if (!info) throw new Error('Coin not found on this network (wrong SGA_MINT_ADDRESS or SOLANA_RPC_URL?)');
  const tokenProgram = info.owner.equals(TOKEN_2022_PROGRAM_ID) ? TOKEN_2022_PROGRAM_ID : TOKEN_PROGRAM_ID;
  const { decimals } = unpackMint(mint, info, tokenProgram);
  const rawAmount = BigInt(amount) * 10n ** BigInt(decimals);
  const bh = await conn.getLatestBlockhash('confirmed');
  const tx = buildTransfer({ treasury, mint, tokenProgram, decimals, recipient, rawAmount, ...bh });
  const signature = await conn.sendRawTransaction(tx.serialize(), { skipPreflight: false, maxRetries: 3 });
  // Poll instead of websockets: works on serverless.
  const deadline = Date.now() + 25000;
  while (Date.now() < deadline) {
    const { value } = await conn.getSignatureStatuses([signature]);
    const st = value && value[0];
    if (st && st.err) throw new Error('Transfer failed on-chain');
    if (st && (st.confirmationStatus === 'confirmed' || st.confirmationStatus === 'finalized')) return { signature };
    await new Promise((r) => setTimeout(r, 800));
  }
  throw new Error('Transfer not confirmed in time (check the wallet in a minute)');
}
