// Remote control between one account's phones. One Durable Object per
// account holds a WebSocket per signed-in phone that has JARX open. A phone
// sends its state (song, position, volume) whenever that changes; every
// phone gets the list of phones, and can send commands to another one:
// play/pause/next/previous, seek, volume, play a list of songs (control
// mode), add to its queue, and "move the music here". Phones can be given
// names ("Didi's phone"), kept per phone model in the object's storage.
// Hibernating sockets: an idle connection costs nothing, and only changes
// travel (no polling).

const CMDS = ['play', 'pause', 'next', 'prev', 'seek', 'volume', 'load', 'add', 'playNext',
  'handoff', 'take', 'controlled'];
const str = (s, n) => (typeof s === 'string' ? s.slice(0, n) : '');
const num = (v, max) => (Number.isFinite(v) ? Math.min(Math.max(0, Math.round(v)), max) : 0);
const MAX_MSG = 256 * 1024; // a list of songs for "load" / "take"

/** GET /remote (WebSocket): hand the phone's socket to the account's object. */
export async function connect(req, env, user) {
  if (req.headers.get('upgrade') !== 'websocket') return Response.json({ error: 'websocket_only' }, { status: 426 });
  if (!env.REMOTE) return Response.json({ error: 'not_ready' }, { status: 503 });
  const url = new URL(req.url);
  // One id per sign-in (a phone signing in again gets a new one).
  url.searchParams.set('id', user.token_hash.slice(0, 16));
  url.searchParams.set('name', user.session_device || 'Phone');
  return env.REMOTE.get(env.REMOTE.idFromName(user.id)).fetch(new Request(url, req));
}

// ponytail: a phone signed out by the owner (or a ban) keeps its open socket
// until it reconnects; sessions are checked only when connecting.
export class Remote {
  constructor(ctx) {
    this.ctx = ctx;
  }

  async fetch(req) {
    const q = new URL(req.url).searchParams;
    const [client, server] = Object.values(new WebSocketPair());
    await this.join(server, q.get('id'), q.get('name'));
    return new Response(null, { status: 101, webSocket: client });
  }

  async join(ws, id, model) {
    for (const old of this.ctx.getWebSockets(id)) old.close(4000, 'replaced');
    model = str(model, 60);
    const label = await this.ctx.storage.get('label:' + model);
    this.ctx.acceptWebSocket(ws, [id]);
    ws.serializeAttachment({ id, model, name: label || model, state: null });
    ws.send(JSON.stringify({ t: 'hello', id }));
    this.broadcast();
  }

  async webSocketMessage(ws, raw) {
    if (typeof raw !== 'string' || raw.length > MAX_MSG) return;
    let m;
    try { m = JSON.parse(raw); } catch { return; }
    const me = ws.deserializeAttachment();
    if (m.t === 'state' && m.state && typeof m.state === 'object') {
      const s = m.state;
      ws.serializeAttachment({ ...me, state: {
        title: str(s.title, 150), artist: str(s.artist, 150), art: str(s.art, 500), playing: s.playing === true,
        pos: num(s.pos, 864e5), dur: num(s.dur, 864e5), vol: num(s.vol, 100), at: Date.now() } });
      this.broadcast();
    } else if (m.t === 'cmd' && CMDS.includes(m.cmd) && typeof m.to === 'string' && m.to !== me.id) {
      const { t, to, ...rest } = m;
      const msg = JSON.stringify({ ...rest, t: 'cmd', from: me.name, fromId: me.id });
      for (const peer of this.ctx.getWebSockets(to)) send(peer, msg);
    } else if (m.t === 'rename' && typeof m.id === 'string') {
      const target = this.ctx.getWebSockets(m.id)[0];
      if (!target) return;
      const a = target.deserializeAttachment();
      const label = str(m.name, 30).trim();
      if (label && label !== a.model) await this.ctx.storage.put('label:' + a.model, label);
      else await this.ctx.storage.delete('label:' + a.model);
      target.serializeAttachment({ ...a, name: label || a.model });
      this.broadcast();
    }
  }

  webSocketClose(ws) { this.broadcast(ws); }
  webSocketError(ws) { this.broadcast(ws); }

  /** Every open phone gets the full list (it finds itself by its hello id),
   *  with the server's clock so it can tell how far each song has played. */
  broadcast(gone) {
    const open = this.ctx.getWebSockets().filter((ws) => ws !== gone && ws.readyState === 1);
    const msg = JSON.stringify({ t: 'devices', now: Date.now(), devices: open.map((ws) => ws.deserializeAttachment()) });
    for (const ws of open) send(ws, msg);
  }
}

function send(ws, msg) {
  try { ws.send(msg); } catch { /* closing: its close event updates the list */ }
}
