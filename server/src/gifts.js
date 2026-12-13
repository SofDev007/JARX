// Gift a song (Christmas, 2.3.4+62): a signed-in user wraps a song with a
// short note; the server keeps it and returns a link (<server>/g/<id>).
// Whoever opens the link in JARX (signed in) sees the gift and can play it.
// Gifts are deleted after 60 days, or with the sender's account.

const json = (body, status = 200) => Response.json(body, { status });
const DAY = 24 * 3600 * 1000;
export const GIFTS_PER_DAY = 20;
export const KEEP_DAYS = 60;
const firstName = (user) => (user.name || '').trim().split(/\s+/)[0] || 'Someone';
const idOk = (id) => /^[A-Za-z0-9]{10}$/.test(id);

function newId() {
  const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  const b = crypto.getRandomValues(new Uint8Array(10));
  return [...b].map((x) => abc[x % abc.length]).join('');
}

/** POST /gift {track, note}: wraps the song, returns {id, link}. */
export async function create(req, env, user) {
  const b = await req.json().catch(() => null);
  const track = b && b.track;
  if (!track || typeof track !== 'object' || typeof track.id !== 'string' || typeof track.title !== 'string') {
    return json({ error: 'bad_body' }, 400);
  }
  const trackJson = JSON.stringify(track);
  if (trackJson.length > 6000) return json({ error: 'too_big' }, 400);
  const note = String(b.note ?? '').trim().slice(0, 140);
  const since = Date.now() - DAY;
  const sent = await env.DB.prepare('SELECT count(*) AS n FROM gifts WHERE from_user = ? AND created > ?')
    .bind(user.id, since).first();
  if ((sent?.n ?? 0) >= GIFTS_PER_DAY) return json({ error: 'limit' }, 429);
  const id = newId();
  await env.DB.prepare('INSERT INTO gifts (id, from_user, from_name, track, note, created) VALUES (?, ?, ?, ?, ?, ?)')
    .bind(id, user.id, firstName(user), trackJson, note, Date.now()).run();
  return json({ id, link: `${new URL(req.url).origin}/g/${id}` });
}

/** GET /gift/<id>: {from, note, track, at}. */
export async function open(env, id) {
  if (!idOk(id)) return json({ error: 'no_gift' }, 404);
  const g = await env.DB.prepare('SELECT from_name, track, note, created FROM gifts WHERE id = ?').bind(id).first();
  if (!g) return json({ error: 'no_gift' }, 404);
  let track;
  try { track = JSON.parse(g.track); } catch { return json({ error: 'no_gift' }, 404); }
  return json({ from: g.from_name, note: g.note || '', track, at: g.created });
}

/** Hourly: gifts older than [KEEP_DAYS] go. */
export async function cleanup(env) {
  await env.DB.prepare('DELETE FROM gifts WHERE created < ?').bind(Date.now() - KEEP_DAYS * DAY).run();
}

/** GET /g/<id>: what a gift link opens when JARX doesn't (no app). */
export function linkPage(id) {
  const ok = idOk(id);
  const intent = `intent://gift/${id}#Intent;scheme=jarx;package=com.jaiswal.jarx;end`;
  return new Response(`<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>A song for you · JARX</title>
<link rel="icon" type="image/png" href="/favicon.png">
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0a040c;color:#daeaf7;font:16px/1.5 system-ui,sans-serif;text-align:center}
.c{max-width:340px;padding:28px}.g{font-size:64px}h1{font-size:24px;margin:10px 0 6px}
p{color:#9a8fa3;margin:0 0 22px}a.b{display:block;background:#d62839;color:#fff;text-decoration:none;font-weight:700;padding:14px;border-radius:14px}
a.s{display:block;color:#18c9ed;margin-top:16px}</style></head><body><div class="c">
<div class="g">🎁</div><h1>${ok ? 'Someone sent you a song' : 'This gift link looks wrong'}</h1>
<p>${ok ? 'Open it in JARX to unwrap it.' : 'Ask for the link again.'}</p>
${ok ? `<a class="b" href="${intent}">Unwrap in JARX</a>` : ''}
<a class="s" href="https://github.com/SofDev007/Jaiswal-audio/releases/latest">Get JARX</a>
</div></body></html>`, { headers: { 'content-type': 'text/html; charset=utf-8', 'x-frame-options': 'DENY', 'referrer-policy': 'no-referrer' } });
}
