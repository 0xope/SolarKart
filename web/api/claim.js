// POST /api/claim  (Authorization: Bearer <session token>)  ->  { ok, amount, signature }
// Sends the signed-in player's WON SGA from the treasury to their wallet.
// What can be claimed is decided by the SERVER: the race server reports every online match
// to api/results.js, which credits the winnings (lib/earnings.js, supabase/sga_earnings.sql).
// Anything the game sends in the body is ignored, so a player can't claim more than they won.
import { json } from '../lib/http.js';
import { readToken } from '../lib/tokens.js';
import { isSolanaAddress } from '../lib/base58.js';
import { addHistory } from '../lib/history.js';
import { earningsReady, takePending, settleClaim } from '../lib/earnings.js';

const MAX_PER_CLAIM = () => Math.max(1, Number(process.env.CLAIM_MAX || 1000));
const COOLDOWN_S = () => Math.max(0, Number(process.env.CLAIM_COOLDOWN_S || 30));
const lastClaim = new Map();           // wallet -> ms (per server instance: a speed bump; the real guard is sga_take)
const MAINNET = () => !/devnet|testnet|127\.0\.0\.1|localhost/.test(process.env.SOLANA_RPC_URL || 'devnet');

export default async function handler(req, res) {
  if (req.method !== 'POST') return json(res, 405, { error: 'POST only' });
  let session;
  try {
    const h = String(req.headers.authorization || '');
    session = readToken(h.startsWith('Bearer ') ? h.slice(7) : '', 'session');
  } catch (e) { return json(res, 500, { error: 'Server not set up (SESSION_SECRET)' }); }
  if (!session || !isSolanaAddress(session.sub)) return json(res, 401, { error: 'SIGN IN AGAIN' });
  const wallet = session.sub;

  const rpcUrl = process.env.SOLANA_RPC_URL || 'https://api.devnet.solana.com';
  const mint = process.env.SGA_MINT_ADDRESS || '';
  if (!isSolanaAddress(mint) || !process.env.TREASURY_SECRET_KEY || !earningsReady()) {
    return json(res, 503, { error: 'CLAIMS NOT SET UP YET' });
  }
  const wait = lastClaim.get(wallet) ? COOLDOWN_S() * 1000 - (Date.now() - lastClaim.get(wallet)) : 0;
  if (wait > 0) return json(res, 429, { error: `WAIT ${Math.ceil(wait / 1000)}S BEFORE CLAIMING AGAIN` });

  let amount = 0;
  try {
    amount = await takePending(wallet, MAX_PER_CLAIM());      // reserved: a second claim can't take it too
  } catch (e) {
    console.error('claim take failed', e && e.message);
    return json(res, 502, { error: 'COULD NOT READ YOUR WINNINGS. TRY AGAIN' });
  }
  if (amount < 1) return json(res, 400, { error: 'NOTHING TO CLAIM' });
  lastClaim.set(wallet, Date.now());
  try {
    const { sendTokens } = await import('../lib/payout.js');   // loaded here so a setup error still answers in JSON
    const { signature } = await sendTokens({ rpcUrl, mintAddress: mint, recipientAddress: wallet, amount });
    await settleClaim(wallet, amount, true).catch((e) => console.error('claim settle failed', e && e.message));
    await addHistory(wallet, 'claim', 'CLAIMED TO WALLET', amount, signature);   // RECENT ACTIVITY
    return json(res, 200, { ok: true, amount, signature });
  } catch (e) {
    const why = String((e && e.message) || e).slice(0, 160);
    console.error('claim failed', why);
    await settleClaim(wallet, amount, false).catch((e2) => console.error('claim refund failed', e2 && e2.message));
    lastClaim.delete(wallet);
    // Test coin: show the reason so setup problems are easy to fix. Mainnet: a plain message.
    return json(res, 502, { error: MAINNET() ? 'COULD NOT SEND RIGHT NOW. YOUR SGA IS SAFE, TRY AGAIN LATER' : 'COULD NOT SEND: ' + why.toUpperCase() });
  }
}
