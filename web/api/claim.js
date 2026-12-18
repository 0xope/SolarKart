// POST /api/claim  (Authorization: Bearer <session token>)  { coins }  ->  { ok, amount, signature }
// TEST VERSION: swaps race coins for test coins (tSGA) 1:1 (CLAIM_RATE), sent from the treasury
// wallet to the signed-in player's wallet.
// WARNING: the server cannot verify coins earned in the game yet (they live on the player's
// device), so this is safe only for a worthless devnet coin. Before mainnet, coins must be
// earned and stored on the server (online match results).
import { json, readJson } from '../lib/http.js';
import { readToken } from '../lib/tokens.js';
import { isSolanaAddress } from '../lib/base58.js';
import { addHistory } from '../lib/history.js';

const MAX_PER_CLAIM = () => Math.max(1, Number(process.env.CLAIM_MAX || 1000));
const RATE = () => Math.max(0, Number(process.env.CLAIM_RATE || 1));        // tSGA per coin
const COOLDOWN_S = () => Math.max(0, Number(process.env.CLAIM_COOLDOWN_S || 30));
const lastClaim = new Map();           // wallet -> ms (per server instance: a speed bump, not a hard limit)
const busy = new Set();                // wallets with a claim in flight

export default async function handler(req, res) {
  if (req.method !== 'POST') return json(res, 405, { error: 'POST only' });
  let session;
  try {
    const h = String(req.headers.authorization || '');
    session = readToken(h.startsWith('Bearer ') ? h.slice(7) : '', 'session');
  } catch (e) { return json(res, 500, { error: 'Server not set up (SESSION_SECRET)' }); }
  if (!session || !isSolanaAddress(session.sub)) return json(res, 401, { error: 'SIGN IN AGAIN' });
  const wallet = session.sub;

  const body = await readJson(req);
  const coins = Math.floor(Number(body && body.coins));
  if (!Number.isFinite(coins) || coins < 1) return json(res, 400, { error: 'NOTHING TO CLAIM' });
  const rpcUrl = process.env.SOLANA_RPC_URL || 'https://api.devnet.solana.com';
  const mint = process.env.SGA_MINT_ADDRESS || '';
  if (!isSolanaAddress(mint) || !process.env.TREASURY_SECRET_KEY) return json(res, 503, { error: 'CLAIMS NOT SET UP YET' });

  const wait = lastClaim.get(wallet) ? COOLDOWN_S() * 1000 - (Date.now() - lastClaim.get(wallet)) : 0;
  if (wait > 0) return json(res, 429, { error: `WAIT ${Math.ceil(wait / 1000)}S BEFORE CLAIMING AGAIN` });
  if (busy.has(wallet)) return json(res, 429, { error: 'CLAIM ALREADY RUNNING' });

  const spend = Math.min(coins, MAX_PER_CLAIM());       // coins actually used
  const amount = Math.floor(spend * RATE());            // tSGA sent
  if (amount < 1) return json(res, 400, { error: 'NOTHING TO CLAIM' });
  busy.add(wallet);
  try {
    const { sendTokens } = await import('../lib/payout.js');   // loaded here so a setup error still answers in JSON
    const { signature } = await sendTokens({ rpcUrl, mintAddress: mint, recipientAddress: wallet, amount });
    lastClaim.set(wallet, Date.now());
    await addHistory(wallet, 'claim', 'CLAIMED TO WALLET', amount, signature);   // RECENT ACTIVITY
    return json(res, 200, { ok: true, coins: spend, amount, signature });
  } catch (e) {
    const why = String((e && e.message) || e).slice(0, 160);
    console.error('claim failed', why);
    // Test coin only: show the reason so setup problems are easy to fix. Hide it before mainnet.
    return json(res, 502, { error: 'COULD NOT SEND: ' + why.toUpperCase() });
  } finally {
    busy.delete(wallet);
  }
}
