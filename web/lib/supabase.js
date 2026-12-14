// Supabase over its REST API (no npm packages). Server only: uses the SERVICE ROLE key,
// which must never reach the browser or the game.
//   SUPABASE_URL                 https://<project>.supabase.co
//   SUPABASE_SERVICE_ROLE_KEY    Project Settings > API keys (service_role / secret key)
const url = () => (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
const key = () => process.env.SUPABASE_SERVICE_ROLE_KEY || process.env.SUPABASE_SECRET_KEY || '';

export const supabaseReady = () => !!(url() && key());

/** Calls a Postgres function (supabase/leaderboard.sql). Returns its JSON result. */
export async function rpc(fn, args) {
  const k = key();
  const headers = { apikey: k, 'Content-Type': 'application/json' };
  if (k.startsWith('eyJ')) headers.Authorization = 'Bearer ' + k;   // legacy JWT keys also need this
  const r = await fetch(`${url()}/rest/v1/rpc/${fn}`, { method: 'POST', headers, body: JSON.stringify(args) });
  const text = await r.text();
  if (!r.ok) throw new Error(`Supabase ${fn}: HTTP ${r.status} ${text.slice(0, 200)}`);
  return text ? JSON.parse(text) : null;
}
