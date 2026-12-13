// Playback health and app switches (2.3.4+62).
// - Phones send hourly totals of songs played / failed per source (plugin)
//   and plugin version, with the kind of error. No song names, nothing about
//   the person; the account id only tells how many phones are affected.
//   Kept 30 days.
// - Every hour (cron) the server checks the last two hours: a source failing
//   more than 20% of its plays on 3 or more phones sends the owner a
//   Telegram message (secrets TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID).
// - App switches the owner flips on /admin, e.g. Rewind: off / me / everyone.

const json = (body, status = 200) => Response.json(body, { status });
const clip = (v, n) => String(v ?? '').slice(0, n);
const HOUR = 3600_000;
const KEEP_DAYS = 30;
export const FAIL_SHARE = 0.2;
export const MIN_PHONES = 3;
const MIN_PLAYS = 10;

export const FLAGS = {
  // 'chosen': only the people the owner ticked (app_flags '<name>:users').
  rewind: ['off', 'me', 'chosen', 'everyone'],
  christmas: ['off', 'me', 'chosen', 'everyone'],
  // Which page of the app's Home card comes first; sent to apps as is.
  homeCardOrder: ['auto', 'rewind', 'christmas'],
  // The last day phones show Rewind (from 1 Dec); sent to apps as is.
  rewindUntil: ['jan31', 'jan7', 'feb28'],
};
const AS_IS = new Set(['homeCardOrder', 'rewindUntil']);

async function flag(env, name) {
  const row = await env.DB.prepare('SELECT value FROM app_flags WHERE name = ?').bind(name).first();
  return row?.value ?? FLAGS[name][0];
}

/** The people ticked for a 'chosen' switch. */
async function chosen(env, name) {
  try {
    const v = JSON.parse((await env.DB.prepare('SELECT value FROM app_flags WHERE name = ?').bind(name + ':users').first())?.value || '[]');
    return Array.isArray(v) ? v.filter((x) => typeof x === 'string') : [];
  } catch { return []; }
}

/** GET /flags: what this person's app should show. */
export async function flagsFor(env, user, isAdmin) {
  const out = {};
  for (const name of Object.keys(FLAGS)) {
    const v = await flag(env, name);
    out[name] = AS_IS.has(name) ? v
      : v === 'everyone' || ((v === 'me' || v === 'chosen') && isAdmin)
        || (v === 'chosen' && (await chosen(env, name)).includes(user.id));
  }
  return json(out);
}

export async function adminFlags(env) {
  const out = {}, users = {};
  for (const name of Object.keys(FLAGS)) {
    out[name] = await flag(env, name);
    if (FLAGS[name].includes('chosen')) users[name] = await chosen(env, name);
  }
  return json({ flags: out, choices: FLAGS, users });
}

const put = (env, name, value) => env.DB.prepare(
  'INSERT INTO app_flags (name, value) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET value = excluded.value').bind(name, value);

/** {name, value} and, for 'chosen', users: [ids] (only real accounts kept). */
export async function setFlag(req, env) {
  const b = await req.json().catch(() => null);
  if (!b || !FLAGS[b.name]?.includes(b.value)) return json({ error: 'bad_body' }, 400);
  const stmts = [put(env, b.name, b.value)];
  if (b.value === 'chosen') {
    if (!Array.isArray(b.users)) return json({ error: 'bad_body' }, 400);
    const ids = [...new Set(b.users.filter((x) => typeof x === 'string'))].slice(0, 500);
    const real = [];
    for (const id of ids) if (await env.DB.prepare('SELECT 1 FROM users WHERE id = ?').bind(id).first()) real.push(id);
    stmts.push(put(env, b.name + ':users', JSON.stringify(real)));
  }
  await env.DB.batch(stmts);
  return json({ ok: true });
}

/** POST /health: {hours: [{hour, sources: [{source, version, played, failed, kinds}]}]} */
export async function report(req, env, user) {
  const b = await req.json().catch(() => null);
  const hours = Array.isArray(b?.hours) ? b.hours.slice(0, 48) : null;
  if (!hours) return json({ error: 'bad_body' }, 400);
  const app = clip(req.headers.get('x-jarx-version'), 40);
  const oldest = Date.now() - KEEP_DAYS * 86400_000;
  const stmts = [];
  for (const h of hours) {
    const hour = Math.floor(Number(h?.hour) / HOUR) * HOUR;
    if (!Number.isFinite(hour) || hour < oldest || hour > Date.now() + HOUR) continue;
    for (const s of (Array.isArray(h.sources) ? h.sources : []).slice(0, 20)) {
      const played = Math.min(Math.max(0, Math.round(Number(s?.played) || 0)), 2000);
      const failed = Math.min(Math.max(0, Math.round(Number(s?.failed) || 0)), 2000);
      const source = clip(s?.source, 120);
      if (!source || played + failed === 0) continue;
      const kinds = {};
      for (const [k, v] of Object.entries(s.kinds && typeof s.kinds === 'object' ? s.kinds : {}).slice(0, 10)) {
        const n = Math.round(Number(v) || 0);
        if (n > 0) kinds[clip(k, 30)] = Math.min(n, 2000);
      }
      stmts.push(env.DB.prepare(
        `INSERT INTO play_health (hour, user_id, device, source, version, app, played, failed, kinds)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(hour, user_id, device, source, version) DO UPDATE SET
           played = played + excluded.played, failed = failed + excluded.failed, kinds = excluded.kinds, app = excluded.app`)
        .bind(hour, user.id, clip(user.session_device, 120) || '', source, clip(s.version, 20), app, played, failed,
          JSON.stringify(kinds)));
    }
  }
  if (stmts.length) await env.DB.batch(stmts.slice(0, 200));
  return json({ ok: true });
}

/** Per source over the last [hours] hours: plays, failures, phones. */
async function totals(env, since) {
  const { results } = await env.DB.prepare(
    `SELECT source, group_concat(DISTINCT version) AS versions, sum(played) AS played, sum(failed) AS failed,
            count(DISTINCT user_id || '|' || device) AS phones,
            count(DISTINCT CASE WHEN failed > 0 THEN user_id || '|' || device END) AS failingPhones
     FROM play_health WHERE hour >= ? GROUP BY source ORDER BY source`).bind(since).all();
  return results;
}

/** The sources that should raise an alarm. */
export function alarming(rows) {
  return rows.filter((r) => r.played + r.failed >= MIN_PLAYS && r.failingPhones >= MIN_PHONES
    && r.failed / (r.played + r.failed) > FAIL_SHARE);
}

export async function adminHealth(env) {
  const now = Date.now();
  const day = await totals(env, now - 24 * HOUR);
  const { results: hourly } = await env.DB.prepare(
    `SELECT hour, source, sum(played) AS played, sum(failed) AS failed, count(DISTINCT user_id) AS phones
     FROM play_health WHERE hour >= ? GROUP BY hour, source ORDER BY hour`).bind(now - 48 * HOUR).all();
  const { results: kinds } = await env.DB.prepare(
    'SELECT source, kinds FROM play_health WHERE hour >= ? AND failed > 0').bind(now - 24 * HOUR).all();
  const why = {};
  for (const k of kinds) {
    const m = (why[k.source] ??= {});
    addKinds(m, k.kinds);
  }
  // Each phone, per source: whose it is, which phone, what happened.
  const { results: rows } = await env.DB.prepare(
    `SELECT h.source, h.user_id, h.device, h.version, h.app, h.played, h.failed, h.kinds, u.name, u.email, u.photo
     FROM play_health h LEFT JOIN users u ON u.id = h.user_id WHERE h.hour >= ?`).bind(now - 24 * HOUR).all();
  const phones = {};
  for (const r of rows) {
    const key = r.source + '|' + r.user_id + '|' + r.device;
    const p = (phones[key] ??= { source: r.source, user: r.user_id, name: r.name, email: r.email, photo: r.photo,
      device: r.device, versions: [], app: r.app, played: 0, failed: 0, why: {} });
    p.played += r.played; p.failed += r.failed;
    if (!p.versions.includes(r.version)) p.versions.push(r.version);
    if (r.app) p.app = r.app;
    addKinds(p.why, r.kinds);
  }
  const byPhone = Object.values(phones).sort((a, b) => b.failed - a.failed || b.played - a.played);
  return json({ day, hourly, why, byPhone, telegram: !!(env.TELEGRAM_BOT_TOKEN && env.TELEGRAM_CHAT_ID) });
}

function addKinds(into, text) {
  try { for (const [n, v] of Object.entries(JSON.parse(text || '{}'))) into[n] = (into[n] ?? 0) + v; } catch {}
}

export async function telegram(env, text) {
  if (!env.TELEGRAM_BOT_TOKEN || !env.TELEGRAM_CHAT_ID) return false;
  const res = await fetch(`https://api.telegram.org/bot${env.TELEGRAM_BOT_TOKEN}/sendMessage`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ chat_id: env.TELEGRAM_CHAT_ID, text, disable_web_page_preview: true }),
  });
  return res.ok;
}

export async function testAlert(env) {
  const ok = await telegram(env, '✅ JARX Alerts test: this bot can reach you. (Sent from the admin page.)');
  return ok ? json({ ok: true }) : json({ error: 'telegram_failed' }, 502);
}

/** The hourly cron: alarm on failing sources (once per 6 h each), tidy up. */
export async function hourly(env) {
  const now = Date.now();
  const bad = alarming(await totals(env, now - 2 * HOUR));
  for (const r of bad) {
    const key = 'alert:' + r.source;
    const last = Number((await env.DB.prepare('SELECT value FROM app_flags WHERE name = ?').bind(key).first())?.value || 0);
    if (now - last < 6 * HOUR) continue;
    const share = Math.round(r.failed * 100 / (r.played + r.failed));
    const sent = await telegram(env,
      `⚠️ JARX: ${r.source} (v${r.versions}) is failing ${share}% of plays ` +
      `(${r.failed} of ${r.played + r.failed}) on ${r.failingPhones} phones in the last 2 hours.\n` +
      'YouTube may have changed something. Check /admin.');
    if (sent) {
      await env.DB.prepare('INSERT INTO app_flags (name, value) VALUES (?, ?) ON CONFLICT(name) DO UPDATE SET value = excluded.value')
        .bind(key, String(now)).run();
    }
  }
  await env.DB.prepare('DELETE FROM play_health WHERE hour < ?').bind(now - KEEP_DAYS * 86400_000).run();
  return bad;
}
