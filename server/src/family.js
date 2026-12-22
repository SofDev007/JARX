// Family link (approved 29 Nov 2026): the owner links another JARX user
// (e.g. Mummy) from /admin. The person must tap Allow in their JARX first;
// then their phones join the owner's remote room (remote.js), where the
// owner can play songs on them. One way only: they see and control only
// their own phones, never the owner's. They can Unlink in Settings ›
// Account at any time. Their library, history and taste stay their own.

const json = (body, status = 200) => Response.json(body, { status });

const now = () => Date.now();

/** Whether [memberId] is linked to [guardianId] and allowed it. remote.js
 *  asks this before delivering every command across accounts, so an ended
 *  link stops working even if [kick] never arrived. */
export async function linked(env, memberId, guardianId) {
  if (!env || !env.DB) return false;
  return !!(await env.DB.prepare(
    "SELECT 1 FROM family_links WHERE member_id = ? AND guardian_id = ? AND status = 'active'")
    .bind(memberId, guardianId).first());
}

/** Ends [memberId]'s link (delete first), then closes their phones in the
 *  owner's room at once (they reconnect into their own). Only reachable from
 *  here: GET /remote always hands the object a /remote URL. */
export async function endLink(env, memberId, guardianId = null) {
  const row = await env.DB.prepare('SELECT guardian_id FROM family_links WHERE member_id = ?')
    .bind(memberId).first();
  if (!row || (guardianId && row.guardian_id !== guardianId)) return;
  await env.DB.prepare('DELETE FROM family_links WHERE member_id = ?').bind(memberId).run();
  if (!env.REMOTE) return;
  await env.REMOTE.get(env.REMOTE.idFromName(row.guardian_id))
    .fetch('https://remote/kick?owner=' + encodeURIComponent(memberId), { method: 'POST' })
    .catch(() => {});
}

/** The owner's room id for [user] when they have an allowed link, else null. */
export async function guardianOf(env, user) {
  const row = await env.DB.prepare(
    "SELECT guardian_id FROM family_links WHERE member_id = ? AND status = 'active'")
    .bind(user.id).first();
  return row ? row.guardian_id : null;
}

/** GET /family: the link this person has (pending = waiting for Allow). */
export async function mine(env, user) {
  const row = await env.DB.prepare(
    `SELECT f.status, u.name FROM family_links f JOIN users u ON u.id = f.guardian_id
     WHERE f.member_id = ?`).bind(user.id).first();
  return json(row ? { status: row.status, from: row.name || 'The owner' } : {});
}

/** POST /family/allow: the person agrees to the link the owner made. */
export async function allow(env, user) {
  const r = await env.DB.prepare(
    "UPDATE family_links SET status = 'active' WHERE member_id = ? AND status = 'pending'")
    .bind(user.id).run();
  return json({ ok: r.meta.changes > 0 });
}

/** POST /family/unlink: the person ends (or refuses) the link. */
export async function unlink(env, user) {
  await endLink(env, user.id);
  return json({ ok: true });
}

// ---- The owner's side (/admin) ----

/** GET /admin/family: everyone the owner has linked, with their state. */
export async function list(env, admin) {
  const { results } = await env.DB.prepare(
    `SELECT u.id, u.email, u.name, f.status, f.created_at FROM family_links f
     JOIN users u ON u.id = f.member_id WHERE f.guardian_id = ? ORDER BY f.created_at`)
    .bind(admin.id).all();
  return json({ links: results });
}

/** POST /admin/family {email}: link a JARX user; it waits for their Allow. */
export async function add(req, env, admin) {
  const b = await req.json().catch(() => ({}));
  const email = typeof b.email === 'string' ? b.email.trim().toLowerCase() : '';
  if (!email) return json({ error: 'bad_body' }, 400);
  const u = await env.DB.prepare('SELECT id FROM users WHERE lower(email) = ?').bind(email).first();
  if (!u) return json({ error: 'no_such_user' }, 404);
  if (u.id === admin.id) return json({ error: 'bad_user' }, 400);
  await endLink(env, u.id); // a new link starts pending: nothing live until Allow
  await env.DB.prepare(
    `INSERT INTO family_links (member_id, guardian_id, status, created_at) VALUES (?, ?, 'pending', ?)
     ON CONFLICT(member_id) DO UPDATE SET guardian_id = excluded.guardian_id, status = 'pending',
       created_at = excluded.created_at`)
    .bind(u.id, admin.id, now()).run();
  return json({ ok: true });
}

/** POST /admin/family/remove {id}: the owner ends a link. */
export async function remove(req, env, admin) {
  const b = await req.json().catch(() => ({}));
  if (typeof b.id !== 'string') return json({ error: 'bad_body' }, 400);
  await endLink(env, b.id, admin.id);
  return json({ ok: true });
}
