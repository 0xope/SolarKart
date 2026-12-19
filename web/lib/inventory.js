// What each wallet OWNS, kept on the server (supabase/inventory.sql).
// Written after every checked payment (api/shop.js); read by the game (api/inventory.js)
// and by the race server to check upgrade levels.
import { supabaseReady, rpc } from './supabase.js';

const ITEM_RE = /^[a-z0-9_]{1,48}$/;

/** Records a paid item. Tries 3 times: the player has paid, so this must not be lost.
 *  Returns true when saved. (The wallet history row written next to it is a second record.) */
export async function addOwned(wallet, item, sig) {
  if (!supabaseReady() || !ITEM_RE.test(item)) return false;
  for (let i = 0; i < 3; i++) {
    try {
      await rpc('inv_add', { p_wallet: wallet, p_item: item, p_sig: String(sig || '') });
      return true;
    } catch (e) {
      console.error(`inventory add failed (try ${i + 1})`, e && e.message);
      await new Promise((r) => setTimeout(r, 400 * (i + 1)));
    }
  }
  return false;
}

/** Item ids the wallet owns, or null when storage isn't set up / unreachable. */
export async function getOwned(wallet) {
  if (!supabaseReady()) return null;
  try {
    const list = await rpc('inv_get', { p_wallet: wallet });
    return Array.isArray(list) ? list.filter((x) => typeof x === 'string' && ITEM_RE.test(x)) : [];
  } catch (e) {
    console.error('inventory get failed', e && e.message);
    return null;
  }
}
