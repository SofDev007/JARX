// The owner's console (/admin): sign in with Google, then pages for Users,
// Switches, Health, Problems, Jarvix replies and Messages. Design (14 Dec
// 2026, ui-ux-pro-max): dark OLED dashboard, dense, Fira Sans + Fira Code
// numbers, JARX orange #FF7A29 accent, SVG icons, hash links per page.
// Everything people wrote is put on the page with textContent (never HTML).

export const KIND_WORDS = {
  http403: 'YouTube said no (blocked, code 403)',
  http429: 'Too many requests: YouTube asked us to slow down',
  timeout: 'Took too long to start',
  bot_check: 'Asked to prove it is not a robot',
  unavailable: 'Song not available (removed or not in this country)',
  no_stream: 'No playable version found',
  plugin_off: 'The plugin was turned off',
  stream_broke: 'Stopped in the middle of the song',
  other: 'Something else went wrong',
};

export function adminPage(env, adminDevice) {
  return `<!doctype html><html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>JARX Console</title>
<link rel="icon" type="image/png" href="/favicon.png">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Fira+Code:wght@500;600&family=Fira+Sans:wght@400;500;600;700&display=swap">
<script src="https://accounts.google.com/gsi/client" async></script>
<style>
:root{
  --bg:#0b0a10;--surface:#15131c;--surface2:#1d1a26;--surface3:#25212f;--border:#2c2838;
  --text:#f3f1f7;--muted:#a7a1b6;--faint:#7d778c;
  --accent:#ff7a29;--accent-soft:rgba(255,122,41,.14);--on-accent:#1a0b02;
  --ok:#34d399;--ok-soft:rgba(52,211,153,.13);--warn:#fbbf24;--warn-soft:rgba(251,191,36,.13);
  --bad:#f87171;--bad-soft:rgba(248,113,113,.13);--info:#60a5fa;--info-soft:rgba(96,165,250,.13);
  --r:14px;--r-sm:10px;--ease:cubic-bezier(.2,.8,.2,1);
}
*{box-sizing:border-box}
html,body{margin:0;background:var(--bg);color:var(--text);font:15px/1.55 "Fira Sans",system-ui,sans-serif}
.num,.stat b,.badge{font-family:"Fira Code",ui-monospace,monospace;font-variant-numeric:tabular-nums}
button,input,textarea,select{font:inherit;color:inherit}
button{display:inline-flex;align-items:center;justify-content:center;gap:6px;cursor:pointer;border:0;border-radius:var(--r-sm);padding:9px 14px;font-weight:600;min-height:40px;
  transition:background .18s var(--ease),border-color .18s var(--ease),transform .12s var(--ease)}
button:active{transform:scale(.97)}
button:disabled{opacity:.5;cursor:not-allowed}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
svg.i{width:18px;height:18px;stroke:currentColor;fill:none;stroke-width:2;stroke-linecap:round;stroke-linejoin:round;flex:none}
.btn{background:var(--accent);color:var(--on-accent)}.btn:hover{background:#ff8f4d}
.btn-ghost{background:transparent;border:1px solid var(--border);color:var(--text)}.btn-ghost:hover{border-color:var(--accent);background:var(--accent-soft)}
.btn-ok{background:var(--ok);color:#03261a}.btn-bad{background:transparent;border:1px solid var(--bad);color:var(--bad)}
.btn-bad:hover{background:var(--bad-soft)}
.btn-sm{min-height:34px;padding:6px 12px;font-size:13.5px}
.row{display:flex;align-items:center;gap:10px}.sp{flex:1}
.muted{color:var(--muted)}.faint{color:var(--faint)}
/* shell */
[hidden]{display:none!important}
.shell{display:grid;grid-template-columns:240px 1fr;min-height:100vh}
aside{position:sticky;top:0;height:100vh;border-right:1px solid var(--border);background:var(--surface);padding:18px 12px;display:flex;flex-direction:column;gap:4px}
.brand{display:flex;align-items:center;gap:10px;padding:4px 10px 18px}
.brand img{width:34px;height:34px;border-radius:10px}
.brand b{font-size:17px}.brand span{color:var(--accent)}
nav a{display:flex;align-items:center;gap:12px;padding:10px 12px;border-radius:var(--r-sm);color:var(--muted);text-decoration:none;font-weight:500;min-height:42px;transition:background .18s var(--ease),color .18s var(--ease)}
nav a:hover{background:var(--surface2);color:var(--text)}
nav a.on{background:var(--accent-soft);color:var(--accent)}
nav a .count{margin-left:auto;white-space:nowrap;font-size:12px;background:var(--surface3);color:var(--text);border-radius:20px;padding:1px 8px}
nav a.on .count{background:var(--accent);color:var(--on-accent)}
.me{margin-top:auto;display:flex;align-items:center;gap:10px;padding:10px;border-top:1px solid var(--border)}
.me img{width:32px;height:32px;border-radius:50%}
.me .n{font-size:13.5px;line-height:1.3;min-width:0;flex:1;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
main{padding:28px 32px 80px;max-width:1180px;width:100%}
header.page{display:flex;align-items:flex-end;gap:12px;margin-bottom:20px;flex-wrap:wrap}
header.page h1{margin:0;font-size:24px;font-weight:700;letter-spacing:-.01em}
header.page p{margin:2px 0 0;color:var(--muted)}
/* cards */
.card{background:var(--surface);border:1px solid var(--border);border-radius:var(--r);padding:16px 18px;margin-bottom:12px}
.stats{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:12px;margin-bottom:20px}
.stat{background:var(--surface);border:1px solid var(--border);border-radius:var(--r);padding:14px 16px}
.stat b{display:block;font-size:26px;line-height:1.15}.stat span{color:var(--muted);font-size:13px}
.stat.accent b{color:var(--accent)}.stat.warn b{color:var(--warn)}.stat.bad b{color:var(--bad)}.stat.info b{color:var(--info)}
.toolbar{display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin-bottom:14px}
.search{flex:1;min-width:220px;display:flex;align-items:center;gap:8px;background:var(--surface);border:1px solid var(--border);border-radius:var(--r-sm);padding:0 12px;min-height:42px;color:var(--muted)}
.search:focus-within{border-color:var(--accent)}
.search input{flex:1;background:transparent;border:0;outline:0;color:var(--text);min-height:40px}
.seg{display:inline-flex;background:var(--surface);border:1px solid var(--border);border-radius:var(--r-sm);padding:3px;gap:2px;flex-wrap:wrap}
.seg button{background:transparent;color:var(--muted);min-height:34px;padding:6px 12px;font-weight:500}
.seg button:hover{color:var(--text)}
.seg button.on{background:var(--accent);color:var(--on-accent);font-weight:600}
.seg button .badge{margin-left:6px;font-size:11.5px;opacity:.85}
.note{display:flex;gap:8px;align-items:flex-start;color:var(--muted);font-size:13.5px;margin:-4px 0 14px}
/* people */
.av{width:42px;height:42px;border-radius:50%;flex:none;overflow:hidden;display:grid;place-items:center;font-weight:700;color:var(--on-accent);background:linear-gradient(135deg,#ffb27d,var(--accent))}
.av img{width:100%;height:100%;object-fit:cover}.av.sm{width:30px;height:30px;font-size:13px}
.who{min-width:0;flex:1}.who .n{font-weight:600;display:flex;align-items:center;gap:8px;flex-wrap:wrap}
.who .e{color:var(--muted);font-size:13.5px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.pill{display:inline-flex;align-items:center;gap:5px;font-size:12px;font-weight:600;padding:2px 9px;border-radius:20px;white-space:nowrap}
.pill.ok{background:var(--ok-soft);color:var(--ok)}.pill.warn{background:var(--warn-soft);color:var(--warn)}
.pill.bad{background:var(--bad-soft);color:var(--bad)}.pill.info{background:var(--info-soft);color:var(--info)}
.pill.accent{background:var(--accent-soft);color:var(--accent)}.pill svg.i{width:13px;height:13px}
.user{padding:0;overflow:hidden}
.user .top{display:flex;align-items:center;gap:14px;padding:14px 16px;flex-wrap:wrap}
.meta{display:flex;gap:18px;color:var(--muted);font-size:13px}.meta b{color:var(--text);font-weight:500}
.acts{display:flex;gap:8px;flex-wrap:wrap}
.phones{display:none;border-top:1px solid var(--border);background:var(--surface2);padding:6px 16px 12px}
.user.open .phones{display:block}
.phone{display:grid;grid-template-columns:1.5fr 1fr 1fr 1fr auto;gap:12px;align-items:center;padding:10px 0;border-bottom:1px dashed var(--border);font-size:13.5px}
.phone:last-child{border-bottom:0}.phone small{display:block;color:var(--faint);font-size:12px}
.chev{transition:transform .2s var(--ease)}.user.open .chev{transform:rotate(180deg)}
/* health */
.verdict{display:flex;align-items:center;gap:10px;flex-wrap:wrap}
.verdict h3{margin:0;font-size:17px}
.sum{margin:8px 0 4px;color:var(--text)}
.bars{display:flex;align-items:flex-end;gap:3px;height:46px;margin:10px 0 4px}
.bars i{display:block;flex:1;max-width:10px;border-radius:3px;background:var(--ok);opacity:.85}
.bars i.bad{background:var(--bad)}.bars i.none{background:var(--surface3)}
.legend{display:flex;gap:14px;font-size:12.5px;color:var(--faint)}
.legend span::before{content:"";display:inline-block;width:9px;height:9px;border-radius:2px;margin-right:6px;vertical-align:-1px;background:var(--ok)}
.legend span.b::before{background:var(--bad)}
table{width:100%;border-collapse:collapse;font-size:13.5px;margin-top:10px}
th{text-align:left;font-weight:600;color:var(--faint);font-size:12px;text-transform:uppercase;letter-spacing:.05em;padding:8px 10px;border-bottom:1px solid var(--border)}
td{padding:10px;border-bottom:1px solid var(--border);vertical-align:top}
tr:last-child td{border-bottom:0}
.why{margin:0;padding:0;list-style:none}.why li{color:var(--muted)}.why li b{color:var(--text);font-weight:500}
details.more summary{cursor:pointer;color:var(--accent);font-weight:600;margin-top:8px;min-height:34px;display:flex;align-items:center;gap:6px;list-style:none}
details.more summary::-webkit-details-marker{display:none}
/* reports + messages */
.item{display:flex;gap:14px}
.item .body{flex:1;min-width:0}
.item .h{display:flex;gap:8px;align-items:center;flex-wrap:wrap;margin-bottom:6px}
.quote{border-left:3px solid var(--accent);padding:4px 0 4px 12px;margin:6px 0;white-space:pre-wrap;word-break:break-word}
.said{color:var(--muted);white-space:pre-wrap;word-break:break-word}
.tags{display:flex;gap:6px;flex-wrap:wrap;margin-top:6px}
.empty{display:flex;flex-direction:column;align-items:center;gap:8px;padding:40px 10px;color:var(--muted);text-align:center}
.empty svg.i{width:30px;height:30px;color:var(--faint)}
/* switches */
.sw .acts{margin-top:12px}
.chosen{margin-top:10px;display:flex;gap:6px;flex-wrap:wrap;align-items:center}
/* compose + dialogs */
label.f{display:block;font-weight:600;font-size:13.5px;margin-bottom:6px}
textarea,.input{width:100%;background:var(--surface2);border:1px solid var(--border);border-radius:var(--r-sm);padding:10px 12px;color:var(--text);outline:0}
textarea{min-height:120px;resize:vertical;line-height:1.5}
textarea:focus,.input:focus{border-color:var(--accent)}
.counter{font-size:12.5px;color:var(--faint);text-align:right;margin-top:4px}
.counter.over{color:var(--bad)}
dialog{border:1px solid var(--border);background:var(--surface);color:var(--text);border-radius:18px;padding:0;width:min(520px,94vw);max-height:86vh}
dialog::backdrop{background:rgba(5,4,8,.72);backdrop-filter:blur(3px)}
dialog[open]{animation:pop .22s var(--ease)}
@keyframes pop{from{opacity:0;transform:translateY(10px) scale(.98)}}
.dh{display:flex;align-items:center;gap:10px;padding:16px 18px;border-bottom:1px solid var(--border)}
.dh h2{margin:0;font-size:17px;flex:1}
.db{padding:16px 18px;overflow:auto;max-height:56vh}
.df{display:flex;gap:10px;justify-content:flex-end;padding:14px 18px;border-top:1px solid var(--border)}
.pick{display:flex;align-items:center;gap:12px;padding:8px 6px;border-radius:var(--r-sm);cursor:pointer;min-height:48px}
.pick:hover{background:var(--surface2)}
.pick input{width:18px;height:18px;accent-color:var(--accent)}
.preview{border:1px solid var(--warn);border-radius:var(--r);padding:12px 14px;background:rgba(251,191,36,.06);margin-top:12px}
.preview .t{color:var(--warn);font-weight:700;font-size:13.5px;display:flex;gap:6px;align-items:center}
/* sign-in + toast */
.signin{max-width:400px;margin:14vh auto;text-align:center;background:var(--surface);border:1px solid var(--border);border-radius:22px;padding:36px 28px}
.signin img{width:64px;height:64px;border-radius:16px}.signin h2{margin:14px 0 4px}.signin p{color:var(--muted);margin:0 0 22px}
.g_id_signin{display:flex;justify-content:center}
.toast{position:fixed;left:50%;bottom:24px;transform:translate(-50%,20px);opacity:0;background:var(--surface3);border:1px solid var(--accent);padding:10px 18px;border-radius:12px;transition:.22s var(--ease);z-index:20;pointer-events:none}
.toast.show{opacity:1;transform:translate(-50%,0)}
.skeleton{height:64px;border-radius:var(--r);margin-bottom:12px;background:linear-gradient(90deg,var(--surface) 0,var(--surface2) 50%,var(--surface) 100%);background-size:200% 100%;animation:sk 1.2s infinite}
@keyframes sk{to{background-position:-200% 0}}
/* small screens: tabs across the top */
@media (max-width:900px){
  .shell{grid-template-columns:1fr}
  aside{position:sticky;height:auto;flex-direction:row;align-items:center;padding:8px 10px;overflow-x:auto;z-index:5;border-right:0;border-bottom:1px solid var(--border)}
  .brand{padding:0 8px 0 2px}.brand b{display:none}
  nav{display:flex;gap:4px}nav a{white-space:nowrap;padding:8px 10px}
  .me{display:none}main{padding:18px 14px 70px}
  .meta{display:none}.phone{grid-template-columns:1fr auto}.phone .c{display:none}
  .hide-sm{display:none}
}
@media (prefers-reduced-motion:reduce){*{animation:none!important;transition:none!important}}
</style></head><body>
<svg width="0" height="0" style="position:absolute" aria-hidden="true">
  <symbol id="i-users" viewBox="0 0 24 24"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2"/><circle cx="9" cy="7" r="4"/><path d="M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/></symbol>
  <symbol id="i-toggle" viewBox="0 0 24 24"><rect x="1" y="5" width="22" height="14" rx="7"/><circle cx="16" cy="12" r="3"/></symbol>
  <symbol id="i-pulse" viewBox="0 0 24 24"><path d="M22 12h-4l-3 9L9 3l-3 9H2"/></symbol>
  <symbol id="i-alert" viewBox="0 0 24 24"><path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/></symbol>
  <symbol id="i-bot" viewBox="0 0 24 24"><rect x="3" y="11" width="18" height="10" rx="2"/><circle cx="12" cy="5" r="2"/><path d="M12 7v4M8 16h.01M16 16h.01"/></symbol>
  <symbol id="i-mail" viewBox="0 0 24 24"><path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z"/></symbol>
  <symbol id="i-search" viewBox="0 0 24 24"><circle cx="11" cy="11" r="8"/><path d="m21 21-4.3-4.3"/></symbol>
  <symbol id="i-refresh" viewBox="0 0 24 24"><path d="M21 12a9 9 0 1 1-3-6.7L21 8"/><path d="M21 3v5h-5"/></symbol>
  <symbol id="i-down" viewBox="0 0 24 24"><path d="m6 9 6 6 6-6"/></symbol>
  <symbol id="i-check" viewBox="0 0 24 24"><path d="M20 6 9 17l-5-5"/></symbol>
  <symbol id="i-x" viewBox="0 0 24 24"><path d="M18 6 6 18M6 6l12 12"/></symbol>
  <symbol id="i-send" viewBox="0 0 24 24"><path d="m22 2-7 20-4-9-9-4z"/><path d="M22 2 11 13"/></symbol>
  <symbol id="i-phone" viewBox="0 0 24 24"><rect x="5" y="2" width="14" height="20" rx="2"/><path d="M12 18h.01"/></symbol>
  <symbol id="i-info" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><path d="M12 16v-4M12 8h.01"/></symbol>
  <symbol id="i-bell" viewBox="0 0 24 24"><path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"/></symbol>
  <symbol id="i-eye" viewBox="0 0 24 24"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></symbol>
  <symbol id="i-clock" viewBox="0 0 24 24"><circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/></symbol>
</svg>
<div id="g_id_onload" data-client_id="${env.GOOGLE_CLIENT_ID}" data-callback="signedIn" data-auto_select="true"></div>
<div class="signin" id="signin" hidden>
  <img src="/favicon.png" alt="JARX">
  <h2>Owner sign-in</h2>
  <p id="msg">Sign in with the JARX owner's Google account.</p>
  <div class="g_id_signin" data-theme="filled_black" data-shape="pill"></div>
</div>
<div class="shell" id="app" hidden>
  <aside>
    <div class="brand"><img src="/favicon.png" alt=""><b><span>JARX</span> Console</b></div>
    <nav id="nav" aria-label="Pages"></nav>
    <div class="me"><img id="meImg" alt="" referrerpolicy="no-referrer"><div class="n" id="meName"></div>
      <button class="btn-ghost btn-sm" id="out">Sign out</button></div>
  </aside>
  <main id="main" tabindex="-1"></main>
</div>
<dialog id="dlg" aria-labelledby="dlgTitle"></dialog>
<div class="toast" id="toast" role="status" aria-live="polite"></div>
<script>
var ADMIN_DEVICE = '${adminDevice}';
var KIND_WORDS = ${JSON.stringify(KIND_WORDS)};
var SOURCES = { ytmusic: 'YouTube Music', ytvideo: 'YouTube Video', jiosaavn: 'JioSaavn', audius: 'Audius', jamendo: 'Jamendo' };
var THREE_DAYS = 3 * 86400000, MESSAGE_MAX = 500;
var PAGES = [
  ['users', 'Users', 'i-users'], ['switches', 'Switches', 'i-toggle'], ['health', 'Health', 'i-pulse'],
  ['problems', 'Problems', 'i-alert'], ['jarvix', 'Jarvix replies', 'i-bot'], ['messages', 'Messages', 'i-mail'], ['family', 'Family', 'i-users']];
var token = sessionStorage.getItem('jarxAdmin');
var S = { users: null, problems: [], reports: [], messages: [], family: [], flags: null, health: null, filter: 'all', q: '', open: {} };

function $(id) { return document.getElementById(id); }
function el(tag, cls, text) { var e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; }
function icon(name, cls) {
  var s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); s.setAttribute('class', 'i' + (cls ? ' ' + cls : ''));
  s.setAttribute('aria-hidden', 'true');
  var u = document.createElementNS('http://www.w3.org/2000/svg', 'use'); u.setAttribute('href', '#' + name); s.append(u); return s;
}
function btn(cls, label, ico, onclick) { var b = el('button', cls); if (ico) b.append(icon(ico)); b.append(document.createTextNode(label)); b.onclick = onclick; return b; }
function pill(cls, text, ico) { var p = el('span', 'pill ' + cls); if (ico) p.append(icon(ico)); p.append(document.createTextNode(text)); return p; }
function toast(t) { var x = $('toast'); x.textContent = t; x.classList.add('show'); clearTimeout(x._t); x._t = setTimeout(function () { x.classList.remove('show'); }, 2600); }
function ago(ms) {
  if (!ms) return 'never';
  var s = (Date.now() - ms) / 1000;
  if (s < 60) return 'just now'; if (s < 3600) return Math.floor(s / 60) + ' min ago';
  if (s < 86400) return Math.floor(s / 3600) + ' h ago'; if (s < 86400 * 30) return Math.floor(s / 86400) + ' d ago';
  return new Date(ms).toLocaleDateString();
}
function date(ms) { return ms ? new Date(ms).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
function avatar(p, small) {
  var a = el('div', 'av' + (small ? ' sm' : ''));
  if (p && p.photo) { var im = new Image(); im.referrerPolicy = 'no-referrer'; im.alt = ''; im.src = p.photo; a.append(im); }
  else a.textContent = ((p && (p.name || p.email)) || '?')[0].toUpperCase();
  return a;
}
function empty(ico, text) { var e = el('div', 'empty'); e.append(icon(ico), el('div', '', text)); return e; }
function sourceName(s) { return SOURCES[s] || s; }
async function api(method, path, body) {
  var r = await fetch(path, { method: method, body: body && JSON.stringify(body),
    headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' } });
  var j = await r.json();
  if (!r.ok) throw new Error(j.error || r.status);
  return j;
}
async function act(path, body, done) {
  try { await api('POST', path, body); toast(done); await loadAll(); } catch (e) { toast('Failed: ' + e.message); }
}

// ---- sign-in ----
function showSignIn(text) { $('app').hidden = true; $('signin').hidden = false; if (text) $('msg').textContent = text; }
async function signedIn(resp) {
  var r = await fetch('/auth/google', { method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ idToken: resp.credential, device: ADMIN_DEVICE }) });
  var j = await r.json();
  if (!r.ok) return showSignIn('Sign-in failed: ' + j.error);
  if (!j.user.admin) return showSignIn('This Google account is not the JARX owner.');
  token = j.token; sessionStorage.setItem('jarxAdmin', token); sessionStorage.setItem('jarxAdminMe', JSON.stringify(j.user));
  start();
}
$('out').onclick = async function () {
  try { await api('POST', '/signout'); } catch (e) {}
  sessionStorage.clear(); token = null;
  if (window.google) google.accounts.id.disableAutoSelect();
  showSignIn('Signed out.');
};

// ---- data ----
async function loadAll() {
  var res = await Promise.all([
    api('GET', '/admin/users'),
    api('GET', '/admin/flags').catch(function () { return null; }),
    api('GET', '/admin/health').catch(function () { return null; }),
    api('GET', '/admin/problems').catch(function () { return { problems: [] }; }),
    api('GET', '/admin/reports').catch(function () { return { reports: [] }; }),
    api('GET', '/admin/messages').catch(function () { return { messages: [] }; }),
    api('GET', '/admin/family').catch(function () { return { links: [] }; })]);
  S.users = res[0]; S.flags = res[1]; S.health = res[2];
  S.problems = res[3].problems; S.reports = res[4].reports; S.messages = res[5].messages; S.family = res[6].links;
  renderNav(); render();
}
async function start() {
  if (!token) return showSignIn();
  $('signin').hidden = true; $('app').hidden = false;
  $('main').textContent = ''; for (var i = 0; i < 4; i++) $('main').append(el('div', 'skeleton'));
  try { await loadAll(); }
  catch (e) {
    sessionStorage.removeItem('jarxAdmin'); token = null;
    return showSignIn(e.message === 'not_admin' ? 'This Google account is not the JARX owner.' : 'Please sign in again.');
  }
  var me = JSON.parse(sessionStorage.getItem('jarxAdminMe') || '{}');
  $('meName').textContent = me.name || me.email || 'Owner';
  if (me.photo) $('meImg').src = me.photo; else $('meImg').hidden = true;
}
function page() { var h = location.hash.slice(1); return PAGES.some(function (p) { return p[0] === h; }) ? h : 'users'; }
window.onhashchange = function () { renderNav(); render(); $('main').focus({ preventScroll: true }); window.scrollTo(0, 0); };

function counts() {
  var s = S.users ? S.users.stats : {};
  var bad = S.health ? S.health.day.filter(function (r) { return verdict(r).cls === 'bad'; }).length : 0;
  return { users: s.pending ? s.pending + ' waiting' : '', health: bad ? bad + ' broken' : '',
    problems: S.problems.length || '', jarvix: S.reports.length || '' };
}
function renderNav() {
  var nav = $('nav'), cur = page(), c = counts(); nav.textContent = '';
  PAGES.forEach(function (p) {
    var a = el('a'); a.href = '#' + p[0]; if (p[0] === cur) { a.className = 'on'; a.setAttribute('aria-current', 'page'); }
    a.append(icon(p[2]), document.createTextNode(p[1]));
    if (c[p[0]]) a.append(el('span', 'count num', String(c[p[0]])));
    nav.append(a);
  });
}
function head(title, sub, right) {
  var h = el('header', 'page'), t = el('div'); t.append(el('h1', '', title)); if (sub) t.append(el('p', '', sub));
  h.append(t, el('div', 'sp'));
  h.append(btn('btn-ghost btn-sm', 'Refresh', 'i-refresh', function () { loadAll().then(function () { toast('Up to date'); }); }));
  if (right) h.append(right);
  return h;
}
function render() {
  var m = $('main'); m.textContent = '';
  ({ users: renderUsers, switches: renderSwitches, health: renderHealth, problems: renderProblems,
     jarvix: renderJarvix, messages: renderMessages, family: renderFamily })[page()](m);
}

// ---- Users ----
function inAll(u) { return u.status === 'active' || !u.status_at || Date.now() - u.status_at < THREE_DAYS; }
function statusPill(u) {
  if (u.self) return pill('accent', 'You');
  return u.status === 'banned' ? pill('bad', 'Banned') : u.status === 'pending' ? pill('warn', 'Waiting') : pill('ok', 'Active');
}
function renderUsers(m) {
  var s = S.users.stats;
  m.append(head('Users', s.users + ' people use JARX'));
  var st = el('div', 'stats');
  [[s.users, 'Users', ''], [s.activeToday, 'Active today', 'info'], [s.phones, 'Phones signed in', ''],
   [s.pending, 'Waiting for approval', 'warn'], [s.banned, 'Banned', 'bad'], [s.aiChatsToday, 'Jarvix chats today', 'accent']]
    .forEach(function (x) { var d = el('div', 'stat ' + x[2]); d.append(el('b', '', String(x[0])), el('span', '', x[1])); st.append(d); });
  m.append(st);
  var tb = el('div', 'toolbar'), sr = el('label', 'search'), q = el('input');
  q.placeholder = 'Search name, email or phone'; q.value = S.q; q.setAttribute('aria-label', 'Search users');
  sr.append(icon('i-search'), q);
  var seg = el('div', 'seg'); seg.setAttribute('role', 'tablist');
  var all = S.users.users;
  [['all', 'All', all.filter(inAll).length], ['active', 'Active', all.filter(function (u) { return u.status === 'active'; }).length],
   ['pending', 'Waiting', s.pending], ['banned', 'Banned', s.banned]].forEach(function (f) {
    var b = el('button', S.filter === f[0] ? 'on' : '', f[1]); b.setAttribute('role', 'tab'); b.setAttribute('aria-selected', S.filter === f[0]);
    b.append(el('span', 'badge', String(f[2])));
    b.onclick = function () { S.filter = f[0]; render(); };
    seg.append(b);
  });
  tb.append(sr, seg); m.append(tb);
  if (S.filter === 'all') { var n = el('div', 'note'); n.append(icon('i-info'), el('span', '', 'Banned and waiting people move to their own tab 3 days after it happened.')); m.append(n); }
  var list = el('div'); m.append(list);
  function draw() {
    list.textContent = '';
    var qq = S.q.trim().toLowerCase();
    var users = all.filter(function (u) {
      if (S.filter === 'all' ? !inAll(u) : u.status !== S.filter) return false;
      if (!qq) return true;
      return [u.name, u.email].concat(u.sessions.map(function (x) { return x.device; })).join(' ').toLowerCase().indexOf(qq) >= 0;
    });
    if (!users.length) list.append(empty('i-users', 'No one matches.'));
    users.forEach(function (u) { list.append(userCard(u)); });
  }
  q.oninput = function () { S.q = q.value; draw(); };
  draw();
}
function userCard(u) {
  var card = el('div', 'card user' + (S.open[u.id] ? ' open' : '')), top = el('div', 'top');
  var who = el('div', 'who'), n = el('div', 'n', u.name || '(no name)'); n.append(statusPill(u));
  who.append(n, el('div', 'e', u.email));
  if (u.status === 'banned' && u.ban_reason) who.append(el('div', 'e', 'Reason: ' + u.ban_reason));
  if (u.status !== 'active' && u.status_at) who.append(el('div', 'e', (u.status === 'banned' ? 'Banned ' : 'Waiting since ') + ago(u.status_at)));
  var meta = el('div', 'meta');
  [['Version', u.app_version || '–'], ['Last seen', ago(u.last_seen)], ['Joined', date(u.first_seen)]].forEach(function (x) {
    var d = el('div', '', x[0] + ' '); d.append(el('b', '', x[1])); meta.append(d);
  });
  var acts = el('div', 'acts');
  var pb = btn('btn-ghost btn-sm', u.phones + (u.phones === 1 ? ' phone' : ' phones'), 'i-phone', function () {
    S.open[u.id] = !S.open[u.id]; card.classList.toggle('open'); pb.setAttribute('aria-expanded', !!S.open[u.id]);
  });
  pb.append(icon('i-down', 'chev')); pb.setAttribute('aria-expanded', !!S.open[u.id]);
  acts.append(pb);
  if (!u.self) {
    acts.append(btn('btn-ghost btn-sm', 'Message', 'i-mail', function () { composeTo(u); }));
    if (u.status === 'pending') acts.append(btn('btn-ok btn-sm', 'Approve', 'i-check', function () { act('/admin/approve', { id: u.id }, 'Approved'); }));
    if (u.status === 'banned') acts.append(btn('btn-ghost btn-sm', 'Unban', null, function () { act('/admin/unban', { id: u.id }, 'Unbanned'); }));
    else acts.append(btn('btn-bad btn-sm', 'Ban', null, function () {
      var reason = prompt('Reason shown to ' + (u.name || u.email) + ':'); if (reason === null) return;
      act('/admin/ban', { id: u.id, reason: reason }, 'Banned');
    }));
  }
  top.append(avatar(u), who, meta, acts);
  var ph = el('div', 'phones'), phones = u.sessions.filter(function (x) { return !x.admin; });
  if (!phones.length) ph.append(el('div', 'muted', 'No phone is signed in.'));
  phones.forEach(function (x) {
    var p = el('div', 'phone'), d = el('div', '', x.device || 'Unknown phone');
    if (x.last_used && Date.now() - x.last_used > 30 * 86400000) d.append(document.createTextNode(' '), pill('warn', 'not used 30+ days'));
    var c1 = el('div', 'c'); c1.append(el('small', '', 'Signed in'), document.createTextNode(date(x.created_at)));
    var c2 = el('div'); c2.append(el('small', '', 'Last used'), document.createTextNode(x.last_used ? ago(x.last_used) : 'not since 22 Nov'));
    var c3 = el('div', 'c'); c3.append(el('small', '', 'Sign-in ends'), document.createTextNode(date(x.expires_at)));
    p.append(d, c1, c2, c3, btn('btn-bad btn-sm', 'Sign out', null, function () {
      if (confirm('Sign out "' + (x.device || 'this phone') + '" for ' + (u.name || u.email) + '? JARX on that phone asks them to sign in again.'))
        act('/admin/signout-phones', { sid: x.sid }, 'Phone signed out');
    }));
    ph.append(p);
  });
  if (phones.length > 1) {
    var f = el('div', 'row'); f.style.marginTop = '10px';
    f.append(el('span', 'faint', 'A phone signing in again replaces its old sign-in.'), el('div', 'sp'),
      btn('btn-bad btn-sm', 'Sign out all phones', null, function () {
        if (confirm('Sign out all ' + phones.length + ' phones of ' + (u.name || u.email) + '?')) act('/admin/signout-phones', { id: u.id }, 'All phones signed out');
      }));
    ph.append(f);
  }
  card.append(top, ph);
  return card;
}

// ---- Switches ----
var FLAG_INFO = {
  rewind: ['JARX Rewind', 'The year-in-music story. Phones also show it only from 1 Dec to the "Rewind shows until" day, and only after 5 hours and 20 songs.'],
  rewindUntil: ['Rewind shows until', 'The last day phones show Rewind (from 1 Dec). Phones on 63 or older stop on 7 Jan whatever this says.'],
  christmas: ['Christmas', 'Home card, snow, fairy lights, shake for snow, Jarvix hat.'],
  homeCardOrder: ['Home card: which page first', 'Which page of the Home card people see first.'],
};
var CHOICE_WORDS = { off: 'Off', me: 'Only me', chosen: 'Chosen people', everyone: 'Everyone',
  auto: 'Auto (Rewind until 26 Dec, then New Year)', rewind: 'Rewind first', christmas: 'Christmas / New Year first',
  jan31: '31 January', jan7: '7 January', feb28: '28 February' };
function renderSwitches(m) {
  m.append(head('Switches', 'Turn features on for nobody, only you, chosen people or everyone.'));
  if (!S.flags) { m.append(empty('i-toggle', 'Could not load the switches.')); return; }
  Object.keys(S.flags.flags).forEach(function (name) {
    var cur = S.flags.flags[name], info = FLAG_INFO[name] || [name, ''];
    var c = el('div', 'card sw'), h = el('div', 'row');
    h.append(el('h3', '', info[0]), el('div', 'sp'), pill(cur === 'off' ? 'bad' : cur === 'everyone' || cur === 'auto' ? 'ok' : 'accent', CHOICE_WORDS[cur] || cur));
    h.firstChild.style.margin = '0';
    c.append(h, el('div', 'muted', info[1]));
    var seg = el('div', 'seg'); seg.style.marginTop = '12px';
    S.flags.choices[name].forEach(function (v) {
      var b = el('button', v === cur ? 'on' : '', CHOICE_WORDS[v] || v); b.setAttribute('aria-pressed', v === cur);
      b.onclick = function () {
        if (v === 'chosen') return pickPeople(name, info[0]);
        act('/admin/flag', { name: name, value: v }, info[0] + ': ' + (CHOICE_WORDS[v] || v));
      };
      seg.append(b);
    });
    c.append(seg);
    var ids = (S.flags.users || {})[name];
    if (cur === 'chosen' && ids) {
      var ch = el('div', 'chosen');
      ch.append(el('span', 'muted', ids.length ? 'On for:' : 'No one ticked yet.'));
      ids.forEach(function (id) { var u = userById(id); ch.append(pill('accent', u ? (u.name || u.email) : 'deleted account')); });
      ch.append(btn('btn-ghost btn-sm', 'Change people', null, function () { pickPeople(name, info[0]); }));
      c.append(ch);
    }
    m.append(c);
  });
}
function userById(id) { return S.users.users.filter(function (u) { return u.id === id; })[0]; }
function openDialog(title, body, foot) {
  var d = $('dlg'); d.textContent = '';
  var h = el('div', 'dh'), t = el('h2', '', title); t.id = 'dlgTitle';
  var x = btn('btn-ghost btn-sm', '', 'i-x', function () { d.close(); }); x.setAttribute('aria-label', 'Close');
  h.append(t, x); var b = el('div', 'db'); b.append(body); var f = el('div', 'df'); foot.forEach(function (e) { f.append(e); });
  d.append(h, b, f); d.showModal(); return d;
}
function pickPeople(name, label) {
  var picked = {}; ((S.flags.users || {})[name] || []).forEach(function (id) { picked[id] = true; });
  var wrap = el('div'), sr = el('label', 'search'), q = el('input'); q.placeholder = 'Search people'; q.setAttribute('aria-label', 'Search people');
  sr.append(icon('i-search'), q); sr.style.marginBottom = '10px';
  var list = el('div'), countEl = el('span', 'muted');
  function draw() {
    list.textContent = ''; var qq = q.value.trim().toLowerCase();
    S.users.users.filter(function (u) { return u.status === 'active' && !u.self && (!qq || ((u.name || '') + ' ' + u.email).toLowerCase().indexOf(qq) >= 0); })
      .forEach(function (u) {
        var row = el('label', 'pick'), cb = el('input'); cb.type = 'checkbox'; cb.checked = !!picked[u.id];
        cb.onchange = function () { if (cb.checked) picked[u.id] = true; else delete picked[u.id]; upd(); };
        var who = el('div', 'who'); who.append(el('div', 'n', u.name || '(no name)'), el('div', 'e', u.email));
        row.append(cb, avatar(u, true), who); list.append(row);
      });
  }
  function upd() { countEl.textContent = Object.keys(picked).length + ' chosen'; }
  q.oninput = draw; wrap.append(sr, list); draw(); upd();
  var d = openDialog(label + ': chosen people', wrap, [countEl, el('div', 'sp'),
    btn('btn-ghost', 'Cancel', null, function () { d.close(); }),
    btn('btn', 'Save', 'i-check', function () { d.close(); act('/admin/flag', { name: name, value: 'chosen', users: Object.keys(picked) }, label + ': ' + Object.keys(picked).length + ' chosen people'); })]);
  q.focus();
}

// ---- Health ----
function verdict(r) {
  var total = r.played + r.failed, share = total ? r.failed / total : 0;
  if (!total) return { cls: 'info', text: 'No plays', ico: 'i-info', share: 0 };
  if (share < 0.05) return { cls: 'ok', text: 'Working fine', ico: 'i-check', share: share };
  if (share < 0.2) return { cls: 'warn', text: 'Some problems', ico: 'i-alert', share: share };
  return { cls: 'bad', text: 'Broken', ico: 'i-x', share: share };
}
function whyList(why) {
  var ul = el('ul', 'why'), keys = Object.keys(why || {}).sort(function (a, b) { return why[b] - why[a]; });
  if (!keys.length) ul.append(el('li', '', 'No failures'));
  keys.forEach(function (k) { var li = el('li'); li.append(el('b', 'num', why[k] + '×'), document.createTextNode(' ' + (KIND_WORDS[k] || k))); ul.append(li); });
  return ul;
}
function renderHealth(m) {
  var hl = S.health;
  var t = btn('btn-ghost btn-sm', hl && hl.telegram ? 'Send test alert' : 'Telegram not set up', 'i-bell', async function () {
    try { await api('POST', '/admin/test-alert'); toast('Test alert sent to Telegram'); } catch (e) { toast('Failed: ' + e.message); }
  });
  t.disabled = !(hl && hl.telegram);
  m.append(head('Playback health', 'Last 24 hours, from every phone. Phones report once an hour.', t));
  if (!hl) { m.append(empty('i-pulse', 'Could not load playback health.')); return; }
  if (!hl.day.length) { m.append(empty('i-pulse', 'No plays reported yet.')); return; }
  hl.day.forEach(function (r) {
    var v = verdict(r), total = r.played + r.failed, c = el('div', 'card');
    var h = el('div', 'verdict'); h.append(el('h3', '', sourceName(r.source)), pill(v.cls, v.text, v.ico), el('span', 'faint num', 'plugin v' + r.versions));
    var pct = Math.round(v.share * 100);
    c.append(h, el('p', 'sum', total + ' songs tried, ' + r.played + ' played and ' + r.failed + ' failed (' + pct + '%), on ' + r.phones +
      (r.phones === 1 ? ' phone' : ' phones') + (r.failingPhones ? ', ' + r.failingPhones + ' of them had failures.' : '.')));
    if (r.failed) { var w = el('div', 'muted'); w.append(el('div', '', 'Why songs failed:'), whyList(hl.why[r.source])); c.append(w); }
    var bars = el('div', 'bars'); bars.setAttribute('aria-label', 'Plays per hour, last 48 hours');
    var hours = hl.hourly.filter(function (x) { return x.source === r.source; });
    var most = Math.max.apply(null, hours.map(function (x) { return x.played + x.failed; }).concat([1]));
    hours.forEach(function (x) {
      var n = x.played + x.failed, b = el('i', n && x.failed / n > 0.2 ? 'bad' : '');
      b.style.height = Math.round(6 + 40 * n / most) + 'px';
      b.title = new Date(x.hour).toLocaleString(undefined, { weekday: 'short', hour: 'numeric' }) + ': ' + n + ' songs, ' + x.failed + ' failed';
      bars.append(b);
    });
    var lg = el('div', 'legend'); lg.append(el('span', '', 'Mostly fine that hour'), el('span', 'b', 'More than 1 in 5 failed'));
    c.append(bars, lg);
    var mine = (hl.byPhone || []).filter(function (p) { return p.source === r.source; });
    if (mine.length) {
      var det = el('details', 'more'), sm = el('summary'); sm.append(icon('i-phone'), document.createTextNode('By phone (' + mine.length + ')'));
      var tbl = el('table'), th = el('tr');
      ['Person', 'Phone', 'Versions', 'Played', 'Failed', 'What went wrong'].forEach(function (x, i) { var t = el('th', i === 2 ? 'hide-sm' : '', x); th.append(t); });
      tbl.append(th);
      mine.forEach(function (p) {
        var tr = el('tr'), td1 = el('td'), who = el('div', 'row'); who.append(avatar(p, true), el('span', '', p.name || p.email || 'Deleted account'));
        td1.append(who);
        var pv = verdict(p);
        var td5 = el('td'); td5.append(el('b', 'num', String(p.failed)), document.createTextNode(' '), pill(pv.cls, pv.text));
        tr.append(td1, el('td', '', p.device || 'Phone not known (older app)'), el('td', 'num hide-sm', 'app ' + (p.app || '?') + ' · plugin v' + p.versions.join(', ')),
          el('td', 'num', String(p.played)), td5);
        var td6 = el('td'); td6.append(whyList(p.why)); tr.append(td6);
        tbl.append(tr);
      });
      var scroll = el('div'); scroll.style.overflowX = 'auto'; scroll.append(tbl);
      det.append(sm, scroll); c.append(det);
    }
    m.append(c);
  });
}

// ---- Problems + Jarvix replies ----
function sender(x) { return { id: x.user, name: x.name, email: x.email, photo: x.photo }; }
function reportItem(x, bodyEls, tags) {
  var c = el('div', 'card item'), b = el('div', 'body'), h = el('div', 'h');
  h.append(el('b', '', x.name || x.email || 'Deleted account'), el('span', 'faint', x.email && x.name ? x.email : ''), el('div', 'sp'), el('span', 'faint', ago(x.at)));
  b.append(h); bodyEls.forEach(function (e) { b.append(e); });
  var tg = el('div', 'tags'); tags.filter(Boolean).forEach(function (t) { tg.append(pill('info', t)); });
  if (x.user && x.email) tg.append(btn('btn-ghost btn-sm', 'Message them', 'i-mail', function () { composeTo(sender(x)); }));
  b.append(tg); c.append(avatar(x), b); return c;
}
function renderProblems(m) {
  m.append(head('Problems', 'What people sent from Settings › Report a problem.'));
  if (!S.problems.length) { m.append(empty('i-check', 'No problems reported.')); return; }
  S.problems.forEach(function (x) { m.append(reportItem(x, [el('div', 'quote', x.text)], [x.device, x.app && 'JARX ' + x.app])); });
}
function renderJarvix(m) {
  m.append(head('Jarvix replies', 'Replies people flagged as wrong or bad.'));
  if (!S.reports.length) { m.append(empty('i-bot', 'Nothing reported. Jarvix is behaving.')); return; }
  S.reports.forEach(function (x) {
    m.append(reportItem(x, [el('div', 'said', x.said ? 'They said: ' + x.said : ''), el('div', 'quote', 'Jarvix: ' + x.reply)], []));
  });
}

// ---- Messages ----
function msgStatus(x) {
  return x.seen_at ? pill('ok', 'Seen ' + ago(x.seen_at), 'i-eye')
    : x.delivered_at ? pill('info', 'Delivered ' + ago(x.delivered_at), 'i-check') : pill('warn', 'Sent, not delivered yet', 'i-clock');
}
function composer(to, onSent) {
  var wrap = el('div'), lab = el('label', 'f', 'Message'), ta = el('textarea'); ta.maxLength = MESSAGE_MAX; ta.id = 'msgText';
  lab.htmlFor = 'msgText'; ta.placeholder = 'Write to ' + (to.name || to.email) + '…';
  var cnt = el('div', 'counter num', '0 / ' + MESSAGE_MAX);
  var pv = el('div', 'preview'), pt = el('div', 't'); pt.append(icon('i-bell'), document.createTextNode('Message from Boss'));
  var pb = el('div', 'said', 'Your message shows here.'); pv.append(pt, pb);
  var note = el('div', 'faint'); note.style.marginTop = '8px'; note.style.fontSize = '13px';
  note.textContent = 'Plain text only. Their bell glows yellow and shakes until they open it.';
  ta.oninput = function () { cnt.textContent = ta.value.length + ' / ' + MESSAGE_MAX; pb.textContent = ta.value || 'Your message shows here.'; };
  wrap.append(lab, ta, cnt, pv, note);
  async function send() {
    var text = ta.value.trim(); if (!text) { ta.focus(); return toast('Write something first'); }
    try { await api('POST', '/admin/message', { id: to.id, text: text }); toast('Sent to ' + (to.name || to.email)); onSent(); await loadAll(); }
    catch (e) { toast('Failed: ' + e.message); }
  }
  return { el: wrap, ta: ta, send: send };
}
function composeTo(u) {
  var c = composer(u, function () { d.close(); });
  var d = openDialog('Message ' + (u.name || u.email), c.el, [btn('btn-ghost', 'Cancel', null, function () { d.close(); }), btn('btn', 'Send', 'i-send', c.send)]);
  c.ta.focus();
}
function renderMessages(m) {
  m.append(head('Messages', 'Personal messages to anyone. They see them in the JARX bell as "Message from Boss".',
    btn('btn', 'New message', 'i-send', function () { pickRecipient(); })));
  if (!S.messages.length) { m.append(empty('i-mail', 'No messages sent yet. Use "Message" on anyone in Users, Problems or Jarvix replies.')); return; }
  S.messages.forEach(function (x) {
    var c = el('div', 'card item'), b = el('div', 'body'), h = el('div', 'h');
    h.append(el('b', '', 'To ' + (x.name || x.email || 'deleted account')), el('div', 'sp'), msgStatus(x), el('span', 'faint', ago(x.at)));
    b.append(h, el('div', 'quote', x.text));
    if (x.user && x.email) { var t = el('div', 'tags'); t.append(btn('btn-ghost btn-sm', 'Send another', 'i-mail', function () { composeTo(sender(x)); })); b.append(t); }
    c.append(avatar(x), b); m.append(c);
  });
}
// ---- Family link (family.js) ----
function renderFamily(m) {
  m.append(head('Family', 'Link someone’s JARX to your phones, so you can play songs on their phone. They must tap Allow in their JARX first, ' +
    'can unlink any time, and see only their own phones. Their library stays theirs.'));
  var f = el('div', 'card'), lab = el('label', 'f', 'Their Google email (they must have signed in to JARX once)'), inp = el('input', 'input');
  inp.id = 'famEmail'; inp.type = 'email'; inp.placeholder = 'name@gmail.com'; lab.htmlFor = 'famEmail';
  var t = el('div', 'tags'); t.append(btn('btn', 'Link', 'i-users', function () {
    var e = inp.value.trim(); if (!e) { inp.focus(); return toast('Write their email first'); }
    act('/admin/family', { email: e }, 'Linked. Waiting for them to tap Allow.');
  }));
  f.append(lab, inp, t); m.append(f);
  if (!S.family.length) { m.append(empty('i-users', 'Nobody linked yet.')); return; }
  S.family.forEach(function (x) {
    var c = el('div', 'card item'), b = el('div', 'body'), h = el('div', 'h');
    h.append(el('b', '', x.name || x.email), el('div', 'sp'),
      x.status === 'active' ? pill('ok', 'Linked') : pill('warn', 'Waiting for Allow'), el('span', 'faint', ago(x.created_at)));
    var tg = el('div', 'tags'); tg.append(btn('btn-ghost btn-sm', 'Remove link', null, function () {
      act('/admin/family/remove', { id: x.id }, 'Link removed');
    }));
    b.append(h, el('div', 'faint', x.email), tg); c.append(avatar(x), b); m.append(c);
  });
}
function pickRecipient() {
  var wrap = el('div'), sr = el('label', 'search'), q = el('input'); q.placeholder = 'Who to message?'; q.setAttribute('aria-label', 'Search people');
  sr.append(icon('i-search'), q); sr.style.marginBottom = '10px';
  var list = el('div');
  function draw() {
    list.textContent = ''; var qq = q.value.trim().toLowerCase();
    S.users.users.filter(function (u) { return !u.self && (!qq || ((u.name || '') + ' ' + u.email).toLowerCase().indexOf(qq) >= 0); }).slice(0, 50)
      .forEach(function (u) {
        var row = el('button', 'pick btn-ghost'); row.style.width = '100%'; row.style.border = '0';
        var who = el('div', 'who'); who.style.textAlign = 'left'; who.append(el('div', 'n', u.name || '(no name)'), el('div', 'e', u.email));
        row.append(avatar(u, true), who, statusPill(u));
        row.onclick = function () { d.close(); composeTo(u); };
        list.append(row);
      });
  }
  q.oninput = draw; wrap.append(sr, list); draw();
  var d = openDialog('New message', wrap, [btn('btn-ghost', 'Cancel', null, function () { d.close(); })]);
  q.focus();
}

start();
</script>
</body></html>`;
}
