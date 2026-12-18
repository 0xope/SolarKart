// GET /api/nonce -> { nonce, issuedAt, network }. A one-off value for the sign-in message (valid 5 min).
import { json } from '../lib/http.js';
import { makeNonce } from '../lib/tokens.js';

export default function handler(req, res) {
  if (req.method !== 'GET') return json(res, 405, { error: 'GET only' });
  try {
    const rpc = process.env.SOLANA_RPC_URL || 'https://api.devnet.solana.com';
    const network = /devnet/.test(rpc) ? 'devnet' : /testnet/.test(rpc) ? 'testnet' : 'mainnet';
    return json(res, 200, { nonce: makeNonce(), issuedAt: new Date().toISOString(), network });
  } catch (e) {
    return json(res, 500, { error: 'Server not set up (SESSION_SECRET)' });
  }
}
