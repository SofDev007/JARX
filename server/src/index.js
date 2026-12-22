// JARX server: Google sign-in, ban check, sync, and the owner's admin page.
// One Cloudflare Worker + one D1 database (../schema.sql). No dependencies.
//
// ponytail: no rate limiting; fine for ~60 users on the free plan. Add a
// per-IP limit (Cloudflare rate-limiting binding) if the Worker gets abused.

import { adminPage } from './admin_page.js';
import { FAVICON_PNG_B64 } from './favicon.js';
import * as ai from './ai.js';
import * as remote from './remote.js';
import * as jam from './jam.js';
import * as health from './health.js';
import * as gifts from './gifts.js';
import * as family from './family.js';

// The account's Durable Object (remote control between its phones), and one
// per Jam (listen together).
export { Remote } from './remote.js';
export { JamRoom } from './jam.js';

const GOOGLE_CERTS = 'https://www.googleapis.com/oauth2/v3/certs';
const SESSION_DAYS = 180;
// library, history, taste and arcade are one row per user; listening is one row per
// phone (listening:<device id>) so the phones' counts can be added up.
const KIND = /^(library|history|taste|arcade|listening:[0-9a-f]{8,32})$/;
const MAX_SNAPSHOT = 1_900_000; // D1 keeps at most 2 MB in one value
// Listening rows are small; a cap on their size and number per account stops
// one account from filling the database with made-up phone ids.
const MAX_LISTENING = 256_000;
const MAX_PHONES = 10;
const ADMIN_DEVICE = 'admin page';

const json = (body, status = 200) => Response.json(body, { status });
const now = () => Date.now();
const hex = (bytes) =>
  [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
const sha256Hex = async (text) =>
  hex(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));
const b64url = (s) =>
  Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), (c) => c.charCodeAt(0));
const clip = (v, n) => (v == null ? null : String(v).slice(0, n));

// ---- Google sign-in tokens ----

let certs = { keys: [], until: 0 };
async function googleKey(kid, retry = true) {
  if (certs.until < now()) {
    const res = await fetch(GOOGLE_CERTS);
    if (!res.ok) throw new Error('google certs ' + res.status);
    const age = /max-age=(\d+)/.exec(res.headers.get('cache-control') || '');
    certs = { keys: (await res.json()).keys, until: now() + (age ? +age[1] * 1000 : 3600_000) };
  }
  const key = certs.keys.find((k) => k.kid === kid);
  if (key || !retry) return key;
  certs.until = 0; // Google rotated its keys since we cached them
  return googleKey(kid, false);
}

/** The token's claims when it is a real, current Google sign-in for this app; else null. */
export async function verifyGoogleToken(token, clientId) {
  const parts = String(token || '').split('.');
  if (parts.length !== 3) return null;
  let header, claims;
  try {
    header = JSON.parse(new TextDecoder().decode(b64url(parts[0])));
    claims = JSON.parse(new TextDecoder().decode(b64url(parts[1])));
  } catch {
    return null;
  }
  if (header.alg !== 'RS256') return null;
  const jwk = await googleKey(header.kid);
  if (!jwk) return null;
  const key = await crypto.subtle.importKey(
    'jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  const signed = new TextEncoder().encode(parts[0] + '.' + parts[1]);
  if (!(await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, b64url(parts[2]), signed))) return null;
  if (!['accounts.google.com', 'https://accounts.google.com'].includes(claims.iss)) return null;
  if (claims.aud !== clientId) return null;
  if (!(claims.exp > now() / 1000)) return null;
  if (claims.email_verified !== true && claims.email_verified !== 'true') return null;
  if (!claims.sub || !claims.email) return null;
  return claims;
}

// ---- Sessions ----

async function sessionUser(req, env) {
  const m = /^Bearer ([0-9a-f]{64})$/.exec(req.headers.get('authorization') || '');
  if (!m) return null;
  return env.DB.prepare(
    `SELECT u.*, s.token_hash, s.device AS session_device FROM sessions s JOIN users u ON u.id = s.user_id
     WHERE s.token_hash = ? AND s.expires_at > ?`)
    .bind(await sha256Hex(m[1]), now()).first();
}

async function signIn(req, env) {
  const body = await req.json().catch(() => ({}));
  const g = await verifyGoogleToken(body.idToken, env.GOOGLE_CLIENT_ID);
  if (!g) return json({ error: 'bad_token' }, 401);
  const t = now();
  await env.DB.prepare(
    `INSERT INTO users (id, email, name, photo, first_seen, last_seen, app_version, status, status_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(id) DO UPDATE SET email = excluded.email, name = excluded.name,
       photo = excluded.photo, last_seen = excluded.last_seen,
       app_version = coalesce(excluded.app_version, users.app_version)`)
    .bind(g.sub, g.email, clip(g.name, 200), clip(g.picture, 500), t, t, clip(body.appVersion, 40),
      // New people wait for the owner's OK while approval is on.
      env.APPROVAL === 'on' && g.email !== env.ADMIN_EMAIL ? 'pending' : 'active', t)
    .run();
  const user = await env.DB.prepare('SELECT * FROM users WHERE id = ?').bind(g.sub).first();
  if (user.status === 'banned') return json({ error: 'banned', reason: user.ban_reason || '' }, 403);

  const token = hex(crypto.getRandomValues(new Uint8Array(32)));
  let device = clip(body.device, 100);
  if (device === ADMIN_DEVICE && g.email !== env.ADMIN_EMAIL) device = 'Unknown phone';
  await env.DB.batch([
    env.DB.prepare('DELETE FROM sessions WHERE expires_at < ?').bind(t),
    // The same phone signing in again replaces its old sign-ins (one whose
    // sign-out never reached us would otherwise count as a phone for months).
    env.DB.prepare('DELETE FROM sessions WHERE user_id = ? AND device IS ?').bind(g.sub, device),
    env.DB.prepare(
      `INSERT INTO sessions (token_hash, user_id, device, created_at, expires_at, last_used)
       VALUES (?, ?, ?, ?, ?, ?)`)
      .bind(await sha256Hex(token), g.sub, device, t, t + SESSION_DAYS * 86400_000, t),
  ]);
  return json({ token, user: publicUser(user, env) });
}

const publicUser = (u, env) => ({
  id: u.id, email: u.email, name: u.name, photo: u.photo, status: u.status,
  admin: u.email === env.ADMIN_EMAIL, birthday: u.birthday || '',
});

/** 'YYYY-MM-DD' that is a real day from 1900 to today (a day of slack for
 *  time zones), else null. */
export function validBirthday(s) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(typeof s === 'string' ? s : '');
  if (!m) return null;
  const [y, mo, d] = [+m[1], +m[2], +m[3]];
  const t = Date.UTC(y, mo - 1, d), date = new Date(t);
  if (date.getUTCFullYear() !== y || date.getUTCMonth() !== mo - 1 || date.getUTCDate() !== d) return null;
  if (y < 1900 || t > Date.now() + 86400_000) return null;
  return s;
}

/** PUT /me/birthday {birthday: 'YYYY-MM-DD' | null}: null removes it. */
async function setBirthday(req, env, user) {
  const b = await req.json().catch(() => null);
  if (!b || !('birthday' in b)) return json({ error: 'bad_body' }, 400);
  const day = b.birthday === null ? null : validBirthday(b.birthday);
  if (b.birthday !== null && !day) return json({ error: 'bad_birthday' }, 400);
  await env.DB.prepare('UPDATE users SET birthday = ? WHERE id = ?').bind(day, user.id).run();
  return json({ user: publicUser({ ...user, birthday: day }, env) });
}

// ---- Sync: newest snapshot wins, per kind (the app merges before it uploads) ----

// ?library=<ms>&history=<ms>...: a kind not newer than the time the phone
// already has comes back without its data, so syncs stay small.
async function getSync(req, env, user) {
  const have = Object.fromEntries(new URL(req.url).searchParams);
  const { results } = await env.DB.prepare(
    'SELECT kind, json, updated_at FROM user_data WHERE user_id = ?').bind(user.id).all();
  const out = {};
  for (const r of results) {
    out[r.kind] = Number(have[r.kind]) >= r.updated_at
      ? { updatedAt: r.updated_at }
      : { data: JSON.parse(r.json), updatedAt: r.updated_at };
  }
  return json(out);
}

async function putSync(req, env, user) {
  const body = await req.json().catch(() => null);
  if (!body || typeof body !== 'object') return json({ error: 'bad_body' }, 400);
  const writes = [];
  const { results: rows } = await env.DB.prepare(
    "SELECT kind FROM user_data WHERE user_id = ? AND kind LIKE 'listening:%'").bind(user.id).all();
  const phones = new Set(rows.map((r) => r.kind));
  for (const [kind, snap] of Object.entries(body)) {
    if (!KIND.test(kind) || !snap) continue;
    const listening = kind.startsWith('listening:');
    if (listening && !phones.has(kind)) {
      phones.add(kind);
      if (phones.size > MAX_PHONES) return json({ error: 'too_many_phones' }, 413);
    }
    const text = JSON.stringify(snap.data ?? null);
    const size = new TextEncoder().encode(text).length;
    if (size > (listening ? MAX_LISTENING : MAX_SNAPSHOT)) return json({ error: 'too_big', kind }, 413);
    const at = Number(snap.updatedAt);
    if (!Number.isFinite(at) || at <= 0) return json({ error: 'bad_time', kind }, 400);
    // A phone whose clock runs ahead must not win every future sync.
    // The phone cap is checked again inside the write itself, so parallel
    // requests can't each squeeze in a new phone.
    writes.push(env.DB.prepare(
      `INSERT INTO user_data (user_id, kind, json, updated_at)
       SELECT ?1, ?2, ?3, ?4
       WHERE ?2 NOT LIKE 'listening:%'
          OR EXISTS (SELECT 1 FROM user_data WHERE user_id = ?1 AND kind = ?2)
          OR (SELECT count(*) FROM user_data WHERE user_id = ?1 AND kind LIKE 'listening:%') < ?5
       ON CONFLICT(user_id, kind) DO UPDATE SET json = excluded.json, updated_at = excluded.updated_at
       WHERE excluded.updated_at > user_data.updated_at`)
      .bind(user.id, kind, text, Math.min(at, now()), MAX_PHONES));
  }
  if (writes.length) await env.DB.batch(writes);
  const { results } = await env.DB.prepare(
    'SELECT kind, updated_at FROM user_data WHERE user_id = ?').bind(user.id).all();
  return json({ updatedAt: Object.fromEntries(results.map((r) => [r.kind, r.updated_at])) });
}

// ---- Settings › Report a problem ----

/** Problem reports one person can send in 24 h. */
export const PROBLEMS_PER_DAY = 5;

async function reportProblem(req, env, user) {
  const body = await req.json().catch(() => null);
  const text = clip(String(body?.text ?? '').trim(), 2000);
  if (!text) return json({ error: 'bad_body' }, 400);
  const at = now();
  // The cap is checked inside the insert, like Jarvix reports.
  const put = await env.DB.prepare(
    `INSERT INTO problem_reports (user_id, at, text, app, device)
     SELECT ?, ?, ?, ?, ?
     WHERE (SELECT count(*) FROM problem_reports WHERE user_id = ? AND at > ?) < ?`)
    .bind(user.id, at, text, clip(req.headers.get('x-jarx-version'), 40), clip(body.device, 120),
      user.id, at - 86400_000, PROBLEMS_PER_DAY)
    .run();
  if (!put?.meta?.changes) return json({ error: 'too_many_reports' }, 429);
  await env.DB.prepare(
    'DELETE FROM problem_reports WHERE id NOT IN (SELECT id FROM problem_reports ORDER BY id DESC LIMIT 500)').run();
  return json({ ok: true });
}

async function listProblems(env) {
  const { results } = await env.DB.prepare(
    `SELECT p.at, p.text, p.app, p.device, p.user_id AS user, u.email, u.name, u.photo
     FROM problem_reports p LEFT JOIN users u ON u.id = p.user_id
     ORDER BY p.id DESC LIMIT 50`).all();
  return json({ problems: results });
}

// ---- Admin ----

async function listUsers(env, admin) {
  const { results } = await env.DB.prepare(
    `SELECT u.id, u.email, u.name, u.photo, u.first_seen, u.last_seen, u.app_version,
            u.status, u.ban_reason, u.status_at, u.id = ? AS self,
            (SELECT count(DISTINCT s.device) FROM sessions s
              WHERE s.user_id = u.id AND s.expires_at > ? AND s.device IS NOT ?) AS phones
     FROM users u ORDER BY u.last_seen DESC`)
    .bind(admin.id, now(), ADMIN_DEVICE).all();
  // Every phone that is signed in (rowid = its id for "Sign out this phone").
  const sessions = (await env.DB.prepare(
    `SELECT rowid AS sid, user_id, device, created_at, expires_at, last_used,
            token_hash = ? AS current
     FROM sessions WHERE expires_at > ? ORDER BY coalesce(last_used, created_at) DESC`)
    .bind(admin.token_hash, now()).all()).results;
  for (const u of results) {
    u.sessions = sessions.filter((s) => s.user_id === u.id)
      .map(({ user_id, ...s }) => ({ ...s, admin: s.device === ADMIN_DEVICE }));
  }
  const chats = await env.DB.prepare('SELECT coalesce(sum(chats), 0) AS n FROM ai_usage WHERE day = ?')
    .bind(ai.today()).first();
  const day = now() - 86400_000;
  return json({
    users: results,
    stats: {
      users: results.length,
      activeToday: results.filter((u) => u.last_seen > day).length,
      phones: results.reduce((n, u) => n + u.phones, 0),
      pending: results.filter((u) => u.status === 'pending').length,
      banned: results.filter((u) => u.status === 'banned').length,
      aiChatsToday: chats?.n ?? 0,
    },
  });
}

/** Signs out one phone (sid) or all of a user's phones (id), never the
 *  admin page's own sign-in. */
async function signOutPhones(req, env, admin) {
  const body = await req.json().catch(() => ({}));
  if (Number.isInteger(body.sid)) {
    await env.DB.prepare('DELETE FROM sessions WHERE rowid = ? AND token_hash IS NOT ?')
      .bind(body.sid, admin.token_hash).run();
  } else if (typeof body.id === 'string' && body.id) {
    await env.DB.prepare('DELETE FROM sessions WHERE user_id = ? AND token_hash IS NOT ?')
      .bind(body.id, admin.token_hash).run();
  } else {
    return json({ error: 'bad_request' }, 400);
  }
  return json({ ok: true });
}

async function setStatus(req, env, admin, status) {
  const body = await req.json().catch(() => ({}));
  if (!body.id || body.id === admin.id) return json({ error: 'bad_user' }, 400);
  const banned = status === 'banned';
  await env.DB.prepare('UPDATE users SET status = ?, ban_reason = ?, status_at = ? WHERE id = ?')
    .bind(status, banned ? clip(body.reason, 300) || '' : null, now(), body.id).run();
  return json({ ok: true });
}

// ---- The owner's messages ("Message from Boss" in the app's bell) ----

export const MESSAGE_MAX = 500;

/** POST /admin/message {id, text}: plain text only, to one real account. */
async function sendMessage(req, env, admin) {
  const b = await req.json().catch(() => ({}));
  const text = typeof b.text === 'string' ? b.text.trim().slice(0, MESSAGE_MAX) : '';
  if (!text || typeof b.id !== 'string' || b.id === admin.id) return json({ error: 'bad_body' }, 400);
  if (!(await env.DB.prepare('SELECT 1 FROM users WHERE id = ?').bind(b.id).first())) return json({ error: 'no_user' }, 404);
  await env.DB.prepare('INSERT INTO messages (user_id, at, text) VALUES (?, ?, ?)').bind(b.id, now(), text).run();
  await env.DB.prepare(
    'DELETE FROM messages WHERE id NOT IN (SELECT id FROM messages ORDER BY id DESC LIMIT 2000)').run();
  return json({ ok: true });
}

async function listMessages(env) {
  const { results } = await env.DB.prepare(
    `SELECT m.id, m.at, m.text, m.delivered_at, m.seen_at, m.user_id AS user, u.email, u.name, u.photo
     FROM messages m LEFT JOIN users u ON u.id = m.user_id ORDER BY m.id DESC LIMIT 100`).all();
  return json({ messages: results });
}

/** GET /inbox: the owner's messages this phone hasn't had yet. */
async function inbox(env, user) {
  const { results } = await env.DB.prepare(
    'SELECT id, at, text FROM messages WHERE user_id = ? AND delivered_at IS NULL ORDER BY id LIMIT 20')
    .bind(user.id).all();
  if (results.length) {
    await env.DB.prepare(
      `UPDATE messages SET delivered_at = ? WHERE user_id = ? AND id IN (${results.map(() => '?').join(',')})`)
      .bind(now(), user.id, ...results.map((m) => m.id)).run();
  }
  return json({ messages: results });
}

/** POST /inbox/seen {ids}: the person opened the bell. */
async function inboxSeen(req, env, user) {
  const b = await req.json().catch(() => ({}));
  const ids = (Array.isArray(b.ids) ? b.ids : []).filter(Number.isInteger).slice(0, 50);
  if (ids.length) {
    await env.DB.prepare(
      `UPDATE messages SET seen_at = coalesce(seen_at, ?) WHERE user_id = ? AND id IN (${ids.map(() => '?').join(',')})`)
      .bind(now(), user.id, ...ids).run();
  }
  return json({ ok: true });
}

// ---- Routes ----

async function route(req, env) {
  const path = req.method + ' ' + new URL(req.url).pathname;
  if (path === 'GET /favicon.png' || path === 'GET /favicon.ico') {
    return new Response(Uint8Array.from(atob(FAVICON_PNG_B64), (c) => c.charCodeAt(0)), {
      headers: { 'content-type': 'image/png', 'cache-control': 'public, max-age=604800' } });
  }
  const page = { 'GET /': HOME_PAGE, 'GET /privacy': PRIVACY_PAGE, 'GET /admin': path === 'GET /admin' && adminPage(env, ADMIN_DEVICE),
    'GET /signin/desktop': path === 'GET /signin/desktop' && desktopSignInPage(env) }[path];
  if (page) return new Response(page, { headers: { 'content-type': 'text/html; charset=utf-8', ...PAGE_HEADERS } });
  if (path === 'POST /auth/google') return signIn(req, env);
  // Jam links: public (the page, and Android's check that JARX owns them).
  if (path === 'GET /.well-known/assetlinks.json') return json(jam.ASSET_LINKS);
  const jamLink = /^GET \/j\/([A-Za-z0-9]{1,12})$/.exec(path);
  if (jamLink) return jam.linkPage(jamLink[1].toUpperCase());
  const giftLink = /^GET \/g\/([A-Za-z0-9]{1,16})$/.exec(path);
  if (giftLink) return gifts.linkPage(giftLink[1]);

  const user = await sessionUser(req, env);
  if (!user) return json({ error: 'signed_out' }, 401);
  // Banned or waiting for approval: may only leave (sign out, delete the account).
  const leaving = path === 'POST /signout' || path === 'DELETE /me';
  if (user.status === 'banned' && !leaving) return json({ error: 'banned', reason: user.ban_reason || '' }, 403);
  if (user.status === 'pending' && !leaving) return json({ error: 'pending' }, 403);
  const isAdmin = user.email === env.ADMIN_EMAIL;

  const jamJoin = /^GET \/jam\/([A-Za-z0-9]{1,12})$/.exec(path);
  if (jamJoin) return jam.join(req, env, user, jamJoin[1].toUpperCase());
  const giftOpen = /^GET \/gift\/([A-Za-z0-9]{1,16})$/.exec(path);
  if (giftOpen) return gifts.open(env, giftOpen[1]);

  switch (path) {
    case 'GET /me':
      await env.DB.batch([
        env.DB.prepare('UPDATE users SET last_seen = ?, app_version = coalesce(?, app_version) WHERE id = ?')
          .bind(now(), clip(req.headers.get('x-jarx-version'), 40), user.id),
        env.DB.prepare('UPDATE sessions SET last_used = ? WHERE token_hash = ?').bind(now(), user.token_hash),
      ]);
      return json({ user: publicUser(user, env) });
    case 'PUT /me/birthday':
      return setBirthday(req, env, user);
    case 'POST /signout':
      await env.DB.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(user.token_hash).run();
      return json({ ok: true });
    case 'DELETE /me':
      await family.endLink(env, user.id);
      await env.DB.batch(['user_data', 'sessions', 'ai_usage', 'ai_reports', 'problem_reports', 'play_health', 'messages'].map((t) =>
        env.DB.prepare(`DELETE FROM ${t} WHERE user_id = ?`).bind(user.id))
        .concat(env.DB.prepare('DELETE FROM gifts WHERE from_user = ?').bind(user.id))
        .concat(env.DB.prepare('DELETE FROM family_links WHERE member_id = ? OR guardian_id = ?').bind(user.id, user.id))
        .concat(user.status === 'banned'
          // A ban outlives the account: keep a bare record so signing in
          // again is refused (name and photo are dropped).
          ? env.DB.prepare('UPDATE users SET name = NULL, photo = NULL, birthday = NULL WHERE id = ?').bind(user.id)
          : env.DB.prepare('DELETE FROM users WHERE id = ?').bind(user.id)));
      return json({ ok: true });
    case 'GET /sync':
      return getSync(req, env, user);
    case 'PUT /sync':
      return putSync(req, env, user);
    case 'POST /ai/chat':
      return ai.chat(req, env, user);
    case 'POST /ai/tags':
      return ai.tags(req, env, user);
    case 'POST /ai/transcribe':
      return ai.transcribe(req, env, user);
    case 'POST /ai/report':
      return ai.report(req, env, user);
    case 'POST /jam':
      return jam.create(req, env, user);
    case 'GET /remote':
      return remote.connect(req, env, user);
    case 'POST /report':
      return reportProblem(req, env, user);
    case 'POST /gift':
      return gifts.create(req, env, user);
    case 'GET /flags':
      return health.flagsFor(env, user, isAdmin);
    case 'GET /inbox':
      return inbox(env, user);
    case 'GET /family':
      return family.mine(env, user);
    case 'POST /family/allow':
      return family.allow(env, user);
    case 'POST /family/unlink':
      return family.unlink(env, user);
    case 'GET /admin/family':
      return isAdmin ? family.list(env, user) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/family':
      return isAdmin ? family.add(req, env, user) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/family/remove':
      return isAdmin ? family.remove(req, env, user) : json({ error: 'not_admin' }, 403);
    case 'POST /inbox/seen':
      return inboxSeen(req, env, user);
    case 'GET /admin/messages':
      return isAdmin ? listMessages(env) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/message':
      return isAdmin ? sendMessage(req, env, user) : json({ error: 'not_admin' }, 403);
    case 'POST /health':
      return health.report(req, env, user);
    case 'GET /admin/flags':
      return isAdmin ? health.adminFlags(env) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/flag':
      return isAdmin ? health.setFlag(req, env) : json({ error: 'not_admin' }, 403);
    case 'GET /admin/health':
      return isAdmin ? health.adminHealth(env) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/test-alert':
      return isAdmin ? health.testAlert(env) : json({ error: 'not_admin' }, 403);
    case 'GET /admin/problems':
      return isAdmin ? listProblems(env) : json({ error: 'not_admin' }, 403);
    case 'GET /admin/reports':
      return isAdmin ? ai.listReports(env) : json({ error: 'not_admin' }, 403);
    case 'GET /admin/users':
      return isAdmin ? listUsers(env, user) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/signout-phones':
      return isAdmin ? signOutPhones(req, env, user) : json({ error: 'not_admin' }, 403);
    case 'POST /admin/ban':
    case 'POST /admin/unban':
    case 'POST /admin/approve':
      if (!isAdmin) return json({ error: 'not_admin' }, 403);
      return setStatus(req, env, user, path.endsWith('/ban') ? 'banned' : 'active');
  }
  return json({ error: 'not_found' }, 404);
}

export default {
  async fetch(req, env) {
    try {
      // ponytail: one limit per address for everything; a shared Wi-Fi with
      // many JARX users stays far below it.
      if (env.LIMITER) {
        const ip = req.headers.get('cf-connecting-ip') || 'unknown';
        if (!(await env.LIMITER.limit({ key: ip })).success) return json({ error: 'slow_down' }, 429);
      }
      const res = await route(req, env);
      if (res.status === 101) return res; // a WebSocket: its headers can't change
      res.headers.set('x-content-type-options', 'nosniff');
      return res;
    } catch (e) {
      console.error(e);
      return json({ error: 'server' }, 500);
    }
  },
  // The hourly cron ([triggers] in wrangler.toml): playback alarms.
  async scheduled(_event, env, ctx) {
    ctx.waitUntil(health.hourly(env).catch((e) => console.error('hourly', e)));
    ctx.waitUntil(gifts.cleanup(env).catch((e) => console.error('gifts', e)));
  },
};

// ---- The owner's page: admin_page.js ----

// Sign-in for the laptop app (Google has no in-app sign-in on Windows). JARX
// opens this page in the browser with ?port=<local port>&state=<random>; the
// page gets Google's ID token and hands it to JARX on 127.0.0.1:<port>,
// which then signs in through POST /auth/google like a phone. Only a
// loopback address is ever used, and JARX checks state, so no other site or
// app can push a sign-in into it.
// ponytail: the token rides in the 127.0.0.1 URL (local history only; it
// expires in an hour and only signs into JARX); POST it instead if that matters.
function desktopSignInPage(env) {
  return `<!doctype html><html><head>${STYLE}<title>Sign in to JARX</title>
<script src="https://accounts.google.com/gsi/client" async></script></head><body>
<h1>Sign in to JARX on this laptop</h1>
<p id="msg">Choose your Google account. JARX opens by itself when you're done.</p>
<div id="g_id_onload" data-client_id="${env.GOOGLE_CLIENT_ID}" data-callback="signedIn"></div>
<div class="g_id_signin" data-type="standard" data-theme="filled_black" data-size="large" data-text="continue_with" data-shape="pill"></div>
<script>
var q = new URLSearchParams(location.search), port = q.get('port') || '', state = q.get('state') || '';
var ok = /^[0-9]{4,5}$/.test(port) && +port >= 1024 && +port <= 65535 && /^[A-Za-z0-9]{16,64}$/.test(state);
if (!ok) document.getElementById('msg').textContent = 'Open this page from JARX on your laptop (Settings › Account › Sign in).';
function signedIn(resp) {
  if (!ok) return;
  document.getElementById('msg').textContent = "You're signed in. Go back to JARX; you can close this tab.";
  location.href = 'http://127.0.0.1:' + port + '/done?state=' + encodeURIComponent(state) +
    '&id_token=' + encodeURIComponent(resp.credential);
}
</script></body></html>`;
}

// No framing by other sites, scripts only from here and Google's sign-in.
const PAGE_HEADERS = {
  'content-security-policy': [
    "default-src 'self'",
    "script-src 'self' 'unsafe-inline' https://accounts.google.com/gsi/client",
    "style-src 'self' 'unsafe-inline' https://accounts.google.com/gsi/style https://fonts.googleapis.com",
    'font-src https://fonts.gstatic.com',
    'frame-src https://accounts.google.com/gsi/',
    "connect-src 'self' https://accounts.google.com/gsi/",
    'img-src https: data:',
    "frame-ancestors 'none'",
  ].join('; '),
  'x-frame-options': 'DENY',
  'referrer-policy': 'no-referrer',
  'cross-origin-opener-policy': 'same-origin-allow-popups',
};

// ---- Public pages Google asks for (homepage, privacy policy) ----

const STYLE = `<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="icon" type="image/png" href="/favicon.png">
<style>body{font:16px/1.6 system-ui,sans-serif;max-width:720px;margin:0 auto;padding:24px 16px;background:#121212;color:#eee}
a{color:#ff7ab6}h1{font-size:26px}h2{font-size:19px;margin-top:28px}</style>`;

const HOME_PAGE = `<!doctype html><html><head>${STYLE}<title>JARX</title></head><body>
<h1>JARX</h1>
<p>JARX is a free music player for Android, made by Arnav Jaiswal. It is open source
(GPL-2.0), built on BloomeeTunes:
<a href="https://github.com/SofDev007/Jaiswal-audio">github.com/SofDev007/Jaiswal-audio</a>.</p>
<p>You sign in with Google so your playlists, Liked songs and what JARX learned about
your taste follow you to any phone.</p>
<p><a href="/privacy">Privacy policy</a> · Contact: arnavjaiswal.aj@gmail.com</p>
</body></html>`;

const PRIVACY_PAGE = `<!doctype html><html><head>${STYLE}<title>JARX privacy policy</title></head><body>
<h1>JARX privacy policy</h1>
<p>Last updated 22 November 2026. JARX is run by Arnav Jaiswal (arnavjaiswal.aj@gmail.com).</p>

<h2>What JARX stores about you</h2>
<ul>
<li><b>From your Google account:</b> your Google account id, email address, name and
profile photo. JARX never sees your Google password.</li>
<li><b>Your music:</b> your playlists, Liked songs, what JARX learned about your taste
(artists, languages and moods you play, and when), and how long you have listened.</li>
<li><b>Your phones:</b> the phone model name, the JARX version, and when you first and
last used JARX. While JARX is open, the song each of your phones is
playing is passed to your other signed-in phones (so you can control them); it is not stored.</li>
</ul>

<h2>Why</h2>
<p>To sign you in, to bring your music back on another phone, to suggest songs you
will like, and so the owner can stop accounts that misuse JARX.</p>

<h2>Where it is kept</h2>
<p>On a server run on Cloudflare (Cloudflare Workers and D1). Connections are encrypted
(HTTPS). Your sign-in on the phone is kept in Android's secure storage.</p>

<h2>Who sees it</h2>
<p>Only you and the owner of JARX. It is not sold, not used for ads and not given to
anyone else, unless the law requires it.</p>

<h2>Other services JARX talks to</h2>
<p>Songs, pictures and lyrics come from music services through JARX plugins, which
contact those services directly from your phone (for example YouTube). JARX looks up
your country from your internet address to choose plugins that work there, and
downloads plugins from GitHub. Those services have their own privacy policies.</p>

<h2>JARX AI (Jarvix)</h2>
<p>Jarvix, the music buddy in JARX, is off until you turn it on. When you chat with it,
your messages go through the JARX server to an outside AI service (Groq, OpenRouter or
Cloudflare Workers AI) to get a reply. Some free AI services may use what they receive
to improve their products. With each message JARX sends what helps pick music: the song
playing, songs you played recently, your top artists, your languages, the names and
songs of your playlists, and the short notes Jarvix keeps about your taste. Your name,
email and contacts are never sent. Your chats and Jarvix's notes stay on your phone;
the server does not store chats. It only counts messages per day (for the daily limit)
and keeps replies you report, so the owner can check them. To tag songs with moods,
JARX also sends song titles, artists and albums (nothing about you); those tags are
shared by everyone.</p>

<h2>Song gifts</h2>
<p>When you gift a song (Christmas), the server keeps the song's details, your note and your
first name, so whoever opens the link can see who it's from. Anyone signed in to JARX with
the link can open it. Gifts are deleted after 60 days, or when you delete your account.</p>

<h2>Playback health</h2>
<p>From version 2.3.4, JARX sends the server, once an hour, how many songs played and how
many failed to play, per music source and plugin version, with the kind of error (for
example "timeout"). No song names and nothing about what you listen to. It is linked to
your account only to count how many phones have a problem, and deleted after 30 days.
If a source starts failing for many people, the owner gets an alert to fix it fast.</p>

<h2>Report a problem</h2>
<p>When you send a problem from Settings › Report a problem, the server keeps what you
wrote with your JARX version and phone model, so the owner can fix it.</p>

<h2>Deleting your data</h2>
<p>In JARX, open Settings › Account › Delete my account. That removes everything above
from the server at once. You can also email arnavjaiswal.aj@gmail.com and ask for
deletion. Signing out keeps your music on the phone but ends that phone's sign-in.</p>

<h2>Children</h2>
<p>JARX is not meant for children under 13.</p>

<h2>Changes</h2>
<p>If this policy changes, the new version will be posted here with a new date.</p>
</body></html>`;
