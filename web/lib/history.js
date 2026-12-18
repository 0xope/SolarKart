// Wallet history (claims + shop purchases) in Supabase: supabase/wallet_history.sql.
// Optional: if Supabase or the table is missing, nothing breaks (the game keeps its own
// record on the device too).
import { supabaseReady, rpc } from './supabase.js';

/** Logs a finished claim (+amount) or purchase (-price). Never throws. */
export async function addHistory(wallet, kind, text, amount, sig) {
  if (!supabaseReady()) return;
  try {
    await rpc('wh_add', { p_wallet: wallet, p_kind: kind, p_text: String(text || ''), p_amount: Math.trunc(amount), p_sig: String(sig || '') });
  } catch (e) {
    console.error('history add failed', e && e.message);
  }
}

/** {claimed, spent, activity} for one wallet, or null when history isn't set up. */
export async function getHistory(wallet, limit = 20) {
  if (!supabaseReady()) return null;
  try {
    return await rpc('wh_get', { p_wallet: wallet, p_limit: limit });
  } catch (e) {
    console.error('history get failed', e && e.message);
    return null;
  }
}
