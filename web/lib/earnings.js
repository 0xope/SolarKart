// SGA winnings kept on the SERVER (supabase/sga_earnings.sql).
// The race server reports results (api/results.js) -> winnings are credited here.
// api/claim.js pays only what is pending here; the game's own number is never trusted.
import { supabaseReady, rpc } from './supabase.js';

/** Winnings for a place: 1st / 2nd / 3rd, then everyone else who finished. */
export const PLACE_SGA = [50, 30, 20];
export const OTHER_SGA = 10;
/** Pickups count too (the race server passes on what the game reported), capped at what
 *  a lap can physically hold (the busiest track has 65 pickups). */
export const PICKUPS_PER_LAP = 65;
/** Most one match can ever pay a player (bonus + pickups), whatever the input says. */
export const MATCH_MAX = 700;

/** SGA a wallet earned in one match. Nothing for players who didn't finish, left, or
 *  were flagged for review by the race server's anti-cheat. */
export function matchSga(row, laps) {
  if (!row || !row.fin || row.left || row.review) return 0;
  const place = Math.floor(Number(row.place) || 0);
  const bonus = place >= 1 && place <= PLACE_SGA.length ? PLACE_SGA[place - 1] : OTHER_SGA;
  const lapCount = Math.min(Math.max(Math.floor(Number(laps) || 3), 1), 10);
  const grab = Math.min(Math.max(Math.floor(Number(row.grab) || 0), 0), PICKUPS_PER_LAP * lapCount);
  return Math.min(bonus + grab, MATCH_MAX);
}

export const earningsReady = supabaseReady;

/** Credits a whole match (safe to repeat: a match id is only paid once per wallet). */
export async function creditMatch(match, rows, laps, dailyCap) {
  const list = rows.map((r) => ({ wallet: r.wallet, amount: matchSga(r, laps) })).filter((r) => r.amount > 0);
  if (!list.length) return { credited: 0, skipped: rows.length, duplicate: 0 };
  return rpc('sga_credit_match', { p_match: match, p_rows: list, p_daily_cap: dailyCap, p_max: MATCH_MAX });
}

/** {pending, earned, claimed} or null when storage isn't set up / unreachable. */
export async function getEarnings(wallet) {
  if (!supabaseReady()) return null;
  try {
    return await rpc('sga_get', { p_wallet: wallet });
  } catch (e) {
    console.error('earnings get failed', e && e.message);
    return null;
  }
}

/** Reserves up to max pending SGA for a claim. Returns the amount reserved. */
export async function takePending(wallet, max) {
  return Number(await rpc('sga_take', { p_wallet: wallet, p_max: max })) || 0;
}

/** ok = sent on-chain (count as claimed), else put the SGA back to pending. */
export async function settleClaim(wallet, amount, ok) {
  await rpc('sga_settle', { p_wallet: wallet, p_amount: amount, p_ok: !!ok });
}
