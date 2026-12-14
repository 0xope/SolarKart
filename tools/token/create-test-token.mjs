// Creates the Solar Kart TEST coin (tSGA) on Solana DEVNET.
//   cd tools/token && npm install && npm run create
// Safe to re-run: it reuses the treasury wallet and the coin if they already exist.
// Never put the treasury key in the game or the browser. Server only.
import { Connection, Keypair, PublicKey, LAMPORTS_PER_SOL, clusterApiUrl } from '@solana/web3.js';
import { createMint, getOrCreateAssociatedTokenAccount, mintTo, getAccount } from '@solana/spl-token';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const DIR = path.dirname(fileURLToPath(import.meta.url));
const SECRETS = path.join(DIR, '.secrets');
const TREASURY_FILE = path.join(SECRETS, 'treasury.json');
const MINT_FILE = path.join(DIR, 'test-token.json');       // public info only (safe to commit)
const DECIMALS = 6;
const SUPPLY = 1_000_000_000n;                              // whole coins minted to the treasury
const RPC = process.env.SOLANA_RPC || clusterApiUrl('devnet');
const conn = new Connection(RPC, 'confirmed');

function loadOrCreateTreasury() {
  fs.mkdirSync(SECRETS, { recursive: true });
  if (fs.existsSync(TREASURY_FILE)) {
    return Keypair.fromSecretKey(Uint8Array.from(JSON.parse(fs.readFileSync(TREASURY_FILE, 'utf8'))));
  }
  const kp = Keypair.generate();
  fs.writeFileSync(TREASURY_FILE, JSON.stringify(Array.from(kp.secretKey)));
  console.log('Created treasury wallet (secret saved in tools/token/.secrets/treasury.json)');
  return kp;
}

async function ensureSol(kp) {
  let bal = await conn.getBalance(kp.publicKey);
  if (bal >= 0.5 * LAMPORTS_PER_SOL) return;
  console.log('Requesting devnet SOL airdrop...');
  for (const amt of [2, 1]) {
    try {
      const sig = await conn.requestAirdrop(kp.publicKey, amt * LAMPORTS_PER_SOL);
      const bh = await conn.getLatestBlockhash();
      await conn.confirmTransaction({ signature: sig, ...bh }, 'confirmed');
      return;
    } catch (e) { console.log('  airdrop failed:', e.message); }
  }
  console.log(`\nAirdrop is rate limited. Get free devnet SOL at https://faucet.solana.com`);
  console.log(`Wallet address: ${kp.publicKey.toBase58()}  then run this again.`);
  process.exit(1);
}

const treasury = loadOrCreateTreasury();
console.log('Treasury wallet:', treasury.publicKey.toBase58());

if (process.argv.includes('--balance')) {
  const info = JSON.parse(fs.readFileSync(MINT_FILE, 'utf8'));
  const ata = await getOrCreateAssociatedTokenAccount(conn, treasury, new PublicKey(info.mint), treasury.publicKey);
  const acc = await getAccount(conn, ata.address);
  console.log('Treasury holds', Number(acc.amount) / 10 ** DECIMALS, info.symbol);
  process.exit(0);
}

await ensureSol(treasury);

let info = fs.existsSync(MINT_FILE) ? JSON.parse(fs.readFileSync(MINT_FILE, 'utf8')) : null;
if (info) {
  console.log('Test coin already exists:', info.mint);
} else {
  console.log('Creating the coin...');
  const mint = await createMint(conn, treasury, treasury.publicKey, null, DECIMALS);
  const ata = await getOrCreateAssociatedTokenAccount(conn, treasury, mint, treasury.publicKey);
  await mintTo(conn, treasury, mint, ata.address, treasury, SUPPLY * 10n ** BigInt(DECIMALS));
  info = {
    name: 'Solar Kart Test Coin', symbol: 'tSGA', network: 'devnet', decimals: DECIMALS,
    mint: mint.toBase58(), treasury: treasury.publicKey.toBase58(), treasuryTokenAccount: ata.address.toBase58(),
    supply: SUPPLY.toString(),
  };
  fs.writeFileSync(MINT_FILE, JSON.stringify(info, null, 2));
}
console.log('\nDONE');
console.log('Coin (mint):', info.mint);
console.log('Explorer   :', `https://explorer.solana.com/address/${info.mint}?cluster=devnet`);
console.log('Saved to   : tools/token/test-token.json');
