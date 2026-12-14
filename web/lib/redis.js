// Upstash Redis over its REST API (no npm packages). Works with the Vercel Marketplace
// "Upstash for Redis" integration (KV_REST_API_URL / KV_REST_API_TOKEN) or plain
// UPSTASH_REDIS_REST_URL / UPSTASH_REDIS_REST_TOKEN.
const url = () => (process.env.KV_REST_API_URL || process.env.UPSTASH_REDIS_REST_URL || '').replace(/\/+$/, '');
const token = () => process.env.KV_REST_API_TOKEN || process.env.UPSTASH_REDIS_REST_TOKEN || '';

export const redisReady = () => !!(url() && token());

/** Runs several commands in one request. Returns their results in order (throws on any error). */
export async function pipeline(cmds) {
  if (!cmds.length) return [];
  const r = await fetch(url() + '/pipeline', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
    body: JSON.stringify(cmds.map((c) => c.map(String))),
  });
  if (!r.ok) throw new Error('Redis HTTP ' + r.status);
  const out = await r.json();
  return out.map((x) => {
    if (x && x.error) throw new Error('Redis: ' + x.error);
    return x ? x.result : null;
  });
}
