// POST /api/shop  (Authorization: Bearer <session token>)
//   { action: "order", item }        -> { tx (base64, unsigned), order, price }
//   { action: "pay", order, tx }     -> { ok, item, price, signature }
// Pays for a shop item / garage upgrade in SGA (the test coin on devnet). The treasury pays
// the network fee, so players need no SOL. The server only co-signs the exact payment it built.
// Test version: every paid item costs SHOP_PRICE (default 1). Ownership is kept by the game.
import { json, readJson } from '../lib/http.js';
import { readToken, makeToken } from '../lib/tokens.js';
import { isSolanaAddress, decodeBase58 } from '../lib/base58.js';

const ITEM_RE = /^[a-z0-9_]{1,48}$/;
const ORDER_TTL_S = 90;             // a Solana blockhash lives ~60-90 s
const PRICE = () => Math.max(1, Math.floor(Number(process.env.SHOP_PRICE || 1)));
const busy = new Set();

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
      const { message, playerTokenAccount } = pay.buildPaymentMessage({
        treasuryPub: treasury.publicKey, player, mint: decodeBase58(mint), tokenProgram: decodeBase58(tokenProgram),
        decimals, rawAmount, memo: `solarkart:buy:${item}:${Date.now().toString(36)}`,
        blockhash: (await pay.rpc(rpcUrl, 'getLatestBlockhash', [{ commitment: 'confirmed' }])).value.blockhash,
      });
      // Enough coins? (cheap check so the wallet doesn't ask to sign a payment that would fail)
      let have = 0n;
      try {
        const b = await pay.rpc(rpcUrl, 'getTokenAccountBalance', [playerTokenAccount, { commitment: 'confirmed' }]);
        have = BigInt((b && b.value && b.value.amount) || 0);
      } catch (_) { have = 0n; }          // no token account yet = 0
      if (have < rawAmount) return json(res, 402, { error: `NOT ENOUGH SGA (COSTS ${price})` });
      const now = Math.floor(Date.now() / 1000);
      const order = makeToken({ t: 'order', sub: wallet, item, price, h: pay.sha256hex(message), exp: now + ORDER_TTL_S });
      return json(res, 200, { tx: pay.unsignedTransaction(message).toString('base64'), order, price });
    }

    if (body.action === 'pay') {
      const o = readToken(String(body.order || ''), 'order');
      if (!o || o.sub !== wallet) return json(res, 400, { error: 'PAYMENT EXPIRED. TRY AGAIN' });
      const tx = pay.parseTwoSignerTx(Buffer.from(String(body.tx || ''), 'base64'));
      if (!tx) return json(res, 400, { error: 'BAD PAYMENT' });
      // The wallet must have signed exactly the payment we built: nothing added, nothing changed.
      if (pay.sha256hex(tx.message) !== o.h) return json(res, 400, { error: 'YOUR WALLET CHANGED THE PAYMENT. TRY ANOTHER WALLET' });
      if (!pay.verifySignature(tx.message, tx.sigs[1], decodeBase58(wallet))) return json(res, 400, { error: 'PAYMENT NOT SIGNED' });
      const lock = wallet + o.h;
      if (busy.has(lock)) return json(res, 429, { error: 'PAYMENT ALREADY RUNNING' });
      busy.add(lock);
      try {
        const { signature } = await pay.cosignAndSend({ rpcUrl, message: tx.message, playerSig: tx.sigs[1], treasury });
        return json(res, 200, { ok: true, item: o.item, price: o.price, signature });
      } finally { busy.delete(lock); }
    }
    return json(res, 400, { error: 'Bad request' });
  } catch (e) {
    const why = String((e && e.message) || e).slice(0, 160);
    console.error('shop failed', why);
    return json(res, 502, { error: 'PAYMENT FAILED: ' + why.toUpperCase() });
  }
}
