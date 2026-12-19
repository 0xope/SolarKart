// POST /api/shop  (Authorization: Bearer <session token>)
//   { action: "order", item }          -> { tx (base64, unsigned), order, price }
//   { action: "pay", order, signature } -> { ok, item, price, signature }   (wallet sent it)
//   { action: "submit", order, tx }     -> { ok, item, price, signature }   (wallet only signed:
//       base64 signed transaction; the server sends it on the game's network, then checks it)
// Pays for a shop item / garage upgrade in SGA (the test coin on devnet). The player's wallet
// signs and sends a plain payment to the treasury (with a memo naming the order); the server
// then checks that payment on-chain. Players with no SOL get a small top-up from the treasury.
// Test version: every paid item costs SHOP_PRICE (default 1). Ownership is saved on the server
// (lib/inventory.js): the game and the race server read it from there.
import { json, readJson } from '../lib/http.js';
import { readToken, makeToken } from '../lib/tokens.js';
import { isSolanaAddress, decodeBase58 } from '../lib/base58.js';
import { randomBytes } from 'node:crypto';
import { addHistory } from '../lib/history.js';
import { addOwned } from '../lib/inventory.js';

const ITEM_RE = /^[a-z0-9_]{1,48}$/;
const ORDER_TTL_S = 120;
const PRICE = () => Math.max(1, Math.floor(Number(process.env.SHOP_PRICE || 1)));
const MIN_FEE_LAMPORTS = 100000;                                            // 0.0001 SOL
const TOPUP_LAMPORTS = () => Math.max(0, Math.floor(Number(process.env.FEE_TOPUP_LAMPORTS ?? 2000000)));   // 0.002 SOL
const toppedUp = new Map();   // wallet -> ms (speed bump per server instance)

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
  if (!body) return json(res, 400, { error: 'Bad request' });
  const rpcUrl = process.env.SOLANA_RPC_URL || 'https://api.devnet.solana.com';
  const mint = process.env.SGA_MINT_ADDRESS || '';
  if (!isSolanaAddress(mint) || !process.env.TREASURY_SECRET_KEY) return json(res, 503, { error: 'SHOP NOT SET UP YET' });

  try {
    const pay = await import('../lib/payout.js');   // here so a setup error still answers in JSON
    const treasury = pay.loadTreasury();
    if (wallet === treasury.address) return json(res, 400, { error: 'THE TREASURY WALLET CANNOT BUY' });

    if (body.action === 'order') {
      const item = String(body.item || '');
      if (!ITEM_RE.test(item)) return json(res, 400, { error: 'UNKNOWN ITEM' });
      const price = PRICE();
      const { tokenProgram, decimals } = await pay.mintInfo(rpcUrl, mint);
      const rawAmount = BigInt(price) * 10n ** BigInt(decimals);
      const player = decodeBase58(wallet);
      const memo = `solarkart:buy:${item}:${randomBytes(6).toString('hex')}`;
      const bh = await pay.rpc(rpcUrl, 'getLatestBlockhash', [{ commitment: 'confirmed' }]);
      const { message, playerTokenAccount, treasuryTokenAccount } = pay.buildPaymentMessage({
        treasuryPub: treasury.publicKey, player, mint: decodeBase58(mint), tokenProgram: decodeBase58(tokenProgram),
        decimals, rawAmount, memo, blockhash: bh.value.blockhash,
      });
      let have = 0n;
      try {
        const b = await pay.rpc(rpcUrl, 'getTokenAccountBalance', [playerTokenAccount, { commitment: 'confirmed' }]);
        have = BigInt((b && b.value && b.value.amount) || 0);
      } catch (_) { have = 0n; }          // no token account yet = 0
      if (have < rawAmount) return json(res, 402, { error: `NOT ENOUGH SGA (COSTS ${price})` });
      // Fee money: players with (almost) no SOL get a little from the treasury.
      const sol = await pay.rpc(rpcUrl, 'getBalance', [wallet, { commitment: 'confirmed' }]);
      if (((sol && sol.value) || 0) < MIN_FEE_LAMPORTS) {
        const last = toppedUp.get(wallet) || 0;
        if (TOPUP_LAMPORTS() <= 0 || Date.now() - last < 60000) return json(res, 402, { error: 'YOUR WALLET NEEDS A LITTLE SOL FOR THE NETWORK FEE' });
        toppedUp.set(wallet, Date.now());
        await pay.sendSol({ rpcUrl, treasury, to: player, lamports: TOPUP_LAMPORTS() });
      }
      const now = Math.floor(Date.now() / 1000);
      const order = makeToken({ t: 'order', sub: wallet, item, price, raw: rawAmount.toString(), memo, dst: treasuryTokenAccount, exp: now + ORDER_TTL_S });
      return json(res, 200, { tx: pay.unsignedTransaction(message).toString('base64'), order, price });
    }

    if (body.action === 'submit') {
      const o = readToken(String(body.order || ''), 'order');
      if (!o || o.sub !== wallet) return json(res, 400, { error: 'PAYMENT EXPIRED. TRY AGAIN' });
      const raw = String(body.tx || '');
      if (!/^[A-Za-z0-9+/=]{100,2000}$/.test(raw)) return json(res, 400, { error: 'BAD PAYMENT' });
      const signature = await pay.sendSignedPayment({ rpcUrl, txBytes: Buffer.from(raw, 'base64'), wallet });
      await pay.checkPayment({ rpcUrl, signature, wallet, mintAddress: mint, treasuryTokenAccount: o.dst, rawAmount: o.raw, memo: o.memo });
      const saved = await addOwned(wallet, o.item, signature);                       // OWNED (server)
      await addHistory(wallet, 'buy', o.item, -Number(o.price || 0), signature);   // RECENT ACTIVITY (text = item id; also a backup ownership record)
      return json(res, 200, { ok: true, item: o.item, price: o.price, signature, saved });
    }

    if (body.action === 'pay') {
      const o = readToken(String(body.order || ''), 'order');
      if (!o || o.sub !== wallet) return json(res, 400, { error: 'PAYMENT EXPIRED. TRY AGAIN' });
      const signature = String(body.signature || '');
      if (!/^[1-9A-HJ-NP-Za-km-z]{64,90}$/.test(signature)) return json(res, 400, { error: 'BAD PAYMENT' });
      await pay.checkPayment({ rpcUrl, signature, wallet, mintAddress: mint, treasuryTokenAccount: o.dst, rawAmount: o.raw, memo: o.memo });
      const saved = await addOwned(wallet, o.item, signature);                       // OWNED (server)
      await addHistory(wallet, 'buy', o.item, -Number(o.price || 0), signature);   // RECENT ACTIVITY (text = item id; also a backup ownership record)
      return json(res, 200, { ok: true, item: o.item, price: o.price, signature, saved });
    }
    return json(res, 400, { error: 'Bad request' });
  } catch (e) {
    const why = String((e && e.message) || e).slice(0, 160);
    console.error('shop failed', why);
    // Our own messages are already player-friendly; anything else gets a short prefix.
    const friendly = /^[A-Z0-9 .,:'()!-]+$/.test(why) && why.length < 120;
    return json(res, 502, { error: friendly ? why : 'PAYMENT FAILED: ' + why.toUpperCase() });
  }
}
