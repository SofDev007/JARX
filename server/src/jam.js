// Jam: listen together. One Durable Object per Jam holds a WebSocket per
// phone in it (any JARX account, up to 8) and the Jam's shared state: the
// queue, the song playing, play/pause and where it is. Every action from any
// phone (play, pause, seek, next, previous, start a list, add to the queue)
// goes to the room, which updates the state and tells every phone; each
// phone (the sender too) follows the room. Who started it can end it for
// everyone. Links: <server>/j/<code> opens JARX (Android app link) or a page.

const CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const MAX_PHONES = 8;
const MAX_TRACKS = 150;
const MAX_MSG = 256 * 1024;
const str = (s, n) => (typeof s === 'string' ? s.slice(0, n) : '');
const num = (v) => (Number.isFinite(v) ? Math.max(0, Math.round(v)) : 0);
const tracksOf = (v) => (Array.isArray(v) ? v.filter((t) => t && typeof t === 'object' && typeof t.id === 'string') : []);
const codeOk = (c) => typeof c === 'string' && /^[A-Z2-9]{6}$/.test(c);
const firstName = (user) => (user.name || '').trim().split(/\s+/)[0] || user.session_device || 'Someone';

/** POST /jam: a new Jam, started by this account. */
export async function create(req, env, user) {
  if (!env.JAM) return Response.json({ error: 'not_ready' }, { status: 503 });
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  const code = [...bytes].map((b) => CODE_CHARS[b % CODE_CHARS.length]).join('');
  await env.JAM.get(env.JAM.idFromName(code)).fetch(new Request(
    `https://jam/init?host=${encodeURIComponent(user.id)}`, { method: 'POST' }));
  return Response.json({ code, link: `${new URL(req.url).origin}/j/${code}` });
}

/** GET /jam/<code> (WebSocket): join the Jam. */
export async function join(req, env, user, code) {
  if (req.headers.get('upgrade') !== 'websocket') return Response.json({ error: 'websocket_only' }, { status: 426 });
  if (!env.JAM) return Response.json({ error: 'not_ready' }, { status: 503 });
  if (!codeOk(code)) return Response.json({ error: 'no_jam' }, { status: 404 });
  const url = new URL(req.url);
  url.searchParams.set('id', user.token_hash.slice(0, 16));
  url.searchParams.set('uid', user.id);
  url.searchParams.set('name', firstName(user));
  return env.JAM.get(env.JAM.idFromName(code)).fetch(new Request(url, req));
}

export class JamRoom {
  constructor(ctx) {
    this.ctx = ctx;
  }

  async fetch(req) {
    const url = new URL(req.url);
    if (url.pathname === '/init') {
      await this.ctx.storage.put('host', url.searchParams.get('host'));
      return new Response('ok');
    }
    const q = url.searchParams;
    const host = await this.ctx.storage.get('host');
    if (!host) return Response.json({ error: 'no_jam' }, { status: 404 });
    if (this.open().length >= MAX_PHONES && !this.ctx.getWebSockets(q.get('id')).length) {
      return Response.json({ error: 'jam_full' }, { status: 403 });
    }
    const [client, server] = Object.values(new WebSocketPair());
    await this.join(server, q.get('id'), q.get('uid'), q.get('name'));
    return new Response(null, { status: 101, webSocket: client });
  }

  async join(ws, id, uid, name) {
    for (const old of this.ctx.getWebSockets(id)) old.close(4000, 'replaced');
    const host = await this.ctx.storage.get('host');
    this.ctx.acceptWebSocket(ws, [id]);
    ws.serializeAttachment({ id, name: str(name, 40) || 'Someone', host: uid === host });
    ws.send(JSON.stringify({ t: 'hello', id, now: Date.now(), state: await this.state() }));
    this.members();
  }

  open(gone) {
    return this.ctx.getWebSockets().filter((ws) => ws !== gone && ws.readyState === 1);
  }

  async state() {
    return (await this.ctx.storage.get('state')) ?? null;
  }

  /** Where the song is now. */
  static posNow(s, now) {
    return s.playing ? s.pos + (now - s.at) : s.pos;
  }

  async webSocketMessage(ws, raw) {
    if (typeof raw !== 'string' || raw.length > MAX_MSG) return;
    let m;
    try { m = JSON.parse(raw); } catch { return; }
    const me = ws.deserializeAttachment();
    if (m.t === 'end' && me.host) return this.end();
    if (m.t === 'leave') {
      ws.close(1000, 'left');
      return this.members(ws);
    }
    const now = Date.now();
    const old = await this.state();
    let s = null;
    switch (m.t) {
      case 'load': {
        const tracks = tracksOf(m.tracks).slice(0, MAX_TRACKS);
        if (!tracks.length) return;
        s = { tracks, idx: Math.min(num(m.idx), tracks.length - 1), title: str(m.title, 80),
          playing: true, pos: num(m.pos), at: now };
        break;
      }
      case 'play':
      case 'pause':
        if (!old) return;
        s = { ...old, pos: JamRoom.posNow(old, now), at: now, playing: m.t === 'play' };
        break;
      case 'seek':
        if (!old) return;
        s = { ...old, pos: num(m.pos), at: now };
        break;
      case 'next':
      case 'prev': {
        if (!old) return;
        // Previous within the first 3 s goes back a song; later it restarts it.
        const back = m.t === 'prev' && JamRoom.posNow(old, now) > 3000;
        const idx = back ? old.idx : old.idx + (m.t === 'next' ? 1 : -1);
        if (idx < 0 || idx >= old.tracks.length) return;
        s = { ...old, idx, pos: 0, at: now, playing: true };
        break;
      }
      case 'add':
      case 'playNext': {
        if (!old) return;
        const add = tracksOf(m.tracks);
        const tracks = m.t === 'add'
          ? [...old.tracks, ...add]
          : [...old.tracks.slice(0, old.idx + 1), ...add, ...old.tracks.slice(old.idx + 1)];
        s = { ...old, tracks: tracks.slice(0, MAX_TRACKS) };
        break;
      }
      default:
        return;
    }
    await this.ctx.storage.put('state', s);
    this.send({ t: 'state', state: s, by: me.name, byId: me.id, did: m.t, now });
  }

  async end() {
    this.send({ t: 'ended' });
    for (const ws of this.open()) ws.close(1000, 'ended');
    await this.ctx.storage.deleteAll();
  }

  webSocketClose(ws) { this.members(ws); }
  webSocketError(ws) { this.members(ws); }

  members(gone) {
    this.send({ t: 'members', members: this.open(gone).map((ws) => ws.deserializeAttachment()) }, gone);
  }

  send(msg, gone) {
    const s = JSON.stringify(msg);
    for (const ws of this.open(gone)) {
      try { ws.send(s); } catch { /* closing */ }
    }
  }
}

/** GET /j/<code>: what a Jam link opens when JARX doesn't (no app, or a
 *  browser that asks first). */
export function linkPage(code) {
  const ok = codeOk(code);
  const intent = `intent://jam/${code}#Intent;scheme=jarx;package=com.jaiswal.jarx;end`;
  return new Response(`<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Join the Jam · JARX</title>
<link rel="icon" type="image/png" href="/favicon.png">
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#0a040c;color:#daeaf7;font:16px/1.5 system-ui,sans-serif;text-align:center}
.c{max-width:340px;padding:28px}img{width:72px;height:72px;border-radius:18px}h1{font-size:24px;margin:14px 0 6px}
p{color:#9a8fa3;margin:0 0 22px}a.b{display:block;background:#fe385e;color:#fff;text-decoration:none;font-weight:700;padding:14px;border-radius:14px}
a.s{display:block;color:#18c9ed;margin-top:16px}</style></head><body><div class="c">
<img src="/favicon.png" alt=""><h1>${ok ? "You're invited to a Jam" : 'This Jam link looks wrong'}</h1>
<p>${ok ? 'Listen together on JARX: the same song on every phone.' : 'Ask for the link again.'}</p>
${ok ? `<a class="b" href="${intent}">Open in JARX</a>` : ''}
<a class="s" href="https://github.com/SofDev007/Jaiswal-audio/releases/latest">Get JARX</a>
</div></body></html>`, { headers: { 'content-type': 'text/html; charset=utf-8', 'x-frame-options': 'DENY', 'referrer-policy': 'no-referrer' } });
}

/** Lets Android open <server>/j/... links straight in JARX (app links). */
export const ASSET_LINKS = [{
  relation: ['delegate_permission/common.handle_all_urls'],
  target: {
    namespace: 'android_app',
    package_name: 'com.jaiswal.jarx',
    sha256_cert_fingerprints: ['2C:A4:43:31:38:A5:1F:EC:BF:D5:70:51:CD:CB:8C:73:13:6E:58:C4:2A:D8:3E:02:CE:19:CF:C3:47:D6:B7:88'],
  },
}];
