-- Run ONCE on the live database (schema.sql already has it for new
-- databases): npx wrangler d1 execute jarx --remote --file=migrations/0003_admin_round.sql
-- Admin round (14 Dec 2026): when someone became banned/waiting, playback
-- health per phone, the owner's messages.
ALTER TABLE users ADD COLUMN status_at INTEGER;
-- Old bans have no date: their 3 days start now. Waiting ones: since they joined.
UPDATE users SET status_at = CASE WHEN status = 'pending' THEN first_seen
  ELSE CAST(strftime('%s', 'now') AS INTEGER) * 1000 END WHERE status != 'active';

CREATE TABLE play_health_new (
  hour INTEGER NOT NULL,
  user_id TEXT NOT NULL,
  device TEXT NOT NULL DEFAULT '',
  source TEXT NOT NULL,
  version TEXT NOT NULL,
  app TEXT,
  played INTEGER NOT NULL DEFAULT 0,
  failed INTEGER NOT NULL DEFAULT 0,
  kinds TEXT,
  PRIMARY KEY (hour, user_id, device, source, version)
);
INSERT INTO play_health_new (hour, user_id, source, version, app, played, failed, kinds)
  SELECT hour, user_id, source, version, app, played, failed, kinds FROM play_health;
DROP TABLE play_health;
ALTER TABLE play_health_new RENAME TO play_health;
CREATE INDEX IF NOT EXISTS play_health_hour ON play_health (hour);

CREATE TABLE IF NOT EXISTS messages (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  user_id TEXT NOT NULL,
  at INTEGER NOT NULL,
  text TEXT NOT NULL,
  delivered_at INTEGER,
  seen_at INTEGER
);
CREATE INDEX IF NOT EXISTS messages_user ON messages (user_id, delivered_at);
