// Week maths shared by api/results.js and api/leaderboard.js.

/** Monday 00:00 UTC of the week `ms` is in, as YYYY-MM-DD. The weekly board resets then. */
export function weekStart(ms = Date.now()) {
  const d = new Date(ms);
  const day = (d.getUTCDay() + 6) % 7;            // Monday = 0
  const m = Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()) - day * 86400000;
  return new Date(m).toISOString().slice(0, 10);
}
export const lastWeekStart = (ms = Date.now()) => weekStart(ms - 7 * 86400000);
export const today = (ms = Date.now()) => new Date(ms).toISOString().slice(0, 10);
export function secondsToReset(ms = Date.now()) {
  const next = Date.parse(weekStart(ms) + 'T00:00:00Z') + 7 * 86400000;
  return Math.max(0, Math.round((next - ms) / 1000));
}
export const short = (w) => (w.length > 10 ? `${w.slice(0, 4)}...${w.slice(-4)}` : w);
