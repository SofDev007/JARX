// Remote control between one account's phones. One Durable Object per
// account holds a WebSocket per signed-in phone that has JARX open. A phone
// sends its state (song, position, volume) whenever that changes; every
// phone gets the list of phones, and can send commands to another one:
// play/pause/next/previous, seek, volume, play a list of songs (control
// mode), add to its queue, and "move the music here". Phones can be given
// names ("Didi's phone"), kept per phone model in the object's storage.
// Hibernating sockets: an idle connection costs nothing, and only changes
// travel (no polling).
// Family link (family.js): a linked person's phones join the OWNER's object
// instead of their own. Each phone carries its account ('owner') and the
// object's account ('room'). The owner's phones see and control every phone;
// a linked person sees and controls only their own phones (one way), and
// commands the owner sends them carry family: true.

import { guardianOf, linked } from './family.js';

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
  const room = (await guardianOf(env, user)) || user.id;
  url.searchParams.set('owner', user.id);
  url.searchParams.set('room', room);
  url.searchParams.set('who', String(user.name || '').trim().split(/\s+/)[0].slice(0, 30));
  return env.REMOTE.get(env.REMOTE.idFromName(room)).fetch(new Request(url, req));
}

// ponytail: a phone signed out by the owner (or a ban) keeps its open socket
// until it reconnects; sessions are checked only when connecting.
export class Remote {
  constructor(ctx, env) {
    this.ctx = ctx;
    this.env = env;
  }

  async fetch(req) {
    const u = new URL(req.url), q = u.searchParams;
    // family.js: a link ended; that person's phones leave this room now.
    if (req.method === 'POST' && u.pathname === '/kick') {
      for (const ws of this.ctx.getWebSockets()) {
        if (ws.deserializeAttachment()?.owner === q.get('owner')) ws.close(4001, 'unlinked');
      }
      this.broadcast();
      return new Response(null, { status: 204 });
    }
    const [client, server] = Object.values(new WebSocketPair());
    await this.join(server, q.get('id'), q.get('name'), q.get('owner'), q.get('room'), q.get('who'));
    return new Response(null, { status: 101, webSocket: client });
  }

  async join(ws, id, model, owner = '', room = '', who = '') {
    for (const old of this.ctx.getWebSockets(id)) old.close(4000, 'replaced');
    model = str(model, 60);
    // Names are per account: two people in one room may have the same phone
    // model. The room owner's older names were stored by model alone.
    const label = await this.ctx.storage.get(`label:${owner}:${model}`)
      ?? (owner === room ? await this.ctx.storage.get('label:' + model) : undefined);
    // A linked person's phone: only while the link is still allowed (closes
    // the race with an unlink that happened during connecting).
    if (owner && room && owner !== room && !(await linked(this.env, owner, room))) {
      this.ctx.acceptWebSocket(ws, [id]);
      ws.close(4001, 'unlinked');
      return;
    }
    this.ctx.acceptWebSocket(ws, [id]);
    ws.serializeAttachment({ id, model, name: label || model, state: null, owner: owner || '', room: room || '', who: who || '' });
    ws.send(JSON.stringify({ t: 'hello', id }));
    this.broadcast();
  }

  async webSocketMessage(ws, raw) {
    if (typeof raw !== 'string' || raw.length > MAX_MSG) return;
    let m;
    try { m = JSON.parse(raw); } catch { return; }
    const me = ws.deserializeAttachment();
    // A linked person's phone re-checks its link once a minute; an ended
    // link (even if the kick never arrived) closes it.
    if (me.owner && me.owner !== me.room && Date.now() - (me.checked || 0) > 60_000) {
      if (!(await linked(this.env, me.owner, me.room))) {
        ws.close(4001, 'unlinked');
        this.broadcast(ws);
        return;
      }
      me.checked = Date.now();
      ws.serializeAttachment(me);
    }
    if (m.t === 'state' && m.state && typeof m.state === 'object') {
      const s = m.state;
      ws.serializeAttachment({ ...me, state: {
        title: str(s.title, 150), artist: str(s.artist, 150), art: str(s.art, 500), playing: s.playing === true,
        pos: num(s.pos, 864e5), dur: num(s.dur, 864e5), vol: num(s.vol, 100), at: Date.now() } });
      this.broadcast();
    } else if (m.t === 'cmd' && CMDS.includes(m.cmd) && typeof m.to === 'string' && m.to !== me.id) {
      const { t, to, family, ...rest } = m;
      for (const peer of this.ctx.getWebSockets(to)) {
        const p = peer.deserializeAttachment();
        if (!reaches(me, p)) continue; // a linked person can't control the owner
        // Across accounts: only while the link is still allowed (fail closed).
        if (p.owner !== me.owner && !(await linked(this.env, p.owner, me.owner))) continue;
        // A family command says whose it is ("Arnav played this for you").
        const fam = p.owner !== me.owner ? { family: true, who: me.who || '' } : {};
        send(peer, JSON.stringify({ ...rest, t: 'cmd', from: me.name, fromId: me.id, ...fam }));
      }
    } else if (m.t === 'rename' && typeof m.id === 'string') {
      const target = this.ctx.getWebSockets(m.id)[0];
      if (!target) return;
      const a = target.deserializeAttachment();
      if (!reaches(me, a)) return;
      if (a.owner !== me.owner && !(await linked(this.env, a.owner, me.owner))) return;
      const label = str(m.name, 30).trim();
      const key = `label:${a.owner}:${a.model}`;
      if (label && label !== a.model) await this.ctx.storage.put(key, label);
      else await this.ctx.storage.delete(key);
      if (a.owner === a.room) await this.ctx.storage.delete('label:' + a.model);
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
    const all = open.map((ws) => ws.deserializeAttachment());
    const now = Date.now();
    open.forEach((ws, i) => {
      const me = all[i];
      // A linked person's phone sees only that person's phones.
      const devices = all.filter((d) => reaches(me, d))
        .map(({ owner, room, who, checked, ...d }) => (owner !== me.owner ? { ...d, family: true } : d));
      send(ws, JSON.stringify({ t: 'devices', now, devices }));
    });
  }
}

/** Whether phone [from] may see and control phone [to]: its own account's
 *  phones, or any phone when it belongs to the object's owner. */
export const reaches = (from, to) => from.owner === to.owner || from.owner === from.room;

function send(ws, msg) {
  try { ws.send(msg); } catch { /* closing: its close event updates the list */ }
}
