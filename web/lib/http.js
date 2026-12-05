// Helpers shared by the API routes.
export function json(res, status, data, cacheSeconds = 0) {
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', cacheSeconds > 0 ? `public, s-maxage=${cacheSeconds}` : 'no-store');
  res.end(JSON.stringify(data));
}

/** Origins allowed to log in: ALLOWED_ORIGINS, or this site's own address. */
export function allowedOrigins(req) {
  const list = (process.env.ALLOWED_ORIGINS || '').split(',').map((s) => s.trim().replace(/\/+$/, '').toLowerCase()).filter(Boolean);
  if (list.length) return list;
  const host = req.headers['x-forwarded-host'] || req.headers.host || '';
  const proto = req.headers['x-forwarded-proto'] || (host.startsWith('localhost') ? 'http' : 'https');
  return host ? [`${proto}://${host}`] : [];
}

export async function readJson(req) {
  if (req.body && typeof req.body === 'object') return req.body;
  if (typeof req.body === 'string') { try { return JSON.parse(req.body); } catch { return null; } }
  let raw = '';
  for await (const chunk of req) { raw += chunk; if (raw.length > 8192) return null; }
  try { return JSON.parse(raw); } catch { return null; }
}
