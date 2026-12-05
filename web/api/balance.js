// GET /api/balance?address=<wallet> -> { sol, sga, network }
// Reads balances from Solana through SOLANA_RPC_URL (kept on the server so an
// RPC key never reaches the browser). Balances are public, so no login needed.
import { json } from '../lib/http.js';
import { isSolanaAddress } from '../lib/base58.js';

const RPC = () => process.env.SOLANA_RPC_URL || 'https://api.devnet.solana.com';

async function rpc(method, params) {
  const r = await fetch(RPC(), {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }),
  });
  if (!r.ok) throw new Error('RPC HTTP ' + r.status);
  const d = await r.json();
  if (d.error) throw new Error(d.error.message || 'RPC error');
  return d.result;
}

export default async function handler(req, res) {
  if (req.method !== 'GET') return json(res, 405, { error: 'GET only' });
  const address = String((req.query && req.query.address) || new URL(req.url, 'http://x').searchParams.get('address') || '');
  if (!isSolanaAddress(address)) return json(res, 400, { error: 'Bad wallet address' });
  try {
    const lamports = await rpc('getBalance', [address, { commitment: 'confirmed' }]);
    let sga = 0;
    const mint = process.env.SGA_MINT_ADDRESS || '';
    if (isSolanaAddress(mint)) {
      // Works for both the classic Token program and Token-2022.
      const accs = await rpc('getTokenAccountsByOwner', [address, { mint }, { encoding: 'jsonParsed', commitment: 'confirmed' }]);
      for (const a of accs.value || []) {
        const amt = a?.account?.data?.parsed?.info?.tokenAmount;
        if (amt) sga += Number(amt.uiAmountString ?? amt.uiAmount ?? 0);
      }
    }
    const network = /devnet/.test(RPC()) ? 'devnet' : /testnet/.test(RPC()) ? 'testnet' : 'mainnet';
    return json(res, 200, { sol: (lamports?.value ?? 0) / 1e9, sga, network }, 10);
  } catch (e) {
    return json(res, 502, { error: 'Could not read balances right now' });
  }
}
