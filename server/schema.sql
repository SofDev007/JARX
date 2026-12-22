-- JARX server database (Cloudflare D1). Safe to run again.

CREATE TABLE IF NOT EXISTS users (
  id TEXT PRIMARY KEY,                    -- Google account id ("sub")
  email TEXT NOT NULL,
  name TEXT,
  photo TEXT,
  first_seen INTEGER NOT NULL,            -- ms since epoch
  last_seen INTEGER NOT NULL,
  app_version TEXT,
  status TEXT NOT NULL DEFAULT 'active',  -- active | pending | banned
  ban_reason TEXT,
  status_at INTEGER,                      -- when it became pending/banned (admin "All" hides them 3 days later)
  birthday TEXT                           -- 'YYYY-MM-DD' (the app wishes them on the day); live DB: migrations/0004
);

CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY,            -- sha256 of the token the app holds
  user_id TEXT NOT NULL REFERENCES users(id),
  device TEXT,
  created_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  last_used INTEGER                       -- GET /me; live DB: migrations/0001
);
CREATE INDEX IF NOT EXISTS sessions_user ON sessions(user_id);

-- One row per user and kind: 'library' (playlists + Liked), 'taste'
-- (what JARX learned), 'listening' (listening time). Newest wins.
CREATE TABLE IF NOT EXISTS user_data (
  user_id TEXT NOT NULL REFERENCES users(id),
  kind TEXT NOT NULL,
  json TEXT NOT NULL,
  updated_at INTEGER NOT NULL,
  PRIMARY KEY (user_id, kind)
);

-- JARX AI (src/ai.js). Use per user per day (India time), for the daily limits.
CREATE TABLE IF NOT EXISTS ai_usage (
  user_id TEXT NOT NULL,
  day TEXT NOT NULL,                      -- YYYY-MM-DD
  chats INTEGER NOT NULL DEFAULT 0,
  tags INTEGER NOT NULL DEFAULT 0,        -- mood-tag requests that asked the AI
  PRIMARY KEY (user_id, day)
);

-- Mood tags, shared by everyone: each song is asked once. key = the phone's
-- song key (simplified title|artist); moods = comma list, '' = AI didn't know it.
-- ponytail: any signed-in phone can write tags for any key; fine with
-- approved users only. Check keys server-side if that ever changes.
CREATE TABLE IF NOT EXISTS song_moods (
  key TEXT PRIMARY KEY,
  moods TEXT NOT NULL,
  at INTEGER NOT NULL
);

-- "Report this reply" from the chat, for the owner to read on /admin.
CREATE TABLE IF NOT EXISTS ai_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  at INTEGER NOT NULL,
  said TEXT,
  reply TEXT NOT NULL
);

-- Settings › Report a problem: what people write, for the owner (admin page).
CREATE TABLE IF NOT EXISTS problem_reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  at INTEGER NOT NULL,
  text TEXT NOT NULL,
  app TEXT,
  device TEXT
);

-- App switches the owner flips on /admin (e.g. rewind = off|me|everyone),
-- and when each playback alarm was last sent (alert:<source> = ms).
CREATE TABLE IF NOT EXISTS app_flags (
  name TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- Hourly playback totals from phones (src/health.js): no song names.
CREATE TABLE IF NOT EXISTS play_health (
  hour INTEGER NOT NULL,
  user_id TEXT NOT NULL,
  device TEXT NOT NULL DEFAULT '',        -- the phone's name ('' = sent before 2.4.5)
  source TEXT NOT NULL,
  version TEXT NOT NULL,
  app TEXT,
  played INTEGER NOT NULL DEFAULT 0,
  failed INTEGER NOT NULL DEFAULT 0,
  kinds TEXT,
  PRIMARY KEY (hour, user_id, device, source, version)
);
CREATE INDEX IF NOT EXISTS play_health_hour ON play_health (hour);

-- Song gifts (Christmas, 2.3.4+62): <server>/g/<id> links; kept 60 days.
CREATE TABLE IF NOT EXISTS gifts (
  id TEXT PRIMARY KEY,
  from_user TEXT NOT NULL,
  from_name TEXT,
  track TEXT NOT NULL,
  note TEXT,
  created INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS gifts_from ON gifts (from_user, created);

-- The owner's personal messages (admin › Messages); the app shows them in
-- its bell as "Message from Boss".
CREATE TABLE IF NOT EXISTS messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  at INTEGER NOT NULL,
  text TEXT NOT NULL,
  delivered_at INTEGER,
  seen_at INTEGER
);
CREATE INDEX IF NOT EXISTS messages_user ON messages (user_id, delivered_at);

-- Family link (src/family.js): status pending until they tap Allow.
CREATE TABLE IF NOT EXISTS family_links (
  member_id TEXT PRIMARY KEY,
  guardian_id TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
