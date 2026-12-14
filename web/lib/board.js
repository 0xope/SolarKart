// Leaderboard keys + week maths, shared by api/results.js and api/leaderboard.js.
export const GLOBAL = 'lb:global';
export const NAMES = 'lb:name';
export const stats = (w) => `lb:stats:${w}`;

/** Monday 00:00 UTC of the week `ms` is in, as YYYY-MM-DD. The weekly board resets then. */
export function weekStart(ms = Date.now()) {
  const d = new Date(ms);
  const day = (d.getUTCDay() + 6) % 7;            // Monday = 0
  const m = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()) - day * 86400000;
  return new Date(m).toISOString().slice(0, 10);
}
export const weekKey = (ms = Date.now()) => `lb:week:${weekStart(ms)}`;
export const lastWeekKey = (ms = Date.now()) => weekKey(ms - 7 * 86400000);
export function secondsToReset(ms = Date.now()) {
  const next = Date.parse(weekStart(ms) + 'T00:00:00Z') + 7 * 86400000;
  return Math.max(0, Math.round((next - ms) / 1000));
}
export const dayKey = (w, ms = Date.now()) => `lb:day:${w}:${new Date(ms).toISOString().slice(0, 10)}`;
export const short = (w) => (w.length > 10 ? `${w.slice(0, 4)}...${w.slice(-4)}` : w);
