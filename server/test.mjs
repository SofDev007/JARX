// End-to-end check of the Worker with a real SQLite database (node:sqlite)
// and a fake Google key. Run: node test.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import worker from './src/index.js';
import { adminPage } from './src/admin_page.js';

// D1's API over node:sqlite.
const db = new DatabaseSync(':memory:');
db.exec(readFileSync(new URL('./schema.sql', import.meta.url), 'utf8'));
const stmt = (sql, args = []) => ({
  bind: (...a) => stmt(sql, a),
  first: async () => db.prepare(sql).get(...args) ?? null,
  all: async () => ({ results: db.prepare(sql).all(...args) }),
  run: async () => ({ success: true, meta: { changes: Number(db.prepare(sql).run(...args).changes) } }),
});
const env = {
  DB: { prepare: (sql) => stmt(sql), batch: async (list) => { for (const s of list) await s.run(); } },
  GOOGLE_CLIENT_ID: 'cid', ADMIN_EMAIL: 'owner@x.com',
};

// A fake Google: our own key pair, served as Google's certs.
const pair = await crypto.subtle.generateKey(
  { name: 'RSASSA-PKCS1-v1_5', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: 'SHA-256' },
  true, ['sign', 'verify']);
const jwk = { ...(await crypto.subtle.exportKey('jwk', pair.publicKey)), kid: 'k1', alg: 'RS256', use: 'sig' };
globalThis.fetch = async () => Response.json({ keys: [jwk] }, { headers: { 'cache-control': 'max-age=60' } });
const b64 = (x) => Buffer.from(typeof x === 'string' ? x : new Uint8Array(x)).toString('base64url');
async function googleToken(claims) {
  const head = b64(JSON.stringify({ alg: 'RS256', kid: 'k1' }));
  const body = b64(JSON.stringify({
    iss: 'https://accounts.google.com', aud: 'cid', exp: Date.now() / 1000 + 600, email_verified: true, ...claims }));
  const sig = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', pair.privateKey, new TextEncoder().encode(head + '.' + body));
  return head + '.' + body + '.' + b64(sig);
}

async function call(method, path, { token, body } = {}) {
  const headers = { 'content-type': 'application/json' };
  if (token) headers.authorization = 'Bearer ' + token;
  const res = await worker.fetch(new Request('https://jarx.test' + path,
    { method, headers, body: body && JSON.stringify(body) }), env);
  return { status: res.status, body: res.headers.get('content-type').includes('json') ? await res.json() : await res.text() };
}
const signIn = async (claims, device = 'realme 5 Pro') =>
  call('POST', '/auth/google', { body: { idToken: await googleToken(claims), device, appVersion: '2.0.0+34' } });

const sis = { sub: 's1', email: 'sis@x.com', name: 'Sis', picture: 'https://p/s.jpg' };
const owner = { sub: 'o1', email: 'owner@x.com', name: 'Owner' };

// Bad tokens are refused.
assert.equal((await signIn({ ...sis, aud: 'other-app' })).status, 401, 'wrong app');
assert.equal((await signIn({ ...sis, exp: 1 })).status, 401, 'expired');
assert.equal((await signIn({ ...sis, email_verified: false })).status, 401, 'unverified email');
const good = await googleToken(sis);
const forged = good.slice(0, good.lastIndexOf('.') + 1) + b64('x'.repeat(256));
assert.equal((await call('POST', '/auth/google', { body: { idToken: forged } })).status, 401, 'bad signature');
assert.equal((await call('POST', '/auth/google', { body: { idToken: 'junk' } })).status, 401, 'junk');
assert.equal((await call('GET', '/me')).status, 401, 'no session');
assert.equal((await call('GET', '/me', { token: 'f'.repeat(64) })).status, 401, 'unknown session');

// Sign in, who am I.
const s = await signIn(sis);
assert.equal(s.status, 200);
assert.match(s.body.token, /^[0-9a-f]{64}$/);
assert.equal(s.body.user.admin, false);
const me = await call('GET', '/me', { token: s.body.token });
assert.equal(me.body.user.name, 'Sis');

// Birthday: a real day only; null removes it; it comes back with /me.
assert.equal(me.body.user.birthday, '', 'no birthday yet');
for (const bad of ['2001-02-29', '2001-13-01', '1899-12-31', '3000-01-01', '1-1-2001', 20010101, '2001-01-01x']) {
  assert.equal((await call('PUT', '/me/birthday', { token: s.body.token, body: { birthday: bad } })).status, 400, `refused ${bad}`);
}
assert.equal((await call('PUT', '/me/birthday', { token: s.body.token, body: {} })).status, 400, 'no birthday field');
const bday = await call('PUT', '/me/birthday', { token: s.body.token, body: { birthday: '2004-02-29' } });
assert.equal(bday.status, 200);
assert.equal(bday.body.user.birthday, '2004-02-29');
assert.equal((await call('GET', '/me', { token: s.body.token })).body.user.birthday, '2004-02-29', 'kept');
await call('PUT', '/me/birthday', { token: s.body.token, body: { birthday: null } });
assert.equal((await call('GET', '/me', { token: s.body.token })).body.user.birthday, '', 'removed');
await call('PUT', '/me/birthday', { token: s.body.token, body: { birthday: '2003-08-15' } });

// Sync: newest wins, a phone clock in the future is clamped.
const t = s.body.token;
await call('PUT', '/sync', { token: t, body: { library: { data: { playlists: ['A'] }, updatedAt: 100 } } });
await call('PUT', '/sync', { token: t, body: { library: { data: { playlists: ['old'] }, updatedAt: 50 } } });
let sync = await call('GET', '/sync', { token: t });
assert.deepEqual(sync.body.library, { data: { playlists: ['A'] }, updatedAt: 100 });
const put = await call('PUT', '/sync', { token: t, body: {
  library: { data: { playlists: ['B'] }, updatedAt: 200 }, taste: { data: { w: 1 }, updatedAt: Date.now() + 9e9 } } });
assert.ok(put.body.updatedAt.taste <= Date.now(), 'future clock clamped');
sync = await call('GET', '/sync', { token: t });
assert.deepEqual(sync.body.library.data, { playlists: ['B'] });
assert.deepEqual(sync.body.taste.data, { w: 1 });
// Arcade best scores sync as their own kind.
const arcadePut = await call('PUT', '/sync', { token: t, body: { arcade: { data: { hop: 42, slice: 860 }, updatedAt: 300 } } });
assert.equal(arcadePut.status, 200);
assert.deepEqual((await call('GET', '/sync', { token: t })).body.arcade.data, { hop: 42, slice: 860 });
assert.equal((await call('PUT', '/sync', { token: t, body: { taste: { data: 'x'.repeat(2e6), updatedAt: 1 } } })).status, 413);
assert.equal((await call('PUT', '/sync', { token: t, body: { taste: { data: 1, updatedAt: 'soon' } } })).status, 400);

// Only the owner sees the admin list.
assert.equal((await call('GET', '/admin/users', { token: t })).status, 403);
const o = await signIn(owner, 'admin page');
assert.equal(o.body.user.admin, true);
let users = (await call('GET', '/admin/users', { token: o.body.token })).body.users;
assert.equal(users.length, 2);
assert.equal(users.find((u) => u.id === 's1').phones, 1);
assert.equal(users.find((u) => u.id === 'o1').phones, 0, 'admin page is not a phone');
assert.equal((await call('POST', '/admin/ban', { token: o.body.token, body: { id: 'o1' } })).status, 400, 'no self-ban');

// Ban: the open session and new sign-ins are refused with the reason.
await call('POST', '/admin/ban', { token: o.body.token, body: { id: 's1', reason: 'spam' } });
assert.deepEqual((await call('GET', '/me', { token: t })).body, { error: 'banned', reason: 'spam' });
assert.equal((await signIn(sis)).status, 403);
users = (await call('GET', '/admin/users', { token: o.body.token })).body.users;
assert.equal(users.find((u) => u.id === 's1').status, 'banned');
await call('POST', '/admin/unban', { token: o.body.token, body: { id: 's1' } });
assert.equal((await call('GET', '/me', { token: t })).status, 200, 'unbanned');

// Sign out ends only that session; delete removes everything.
const t2 = (await signIn(sis, 'OPPO CPH2641')).body.token;
await call('POST', '/signout', { token: t2 });
assert.equal((await call('GET', '/me', { token: t2 })).status, 401);
assert.equal((await call('GET', '/me', { token: t })).status, 200);
await call('DELETE', '/me', { token: t });
assert.equal((await call('GET', '/me', { token: t })).status, 401);
const again = await signIn(sis);
assert.deepEqual((await call('GET', '/sync', { token: again.body.token })).body, {}, 'fresh after delete');

// Approval on: new people wait until the owner approves them.
env.APPROVAL = 'on';
const friend = { sub: 'f1', email: 'friend@x.com', name: 'Friend' };
const f = await signIn(friend);
assert.equal(f.status, 200);
assert.equal(f.body.user.status, 'pending');
assert.deepEqual((await call('GET', '/me', { token: f.body.token })).body, { error: 'pending' });
assert.equal((await call('GET', '/sync', { token: f.body.token })).status, 403);
assert.equal((await signIn(owner)).body.user.status, 'active', 'the owner never waits');
assert.equal((await signIn(sis, 'Pixel 8')).body.user.status, 'active', 'known users keep their status');
assert.equal((await call('POST', '/admin/approve', { token: again.body.token, body: { id: 'f1' } })).status, 403, 'only the owner approves');
await call('POST', '/admin/approve', { token: o.body.token, body: { id: 'f1' } });
assert.equal((await call('GET', '/me', { token: f.body.token })).status, 200, 'approved');

// One listening row per phone; unknown kinds ignored; unchanged kinds come back without data.
const ft = f.body.token;
await call('PUT', '/sync', { token: ft, body: {
  'listening:aaaaaaaa': { data: { totalMs: 1 }, updatedAt: 10 },
  'listening:bbbbbbbb': { data: { totalMs: 2 }, updatedAt: 20 },
  history: { data: [1], updatedAt: 30 },
  junk: { data: 1, updatedAt: 5 } } });
const s2 = (await call('GET', '/sync?history=30&listening:aaaaaaaa=0', { token: ft })).body;
assert.deepEqual(Object.keys(s2).sort(), ['history', 'listening:aaaaaaaa', 'listening:bbbbbbbb']);
assert.equal(s2.history.data, undefined, 'unchanged: no data');
assert.equal(s2.history.updatedAt, 30);
assert.equal(s2['listening:aaaaaaaa'].data.totalMs, 1);

// Listening rows: limited in size and in number of phones per account.
assert.equal((await call('PUT', '/sync', { token: ft, body: {
  'listening:cccccccc': { data: 'x'.repeat(300_000), updatedAt: 40 } } })).status, 413, 'listening too big');
for (let i = 0; i < 8; i++) {
  const r = await call('PUT', '/sync', { token: ft, body: {
    [`listening:${String(i).repeat(8)}`]: { data: { totalMs: i }, updatedAt: 50 } } });
  assert.equal(r.status, i < 8 ? 200 : 413);
}
const tooMany = await call('PUT', '/sync', { token: ft, body: {
  'listening:dddddddd': { data: { totalMs: 1 }, updatedAt: 60 } } });
assert.deepEqual([tooMany.status, tooMany.body.error], [413, 'too_many_phones'], '11th phone refused');
assert.equal((await call('PUT', '/sync', { token: ft, body: {
  'listening:aaaaaaaa': { data: { totalMs: 9 }, updatedAt: 70 } } })).status, 200, 'known phone still updates');

// A banned account may still sign out or delete itself, nothing else.
const b1 = (await signIn({ sub: 'b1', email: 'bad@x.com', name: 'Bad' })).body.token;
await call('POST', '/admin/approve', { token: o.body.token, body: { id: 'b1' } });
await call('POST', '/admin/ban', { token: o.body.token, body: { id: 'b1', reason: 'x' } });
assert.equal((await call('GET', '/sync', { token: b1 })).status, 403);
assert.equal((await call('DELETE', '/me', { token: b1 })).status, 200, 'banned can delete');
assert.equal((await signIn({ sub: 'b1', email: 'bad@x.com', name: 'Bad' })).status, 403, 'ban survives deleting the account');
assert.equal((await call('GET', '/sync', { token: b1 })).status, 401, 'its sessions are gone');

// Parallel uploads can't push an account past 10 phones.
const p1 = (await signIn({ sub: 'p1', email: 'p@x.com', name: 'P' })).body.token;
await call('POST', '/admin/approve', { token: o.body.token, body: { id: 'p1' } });
await Promise.all(Array.from({ length: 15 }, (_, i) => call('PUT', '/sync', { token: p1, body: {
  [`listening:${i.toString(16).padStart(8, 'a')}`]: { data: { totalMs: i }, updatedAt: 5 } } })));
assert.equal(db.prepare("SELECT count(*) AS n FROM user_data WHERE user_id = 'p1'").get().n, 10);

// Too many requests from one address are refused.
env.LIMITER = { limit: async () => ({ success: false }) };
assert.equal((await call('GET', '/me', { token: ft })).status, 429);
delete env.LIMITER;

// Phones: signing in again on the same phone replaces its old sign-in; the
// owner sees each phone and can sign out one or all of them.
const ph = { sub: 'ph1', email: 'phones@x.com', name: 'Phones' };
await signIn(ph, 'realme RMX1971');
await call('POST', '/admin/approve', { token: o.body.token, body: { id: 'ph1' } });
const old1 = (await signIn(ph, 'realme RMX1971')).body.token;
const fresh1 = (await signIn(ph, 'realme RMX1971')).body.token;
assert.equal((await call('GET', '/me', { token: old1 })).status, 401, 'old sign-in of the same phone replaced');
assert.equal((await call('GET', '/me', { token: fresh1 })).status, 200);
await signIn(ph, 'OPPO CPH2641');
let list = (await call('GET', '/admin/users', { token: o.body.token })).body;
let pu = list.users.find((u) => u.id === 'ph1');
assert.equal(pu.phones, 2);
assert.deepEqual(pu.sessions.map((x) => x.device).sort(), ['OPPO CPH2641', 'realme RMX1971']);
assert.ok(pu.sessions.every((x) => x.last_used > 0 && x.created_at > 0 && x.expires_at > x.created_at));
assert.equal(typeof list.stats.users, 'number');
assert.equal(typeof list.stats.aiChatsToday, 'number');
assert.equal((await call('POST', '/admin/signout-phones', { token: fresh1, body: { id: 'ph1' } })).status, 403, 'owner only');
const oppo = pu.sessions.find((x) => x.device === 'OPPO CPH2641');
await call('POST', '/admin/signout-phones', { token: o.body.token, body: { sid: oppo.sid } });
pu = (await call('GET', '/admin/users', { token: o.body.token })).body.users.find((u) => u.id === 'ph1');
assert.equal(pu.phones, 1, 'one phone signed out');
assert.equal((await call('GET', '/me', { token: fresh1 })).status, 200, 'the other phone stays');
await call('POST', '/admin/signout-phones', { token: o.body.token, body: { id: 'ph1' } });
assert.equal((await call('GET', '/me', { token: fresh1 })).status, 401, 'all phones signed out');
await call('POST', '/admin/signout-phones', { token: o.body.token, body: { id: 'o1' } });
assert.equal((await call('GET', '/admin/users', { token: o.body.token })).status, 200, "the admin page keeps its own sign-in");

// Only the owner's sign-in may be named "admin page" (it's hidden from the
// phone list); anyone else's is renamed, so no phone can hide.
const sneaky = { sub: 'sn1', email: 'sneaky@x.com', name: 'Sneaky' };
await signIn(sneaky, 'admin page');
await call('POST', '/admin/approve', { token: o.body.token, body: { id: 'sn1' } });
const sn = (await call('GET', '/admin/users', { token: o.body.token })).body.users.find((u) => u.id === 'sn1');
assert.equal(sn.phones, 1, 'a non-owner "admin page" counts as a phone');
assert.deepEqual(sn.sessions.map((x) => [x.device, x.admin]), [['Unknown phone', false]]);

// The favicon is served for every page.
const fav = await worker.fetch(new Request('https://jarx.test/favicon.png'), env);
assert.equal(fav.headers.get('content-type'), 'image/png');
assert.deepEqual([...new Uint8Array(await fav.arrayBuffer()).slice(1, 4)], [0x50, 0x4e, 0x47]);

// The admin page is served.
const page = await call('GET', '/admin');
assert.match(page.body, /data-client_id="cid"/);
const raw = await worker.fetch(new Request('https://jarx.test/admin'), env);
assert.equal(raw.headers.get('x-frame-options'), 'DENY');
assert.match(raw.headers.get('content-security-policy'), /frame-ancestors 'none'/);
assert.equal(raw.headers.get('x-content-type-options'), 'nosniff');
assert.equal((await call('GET', '/nope', { token: o.body.token })).status, 404);
// The laptop sign-in page: Google's button, and it only ever hands the token
// to a loopback address.
const desk = await call('GET', '/signin/desktop');
assert.equal(desk.status, 200);
assert.match(desk.body, /data-client_id="cid"/);
assert.match(desk.body, /'http:\/\/127\.0\.0\.1:' \+ port/);
assert.doesNotMatch(desk.body, /localhost|location\.href = q\.get/);

// ---- JARX AI ----
// A fake Workers AI (no Groq/OpenRouter keys: it is the only provider).
let aiCalls = [];
let aiAnswer = () => '';
env.AI = { run: async (model, input) => { aiCalls.push(input); return { response: aiAnswer(input) }; } };
const say = (text, context) => call('POST', '/ai/chat', { token: ft, body: { messages: [{ role: 'user', content: text }], context } });

aiAnswer = () => 'Sure! ' + JSON.stringify({ reply: 'Hey {name}, try these', helpline: false, remember: ['gym in the evening'],
  mix: { title: 'Beast mode', moods: ['dance', 'nonsense'], fromPlaylists: ['Gym'], songs: [{ title: 'Brown Munde', artist: 'AP Dhillon' }, { title: '' }] } });
const c1 = await say('hype me up', { playing: 'Kesariya — Arijit Singh', playlists: { Gym: ['Excuses — AP Dhillon'] }, memory: ['likes Punjabi'] });
assert.equal(c1.status, 200);
assert.equal(c1.body.reply, 'Hey {name}, try these', 'the name placeholder is left for the phone');
assert.deepEqual(c1.body.mix.moods, ['dance'], 'unknown moods dropped');
assert.deepEqual(c1.body.mix.songs, [{ title: 'Brown Munde', artist: 'AP Dhillon' }], 'empty songs dropped');
const sys = aiCalls[0].messages[0].content;
assert.match(sys, /Excuses — AP Dhillon/, 'playlists reach the AI');
assert.doesNotMatch(sys, /Download one song: tap ⋮/, 'no JARX guide for a music ask (62: smaller asks)');
aiCalls = [];
await say('how do i download a song?');
assert.match(aiCalls[0].messages[0].content, /Download one song: tap ⋮ next to the song, then Download/, 'the JARX guide reaches the AI for a how-to');
assert.match(sys, /You are Jarvix,/, 'named Jarvix');
assert.match(sys, /likes Punjabi/, 'memory reaches the AI');
assert.doesNotMatch(sys, /friend@x\.com|Friend/, 'name and email never sent');

aiAnswer = () => JSON.stringify({ reply: "I'm here for you.", helpline: true, mix: null });
const c2 = await say('i feel really low');
assert.deepEqual([c2.body.helpline, c2.body.mix], [true, null]);
assert.equal((await call('POST', '/ai/chat', { token: ft, body: { messages: [] } })).status, 400, 'no message');

// Every provider down: 503, and it doesn't count.
aiAnswer = () => 'not json';
assert.equal((await say('hello')).status, 503);
assert.equal(db.prepare("SELECT chats FROM ai_usage WHERE user_id = 'f1'").get().chats, 3, 'failed call refunded');

// Daily limit.
env.AI_DAILY_LIMIT = '4';
aiAnswer = () => JSON.stringify({ reply: 'ok' });
assert.equal((await say('one more')).status, 200);
const lim = await say('and another');
assert.deepEqual([lim.status, lim.body.error], [429, 'ai_limit'], 'limit reached');
delete env.AI_DAILY_LIMIT;

// Build 43 fix: an answer without a reply is a failure (never a bare "🎶"),
// the reply is found under other keys, old "🎶" replies never reach the
// model again, and "play" passes through.
aiAnswer = () => JSON.stringify({ reply: '', mix: null });
const empty = await call('POST', '/ai/chat', { token: ft, body: { messages: [{ role: 'user', content: 'roast my taste' }] } });
assert.deepEqual([empty.status, empty.body.error], [503, 'ai_down'], 'empty reply = AI down, not 🎶');
aiAnswer = () => JSON.stringify({ message: 'Your taste? Pure Pritam at 2am.' });
aiCalls = [];
const alt = await call('POST', '/ai/chat', { token: ft, body: { messages: [
  { role: 'user', content: 'roast my taste' }, { role: 'assistant', content: '🎶' },
  { role: 'user', content: 'roast my taste' }] } });
assert.equal(alt.body.reply, 'Your taste? Pure Pritam at 2am.');
assert.ok(!aiCalls.at(-1).messages.some((m) => m.content === '🎶'), 'old 🎶 replies dropped');
aiAnswer = () => JSON.stringify({ reply: '', play: { title: 'Kesariya', artist: 'Arijit Singh' } });
const pl = await say('play kesariya');
assert.deepEqual(pl.body.play, { title: 'Kesariya', artist: 'Arijit Singh', video: false });
assert.equal(pl.body.reply, 'Playing it now. ▶');
assert.ok(!JSON.stringify((await say('hi')).body).includes('🎶'));
// Reports: 20 a day per person, then refused (others' reports stay).
// Sent all at once: the cap still holds.
await Promise.all(Array.from({ length: 25 }, (_, i) =>
  call('POST', '/ai/report', { token: p1, body: { said: 'x', reply: 'r' + i } })));
assert.equal(db.prepare("SELECT count(*) AS n FROM ai_reports WHERE user_id = 'p1'").get().n, 20, 'reports capped per person');
assert.equal((await call('POST', '/ai/report', { token: p1, body: { reply: 'one more' } })).status, 429);
aiAnswer = () => JSON.stringify({ reply: 'Here it is', play: { title: 'Aadat', artist: 'Jal', video: true } });
assert.equal((await say('show me the video of aadat')).body.play.video, true, 'video flag passes through');


// 62: Jarvix actions: only known ones, values checked, at most 4.
{
  aiAnswer = () => JSON.stringify({ reply: 'Done, volume at 40.', actions: [
    { do: 'volume', percent: 140 }, { do: 'deleteAll' }, { do: 'repeat', mode: 'forever' },
    { do: 'sleep', minutes: '30' }, { do: 'open', screen: 'equalizer' }, { do: 'queue', title: ' Tum Hi Ho ', artist: 'Arijit', next: true },
    { do: 'like' }] });
  aiCalls = [];
  await say('volume 40', {});
  assert.doesNotMatch(aiCalls[0].messages[0].content, /"do":"volume"/, 'older apps are never offered actions');
  aiCalls = [];
  const act = await say('volume 40 and sleep in 30', { actions: true });
  assert.match(aiCalls[0].messages[0].content, /"do":"volume"/, '62+ apps are');
  assert.deepEqual(act.body.actions, [{ do: 'volume', percent: 100 }, { do: 'sleep', minutes: 30 },
    { do: 'open', screen: 'equalizer' }, { do: 'queue', title: 'Tum Hi Ho', artist: 'Arijit', next: true }]);
  aiAnswer = () => JSON.stringify({ reply: '', actions: [{ do: 'pause' }] });
  const quiet = await say('shh');
  assert.equal(quiet.status, 200, 'an answer that only acts is a real answer');
  assert.equal(quiet.body.reply, 'Done. 👍');
  const { intentOf, systemPrompt, cleanActions, counter } = await import('./src/ai.js');
  // The ai_usage column name is allowlisted, never interpolated unchecked.
  assert.equal(counter('chats'), 'chats');
  assert.throws(() => counter('chats = chats + 999, tags'), /bad counter/);
  assert.deepEqual(intentOf('kuch romantic sunao'), { music: true, howTo: false });
  assert.deepEqual(intentOf('how do I start a jam'), { music: false, howTo: true });
  assert.deepEqual(intentOf('hi'), { music: false, howTo: false });
  assert.deepEqual(cleanActions([{ do: 'addToPlaylist', playlist: '' }, { do: 'shuffle', on: 'yes' }]), [{ do: 'shuffle', on: false }]);
  // A big library: "hi" now asks for far less than the old ~8k tokens.
  const big = { playlists: Object.fromEntries(Array.from({ length: 15 }, (_, p) =>
    ['List ' + p, Array.from({ length: 25 }, (_, i) => `Some Song Title ${i} - Arijit Singh, Pritam`)])),
    recent: Array.from({ length: 20 }, (_, i) => `Song ${i} - Artist`), memory: ['likes old songs'] };
  big.actions = true;
  const hi = systemPrompt(big, intentOf('hi'));
  const mix = systemPrompt(big, intentOf('play something romantic'));
  assert.ok(hi.length / 4 < 3000, `chat prompt ~${Math.round(hi.length / 4)} tokens`);
  assert.ok(mix.length / 4 < 4500, `mix prompt ~${Math.round(mix.length / 4)} tokens`);
  assert.ok(!hi.includes('Bottom bar: Home'), 'no guide for chat');
  console.log(`prompt sizes: chat ~${Math.round(hi.length / 4)}, mix ~${Math.round(mix.length / 4)} tokens`);
}

// 62: provider order. Plain chat → Groq's fast model first; a full model (429)
// → the other Groq model, then Workers AI, OpenRouter last.
{
  const { complete } = await import('./src/ai.js');
  const realFetch = globalThis.fetch;
  const seen = [];
  globalThis.fetch = async (url, init) => {
    const b = JSON.parse(init.body);
    seen.push(`${new URL(url).host} ${b.model}`);
    if (b.model === 'openai/gpt-oss-20b') return new Response('rate limited', { status: 429 });
    return Response.json({ choices: [{ message: { content: JSON.stringify({ reply: 'from ' + b.model }) } }] });
  };
  const e2 = { ...env, GROQ_KEY: 'k', OPENROUTER_KEY: 'k', GROQ_MODEL: 'openai/gpt-oss-120b', GROQ_FAST_MODEL: 'openai/gpt-oss-20b' };
  const r = await complete(e2, [{ role: 'user', content: 'hi' }], 100, () => true, { big: false });
  assert.equal(r.reply, 'from openai/gpt-oss-120b');
  assert.deepEqual(seen, ['api.groq.com openai/gpt-oss-20b', 'api.groq.com openai/gpt-oss-120b']);
  seen.length = 0;
  globalThis.fetch = async (url, init) => { seen.push(new URL(url).host); return new Response('x', { status: 500 }); };
  aiAnswer = () => JSON.stringify({ reply: 'from workers ai' });
  assert.equal((await complete(e2, [{ role: 'user', content: 'hi' }], 100)).reply, 'from workers ai', 'Workers AI before OpenRouter');
  assert.deepEqual(seen, ['api.groq.com', 'api.groq.com'], 'OpenRouter not needed');
  globalThis.fetch = realFetch;
}

// Mood tags: asked once, then shared from the cache; unknown songs stored empty.
aiCalls = [];
aiAnswer = () => JSON.stringify({ tags: { 0: ['sad', 'calm', 'weird'], 1: [] } });
const songs = [{ key: 'channa mereya|arijit singh', title: 'Channa Mereya', artist: 'Arijit Singh' },
  { key: 'unknown|nobody', title: 'Unknown', artist: 'Nobody' }];
const tg1 = await call('POST', '/ai/tags', { token: ft, body: { songs } });
assert.deepEqual(tg1.body.tags, { 'channa mereya|arijit singh': ['sad', 'calm'] });
const tg2 = await call('POST', '/ai/tags', { token: p1, body: { songs } });
assert.deepEqual(tg2.body.tags, tg1.body.tags, 'another user gets the cached tags');
assert.equal(aiCalls.length, 1, 'the AI was asked once');

// Reports reach the owner only; deleting the account removes its AI rows.
assert.equal((await call('POST', '/ai/report', { token: ft, body: { said: 'hi', reply: 'bad reply' } })).status, 200);
assert.equal((await call('GET', '/admin/reports', { token: ft })).status, 403, 'not the owner');
const reps = (await call('GET', '/admin/reports', { token: o.body.token })).body.reports;
assert.deepEqual([reps[0].reply, reps[0].email], ['bad reply', 'friend@x.com']);
// Report a problem: kept with version + device, 5 a day, owner only.
assert.equal((await call('POST', '/report', { token: ft, body: { text: '  ' } })).status, 400);
assert.equal((await call('POST', '/report', { token: ft, body: { text: 'songs skip', device: 'realme RMX1971 · Android 11' } })).status, 200);
for (let i = 0; i < 4; i++) await call('POST', '/report', { token: ft, body: { text: 'again ' + i } });
assert.equal((await call('POST', '/report', { token: ft, body: { text: 'sixth' } })).status, 429, 'problems capped per person');
assert.equal((await call('GET', '/admin/problems', { token: ft })).status, 403, 'not the owner');
const probs = (await call('GET', '/admin/problems', { token: o.body.token })).body.problems;
assert.deepEqual([probs.at(-1).text, probs.at(-1).device, probs.at(-1).email], ['songs skip', 'realme RMX1971 · Android 11', 'friend@x.com']);
await call('DELETE', '/me', { token: ft });
assert.equal(db.prepare("SELECT count(*) AS n FROM ai_usage WHERE user_id = 'f1'").get().n, 0);
assert.equal(db.prepare("SELECT count(*) AS n FROM problem_reports WHERE user_id = 'f1'").get().n, 0);
assert.equal(db.prepare("SELECT count(*) AS n FROM ai_reports WHERE user_id = 'f1'").get().n, 0);
assert.match((await call('GET', '/privacy')).body, /JARX AI \(Jarvix\)/);
// Remote control: GET /remote hands the socket to the account's object, with
// one id per sign-in and the phone's name.
const rem = { sub: 'r1', email: 'rem@x.com', name: 'Rem' };
const ra = (await signIn(rem, 'Phone A')).body.token, rb = (await signIn(rem, 'Phone B')).body.token;
await call('POST', '/admin/approve', { token: o.body.token, body: { id: 'r1' } });
assert.equal((await call('GET', '/remote', { token: ra })).status, 426, 'websocket only');
const toObject = [];
env.REMOTE = { idFromName: (n) => 'do:' + n,
  get: (id) => ({ fetch: async (r) => { toObject.push([id, new URL(r.url).searchParams]); return Response.json({ ok: true }); } }) };
const upgrade = async (token) => worker.fetch(new Request('https://jarx.test/remote',
  { headers: { authorization: 'Bearer ' + token, upgrade: 'websocket' } }), env);
await upgrade(ra); await upgrade(rb);
assert.deepEqual(toObject.map(([id, q]) => [id, q.get('name')]), [['do:r1', 'Phone A'], ['do:r1', 'Phone B']]);
assert.notEqual(toObject[0][1].get('id'), toObject[1][1].get('id'), 'each phone has its own id');
assert.equal((await call('GET', '/remote')).status, 401, 'signed out');

// The object: phones see each other's songs; a command reaches only its phone.
{
  const { Remote } = await import('./src/remote.js');
  const socks = [], store = new Map();
  const ctx = { acceptWebSocket: (ws, tags) => { ws.tags = tags; socks.push(ws); },
    getWebSockets: (tag) => socks.filter((w) => w.readyState === 1 && (!tag || w.tags.includes(tag))),
    storage: { get: async (k) => store.get(k), put: async (k, v) => { store.set(k, v); }, delete: async (k) => { store.delete(k); } } };
  const fakeWs = () => { let att; return { readyState: 1, got: [], send(m) { this.got.push(JSON.parse(m)); },
    close() { this.readyState = 3; }, serializeAttachment: (a) => { att = structuredClone(a); },
    deserializeAttachment: () => structuredClone(att) }; };
  const obj = new Remote(ctx), a = fakeWs(), b = fakeWs();
  await obj.join(a, 'ida', 'realme 5 Pro'); await obj.join(b, 'idb', 'CPH2641');
  assert.deepEqual(a.got[0], { t: 'hello', id: 'ida' });
  await obj.webSocketMessage(a, JSON.stringify({ t: 'state', state: {
    title: 'Kesariya', artist: 'Arijit', playing: true, pos: 102000, dur: 268000, vol: 70, junk: 'x'.repeat(50) } }));
  const list = b.got.at(-1);
  assert.equal(typeof list.now, 'number', 'the server clock comes with the list');
  const seen = list.devices.find((d) => d.id === 'ida');
  assert.equal(typeof seen.state.at, 'number');
  delete seen.state.at;
  assert.deepEqual(seen.state, { title: 'Kesariya', artist: 'Arijit', art: '', playing: true, pos: 102000, dur: 268000, vol: 70 });
  // Commands carry their arguments and who sent them.
  await obj.webSocketMessage(b, JSON.stringify({ t: 'cmd', to: 'ida', cmd: 'volume', vol: 45 }));
  assert.deepEqual(a.got.at(-1), { cmd: 'volume', vol: 45, t: 'cmd', from: 'CPH2641', fromId: 'idb' });
  const bCount = b.got.length;
  await obj.webSocketMessage(b, JSON.stringify({ t: 'cmd', to: 'ida', cmd: 'delete_everything' }));
  await obj.webSocketMessage(b, JSON.stringify({ t: 'cmd', to: 'idb', cmd: 'pause' }));
  await obj.webSocketMessage(b, 'not json');
  await obj.webSocketMessage(b, JSON.stringify({ t: 'cmd', to: 'ida', cmd: 'load', tracks: ['x'.repeat(300 * 1024)] }));
  assert.equal(a.got.at(-1).cmd, 'volume', 'unknown, self-sent and oversized commands are dropped');
  assert.equal(b.got.length, bCount);
  // A name sticks to the phone model, also after it reconnects.
  await obj.webSocketMessage(a, JSON.stringify({ t: 'rename', id: 'idb', name: "  Didi's phone " }));
  assert.equal(a.got.at(-1).devices.find((d) => d.id === 'idb').name, "Didi's phone");
  b.readyState = 3; obj.webSocketClose(b);
  assert.deepEqual(a.got.at(-1).devices.map((d) => d.id), ['ida'], 'a closed phone leaves the list');
  const b2 = fakeWs();
  await obj.join(b2, 'idb2', 'CPH2641');
  assert.equal(a.got.at(-1).devices.find((d) => d.id === 'idb2').name, "Didi's phone");
  await obj.webSocketMessage(a, JSON.stringify({ t: 'rename', id: 'idb2', name: '' }));
  assert.equal(a.got.at(-1).devices.find((d) => d.id === 'idb2').name, 'CPH2641', 'an empty name goes back to the model');
}
// Family link: the owner links Rem; Rem must Allow; then Rem's phones join
// the owner's room, see only their own phones and can't control the owner's.
{
  const ot = o.body.token;
  assert.equal((await call('POST', '/admin/family', { token: ra, body: { email: 'owner@x.com' } })).status, 403, 'owner only');
  assert.equal((await call('POST', '/admin/family', { token: ot, body: { email: 'nobody@x.com' } })).status, 404);
  assert.equal((await call('POST', '/admin/family', { token: ot, body: { email: 'REM@x.com' } })).status, 200);
  assert.deepEqual((await call('GET', '/family', { token: ra })).body, { status: 'pending', from: 'Owner' });
  toObject.length = 0;
  await upgrade(ra);
  assert.equal(toObject[0][0], 'do:r1', 'not linked until they Allow');
  assert.equal((await call('POST', '/family/allow', { token: ra })).body.ok, true);
  assert.equal((await call('GET', '/admin/family', { token: ot })).body.links[0].status, 'active');
  await upgrade(ra);
  assert.deepEqual([toObject[1][0], toObject[1][1].get('owner'), toObject[1][1].get('room'), toObject[1][1].get('who')],
    ['do:o1', 'r1', 'o1', 'Rem']);
  const { Remote } = await import('./src/remote.js');
  const socks = [];
  const ctx = { acceptWebSocket: (ws, tags) => { ws.tags = tags; socks.push(ws); },
    getWebSockets: (tag) => socks.filter((w) => w.readyState === 1 && (!tag || w.tags.includes(tag))),
    storage: { get: async () => undefined, put: async () => {}, delete: async () => {} } };
  const fakeWs = () => { let att; return { readyState: 1, got: [], send(m) { this.got.push(JSON.parse(m)); },
    close() { this.readyState = 3; }, serializeAttachment: (x) => { att = structuredClone(x); },
    deserializeAttachment: () => structuredClone(att) }; };
  const room = new Remote(ctx, env), mine = fakeWs(), mum = fakeWs();
  await room.join(mine, 'own', 'realme 5 Pro', 'o1', 'o1', 'Arnav');
  await room.join(mum, 'mum', 'Redmi', 'r1', 'o1');
  assert.deepEqual(mum.got.at(-1).devices.map((d) => d.id), ['mum'], 'a linked person sees only their own phones');
  const seen = mine.got.at(-1).devices;
  assert.deepEqual(seen.map((d) => [d.id, !!d.family]), [['own', false], ['mum', true]]);
  assert.equal('owner' in seen[0], false, 'account ids stay on the server');
  await room.webSocketMessage(mum, JSON.stringify({ t: 'cmd', to: 'own', cmd: 'pause' }));
  assert.notEqual(mine.got.at(-1).t, 'cmd', 'one way: they cannot control the owner');
  await room.webSocketMessage(mum, JSON.stringify({ t: 'rename', id: 'own', name: 'x' }));
  assert.equal(mine.got.at(-1).devices[0].name, 'realme 5 Pro', 'nor rename the owner\'s phones');
  await room.webSocketMessage(mine, JSON.stringify({ t: 'cmd', to: 'mum', cmd: 'play', family: false }));
  assert.deepEqual(mum.got.at(-1), { cmd: 'play', t: 'cmd', from: 'realme 5 Pro', fromId: 'own', family: true, who: 'Arnav' });
  // Unlink closes their phones in the owner's room at once.
  env.REMOTE.get = (id) => ({ fetch: async (r, init) => {
    const req = new Request(r, init);
    if (id === 'do:o1' && new URL(req.url).pathname === '/kick') return room.fetch(req);
    toObject.push([id, new URL(req.url).searchParams]);
    return Response.json({ ok: true }); } });
  await call('POST', '/family/unlink', { token: ra });
  assert.equal(mum.readyState, 3, 'unlinked: their socket is closed');
  // Even if the kick never arrived, the room checks the link first.
  mum.readyState = 1; const before = mum.got.length;
  await room.webSocketMessage(mine, JSON.stringify({ t: 'cmd', to: 'mum', cmd: 'pause' }));
  assert.equal(mum.got.filter((m) => m.t === 'cmd').length, mum.got.slice(0, before).filter((m) => m.t === 'cmd').length,
    'an ended link delivers nothing');
  mum.readyState = 3;
  const late = fakeWs();
  await room.join(late, 'mum2', 'Redmi', 'r1', 'o1');
  assert.equal(late.readyState, 3, 'joining after the link ended: closed');
  assert.deepEqual(mine.got.at(-1).devices.map((d) => d.id), ['own']);
  assert.deepEqual((await call('GET', '/family', { token: ra })).body, {});
  toObject.length = 0;
  await upgrade(ra);
  assert.equal(toObject[0][0], 'do:r1', 'unlinked: back to their own room');
}
// Jam: the link page and Android's app-links file are public; creating and
// joining need a sign-in.
{
  const page = await call('GET', '/j/k7q2px');
  assert.equal(page.status, 200);
  assert.match(page.body, /invited to a Jam/);
  assert.match(page.body, /intent:\/\/jam\/K7Q2PX/);
  assert.match((await call('GET', '/j/x')).body, /looks wrong/);
  const links = await call('GET', '/.well-known/assetlinks.json');
  assert.equal(links.body[0].target.package_name, 'com.jaiswal.jarx');
  assert.equal((await call('POST', '/jam')).status, 401, 'signed out');
  const inits = [];
  env.JAM = { idFromName: (n) => 'jam:' + n,
    get: (id) => ({ fetch: async (r) => { inits.push([id, r.url]); return new Response('ok'); } }) };
  const made = (await call('POST', '/jam', { token: ra })).body;
  assert.match(made.code, /^[A-Z2-9]{6}$/);
  assert.equal(made.link, 'https://jarx.test/j/' + made.code);
  assert.deepEqual(inits[0], ['jam:' + made.code, 'https://jam/init?host=r1&name=Rem']);
  assert.equal((await call('GET', '/jam/' + made.code, { token: ra })).status, 426, 'websocket only');
}

// The Jam room: the host lets people in; everyone follows one shared state.
{
  const { JamRoom } = await import('./src/jam.js');
  const socks = [], store = new Map();
  const ctx = { acceptWebSocket: (ws, tags) => { ws.tags = tags; socks.push(ws); },
    getWebSockets: (tag) => socks.filter((w) => w.readyState === 1 && (!tag || w.tags.includes(tag))),
    storage: { get: async (k) => store.get(k), put: async (k, v) => { store.set(k, v); },
      deleteAll: async () => store.clear() } };
  const fakeWs = () => { let att; return { readyState: 1, got: [], send(m) { this.got.push(JSON.parse(m)); },
    close() { this.readyState = 3; }, serializeAttachment: (a) => { att = structuredClone(a); },
    deserializeAttachment: () => structuredClone(att) }; };
  const room = new JamRoom(ctx);
  assert.equal((await room.fetch(new Request('https://jam/x?id=a'))).status, 404, 'no Jam yet');
  await room.fetch(new Request('https://jam/init?host=u1&name=Arnav', { method: 'POST' }));
  const host = fakeWs(), guest = fakeWs();
  await room.join(host, 'ida', 'u1', 'Arnav');
  assert.equal(host.got[0].t, 'hello');
  // Starting a Jam with the music paused keeps it paused.
  const t = (id) => ({ id, title: id });
  await room.webSocketMessage(host, JSON.stringify({ t: 'load', tracks: [t('a'), t('b'), t('c')], idx: 1, playing: false, pos: 5000 }));
  assert.deepEqual([host.got.at(-1).state.playing, host.got.at(-1).state.pos], [false, 5000]);
  // Didi waits at the door until the host lets her in.
  await room.join(guest, 'idb', 'u2', 'Didi');
  assert.deepEqual(guest.got[0], { t: 'waiting', id: 'idb', host: 'Arnav' });
  assert.deepEqual(host.got.at(-1), { t: 'request', id: 'idb', name: 'Didi' });
  await room.webSocketMessage(guest, JSON.stringify({ t: 'pause' }));
  assert.equal(guest.got.length, 1, 'waiting: no songs, no say');
  await room.webSocketMessage(guest, JSON.stringify({ t: 'approve', id: 'idb' }));
  assert.equal(guest.got.length, 1, 'only the host lets people in');
  await room.webSocketMessage(host, JSON.stringify({ t: 'approve', id: 'idb' }));
  const hello = guest.got.find((m) => m.t === 'hello');
  assert.equal(hello.admitted, true);
  assert.equal(hello.state.tracks[1].id, 'b', 'she gets the Jam as it is');
  assert.deepEqual(host.got.at(-1).members.map((m) => [m.name, m.host]), [['Arnav', true], ['Didi', false]]);
  // Anyone in can change it; the sender follows the room too.
  await room.webSocketMessage(guest, JSON.stringify({ t: 'load', tracks: [t('a'), t('b'), t('c')], idx: 2, title: 'Mix' }));
  let s = host.got.at(-1);
  assert.equal(s.did, 'load'); assert.equal(s.by, 'Didi');
  assert.deepEqual([s.state.idx, s.state.playing, s.state.pos, s.state.title], [2, true, 0, 'Mix']);
  assert.deepEqual(guest.got.at(-1).state, s.state);
  await room.webSocketMessage(host, JSON.stringify({ t: 'pause' }));
  assert.equal(guest.got.at(-1).state.playing, false);
  await room.webSocketMessage(host, JSON.stringify({ t: 'seek', pos: 90000 }));
  assert.equal(guest.got.at(-1).state.pos, 90000);
  await room.webSocketMessage(host, JSON.stringify({ t: 'prev' }));
  assert.deepEqual([guest.got.at(-1).state.idx, guest.got.at(-1).state.pos], [2, 0], 'previous after 3 s restarts the song');
  await room.webSocketMessage(host, JSON.stringify({ t: 'prev' }));
  assert.equal(guest.got.at(-1).state.idx, 1, 'previous at the start goes back a song');
  await room.webSocketMessage(guest, JSON.stringify({ t: 'playNext', tracks: [t('x')] }));
  const q = guest.got.at(-1).state.tracks;
  assert.deepEqual(q.map((x) => x.id), ['a', 'b', 'x', 'c']);
  assert.equal(q[2].by, 'Didi', 'the Jam Queue says who added it');
  // Queued songs play right after the current one, first in first out
  // (not at the end, after the suggestions).
  await room.webSocketMessage(host, JSON.stringify({ t: 'add', tracks: [t('z')] }));
  assert.deepEqual(host.got.at(-1).state.tracks.map((x) => x.id), ['a', 'b', 'z', 'x', 'c']);
  await room.webSocketMessage(guest, JSON.stringify({ t: 'add', tracks: [t('y')] }));
  assert.deepEqual(host.got.at(-1).state.tracks.map((x) => x.id), ['a', 'b', 'z', 'y', 'x', 'c']);
  // The queue changes without touching the song playing.
  await room.webSocketMessage(host, JSON.stringify({ t: 'queue', tracks: [t('b'), t('z'), t('x')], idx: 0 }));
  s = guest.got.at(-1).state;
  assert.deepEqual([s.tracks.map((x) => x.id), s.idx, s.playing], [['b', 'z', 'x'], 0, true]);
  const count = guest.got.length;
  await room.webSocketMessage(host, JSON.stringify({ t: 'queue', tracks: [t('z')], idx: 0 }));
  assert.equal(guest.got.length, count, 'a queue that drops the song playing is ignored');
  await room.webSocketMessage(guest, JSON.stringify({ t: 'next' }));
  assert.equal(host.got.at(-1).state.idx, 1);
  // Someone the host doesn't let in.
  const stranger = fakeWs();
  await room.join(stranger, 'idc', 'u3', 'Rahul');
  await room.webSocketMessage(host, JSON.stringify({ t: 'deny', id: 'idc' }));
  assert.deepEqual([stranger.got.at(-1).t, stranger.readyState], ['denied', 3]);
  // Didi comes back: let in before, not asked again.
  guest.readyState = 3; room.webSocketClose(guest);
  const again = fakeWs();
  await room.join(again, 'idb2', 'u2', 'Didi');
  assert.equal(again.got[0].t, 'hello');
  await room.webSocketMessage(again, JSON.stringify({ t: 'end' }));
  assert.equal(host.readyState, 1, 'only who started it ends the Jam');
  await room.webSocketMessage(again, JSON.stringify({ t: 'leave' }));
  assert.deepEqual(host.got.at(-1).members.map((m) => m.name), ['Arnav'], 'a guest leaves');
  await room.webSocketMessage(host, JSON.stringify({ t: 'end' }));
  assert.equal(host.got.at(-1).t, 'ended');
  assert.equal(host.readyState, 3);
  assert.equal(store.size, 0, 'an ended Jam is forgotten');
}
// 62: app switches (Rewind) and playback health.
{
  const owner = o.body.token;
  const newPhone = async (id) => {
    const tk = (await signIn({ sub: id, email: id + '@x.com', name: id }, 'Phone')).body.token;
    await call('POST', '/admin/approve', { token: owner, body: { id } });
    return tk;
  };
  const ft = await newPhone('h1'), p1 = await newPhone('h2');
  assert.deepEqual((await call('GET', '/flags', { token: ft })).body, { rewind: false, christmas: false, homeCardOrder: 'auto', rewindUntil: 'jan31' }, 'off by default');
  assert.equal((await call('POST', '/admin/flag', { token: ft, body: { name: 'rewind', value: 'everyone' } })).status, 403);
  assert.equal((await call('POST', '/admin/flag', { token: owner, body: { name: 'rewind', value: 'nope' } })).status, 400);
  await call('POST', '/admin/flag', { token: owner, body: { name: 'rewind', value: 'me' } });
  assert.deepEqual((await call('GET', '/flags', { token: owner })).body, { rewind: true, christmas: false, homeCardOrder: 'auto', rewindUntil: 'jan31' }, 'only me: the owner sees it');
  assert.deepEqual((await call('GET', '/flags', { token: ft })).body, { rewind: false, christmas: false, homeCardOrder: 'auto', rewindUntil: 'jan31' }, '...and nobody else');
  await call('POST', '/admin/flag', { token: owner, body: { name: 'rewind', value: 'everyone' } });
  assert.deepEqual((await call('GET', '/flags', { token: ft })).body, { rewind: true, christmas: false, homeCardOrder: 'auto', rewindUntil: 'jan31' });
  await call('POST', '/admin/flag', { token: owner, body: { name: 'christmas', value: 'everyone' } });
  assert.deepEqual((await call('GET', '/flags', { token: ft })).body, { rewind: true, christmas: true, homeCardOrder: 'auto', rewindUntil: 'jan31' }, 'christmas switch');
  assert.equal((await call('GET', '/admin/flags', { token: owner })).body.flags.rewind, 'everyone');
  await call('POST', '/admin/flag', { token: owner, body: { name: 'homeCardOrder', value: 'christmas' } });
  assert.equal((await call('GET', '/flags', { token: ft })).body.homeCardOrder, 'christmas', 'card order is sent as is');
  assert.equal((await call('POST', '/admin/flag', { token: owner, body: { name: 'homeCardOrder', value: 'me' } })).status, 400);
  await call('POST', '/admin/flag', { token: owner, body: { name: 'rewindUntil', value: 'feb28' } });
  assert.equal((await call('GET', '/flags', { token: ft })).body.rewindUntil, 'feb28', 'Rewind end day is sent as is');
  assert.equal((await call('POST', '/admin/flag', { token: owner, body: { name: 'rewindUntil', value: 'mar1' } })).status, 400);

  // Three phones, YouTube Music failing on all of them: one alarm.
  const hour = Math.floor(Date.now() / 3600_000) * 3600_000;
  const phones = [ft, p1, owner];
  for (const tk of phones) {
    const r = await call('POST', '/health', { token: tk, body: { hours: [{ hour, sources: [
      { source: 'ytmusic', version: '7', played: 2, failed: 3, kinds: { http403: 3, junk: 'x' } },
      { source: 'jiosaavn', version: '4', played: 9, failed: 0 },
      { source: '', played: 5 }] }] } });
    assert.equal(r.status, 200);
  }
  // Sent again: added up, not duplicated.
  await call('POST', '/health', { token: ft, body: { hours: [{ hour, sources: [{ source: 'jiosaavn', version: '4', played: 1 }] }] } });
  assert.equal(db.prepare("SELECT played FROM play_health WHERE user_id = 'h1' AND source = 'jiosaavn'").get().played, 10);
  assert.equal((await call('POST', '/health', { token: ft, body: { nope: 1 } })).status, 400);
  const hl = await call('GET', '/admin/health', { token: owner });
  const yt = hl.body.day.find((r) => r.source === 'ytmusic');
  assert.deepEqual([yt.played, yt.failed, yt.phones, yt.failingPhones], [6, 9, 3, 3]);
  assert.deepEqual(hl.body.why.ytmusic, { http403: 9 }, 'error kinds, junk dropped');
  assert.equal((await call('GET', '/admin/health', { token: ft })).status, 403);
  // Health by phone: whose phone, which phone, what went wrong.
  const mine = hl.body.byPhone.find((p) => p.user === 'h1' && p.source === 'ytmusic');
  assert.deepEqual([mine.device, mine.played, mine.failed, mine.why.http403], ['Phone', 2, 3, 3]);
  assert.equal(mine.email, 'h1@x.com');

  // "Chosen people": only the ticked accounts (and the owner) get the switch.
  assert.equal((await call('POST', '/admin/flag', { token: owner, body: { name: 'christmas', value: 'chosen' } })).status, 400, 'chosen needs a list');
  await call('POST', '/admin/flag', { token: owner, body: { name: 'christmas', value: 'chosen', users: ['h2', 'nobody', 7] } });
  assert.equal((await call('GET', '/flags', { token: p1 })).body.christmas, true, 'ticked');
  assert.equal((await call('GET', '/flags', { token: ft })).body.christmas, false, 'not ticked');
  assert.equal((await call('GET', '/flags', { token: owner })).body.christmas, true, 'the owner sees it');
  assert.deepEqual((await call('GET', '/admin/flags', { token: owner })).body.users.christmas, ['h2'], 'only real accounts kept');
  await call('POST', '/admin/flag', { token: owner, body: { name: 'christmas', value: 'everyone' } });

  // Messages from the owner: delivered once, then seen.
  assert.equal((await call('POST', '/admin/message', { token: ft, body: { id: 'h2', text: 'hi' } })).status, 403);
  assert.equal((await call('POST', '/admin/message', { token: owner, body: { id: 'h2', text: '   ' } })).status, 400);
  assert.equal((await call('POST', '/admin/message', { token: owner, body: { id: 'ghost', text: 'hi' } })).status, 404);
  await call('POST', '/admin/message', { token: owner, body: { id: 'h2', text: 'Hello from boss ' + 'x'.repeat(600) } });
  const inboxMsgs = (await call('GET', '/inbox', { token: p1 })).body.messages;
  assert.equal(inboxMsgs.length, 1);
  assert.equal(inboxMsgs[0].text.length, 500, 'cut to 500 characters');
  assert.equal((await call('GET', '/inbox', { token: p1 })).body.messages.length, 0, 'delivered only once');
  assert.equal((await call('GET', '/inbox', { token: ft })).body.messages.length, 0, 'not to anyone else');
  await call('POST', '/inbox/seen', { token: ft, body: { ids: [inboxMsgs[0].id] } }); // someone else's: ignored
  let msg = (await call('GET', '/admin/messages', { token: owner })).body.messages[0];
  assert.ok(msg.delivered_at && !msg.seen_at);
  await call('POST', '/inbox/seen', { token: p1, body: { ids: [inboxMsgs[0].id] } });
  msg = (await call('GET', '/admin/messages', { token: owner })).body.messages[0];
  assert.ok(msg.seen_at, 'seen');
  assert.equal(msg.email, 'h2@x.com');

  // Banned/waiting: the date it happened is kept (the admin page hides them from All after 3 days).
  await call('POST', '/admin/ban', { token: owner, body: { id: 'h1', reason: 'test' } });
  assert.ok(db.prepare("SELECT status_at FROM users WHERE id = 'h1'").get().status_at > Date.now() - 60_000);
  await call('POST', '/admin/unban', { token: owner, body: { id: 'h1' } });

  const sent = [];
  const realFetch = globalThis.fetch;
  globalThis.fetch = async (url, init) => { sent.push([String(url), JSON.parse(init.body)]); return Response.json({ ok: true }); };
  env.TELEGRAM_BOT_TOKEN = 'T'; env.TELEGRAM_CHAT_ID = '42';
  const health = await import('./src/health.js');
  const bad = await health.hourly(env);
  assert.deepEqual(bad.map((r) => r.source), ['ytmusic'], 'only the failing source');
  assert.equal(sent.length, 1);
  assert.match(sent[0][0], /api\.telegram\.org\/botT\/sendMessage/);
  assert.equal(sent[0][1].chat_id, '42');
  assert.match(sent[0][1].text, /ytmusic .*60%.*3 phones/s);
  await health.hourly(env);
  assert.equal(sent.length, 1, 'no repeat alarm within 6 hours');
  assert.equal((await call('POST', '/admin/test-alert', { token: owner })).status, 200);
  assert.equal(sent.length, 2);
  // Two phones only: no alarm.
  assert.deepEqual(health.alarming([{ source: 's', played: 0, failed: 20, failingPhones: 2 }]), []);
  globalThis.fetch = realFetch;
  delete env.TELEGRAM_BOT_TOKEN; delete env.TELEGRAM_CHAT_ID;
  assert.match((await call('GET', '/privacy')).body, /Playback health/);

  // Song gifts: wrap, open with the link, limits, cleanup, page.
  const song = { id: 'ytmusic:abc', title: 'Kesariya', artists: [{ id: 'a', name: 'Arijit Singh' }] };
  assert.equal((await call('POST', '/gift', { body: { track: song } })).status, 401, 'signed out');
  assert.equal((await call('POST', '/gift', { token: ft, body: { track: { title: 'x' } } })).status, 400);
  const g = await call('POST', '/gift', { token: ft, body: { track: song, note: 'Merry Christmas! '.repeat(20) } });
  assert.equal(g.status, 200);
  assert.match(g.body.link, /^https:\/\/jarx\.test\/g\/[A-Za-z0-9]{10}$/);
  const got = await call('GET', '/gift/' + g.body.id, { token: p1 });
  assert.equal(got.body.track.title, 'Kesariya');
  assert.equal(got.body.from, 'h1', 'first name of the sender');
  assert.ok(got.body.note.length <= 140, 'note clipped');
  assert.equal((await call('GET', '/gift/' + g.body.id)).status, 401, 'opening needs JARX');
  assert.equal((await call('GET', '/gift/nope')).status, 401);
  assert.equal((await call('GET', '/gift/AAAAAAAAAA', { token: p1 })).status, 404);
  const page = await call('GET', '/g/' + g.body.id);
  assert.match(page.body, /Unwrap in JARX/);
  assert.match(page.body, new RegExp('intent://gift/' + g.body.id));
  for (let i = 0; i < 19; i++) await call('POST', '/gift', { token: ft, body: { track: song } });
  assert.equal((await call('POST', '/gift', { token: ft, body: { track: song } })).status, 429, '20 a day');
  await env.DB.prepare('UPDATE gifts SET created = ?').bind(Date.now() - 61 * 86400000).run();
  await (await import('./src/gifts.js')).cleanup(env);
  assert.equal((await call('GET', '/gift/' + g.body.id, { token: p1 })).status, 404, 'gone after 60 days');
  assert.match((await call('GET', '/privacy')).body, /Song gifts/);
}
// The admin page's inline script must parse, or the whole console freezes.
assert.ok(adminPage(env, '').includes('[hidden]{display:none!important}'), 'signed-out console must stay hidden');
for (const m of adminPage(env, '').matchAll(/<script(?![^>]*src)[^>]*>([\s\S]*?)<\/script>/g)) new Function(m[1]);

console.log('all server checks passed');
