-- Run ONCE on the live database, after 0004 (schema.sql already has it for
-- new databases): npx wrangler d1 execute jarx --remote --file=migrations/0005_family.sql
-- Family link (2.4.8+67-MOM): the owner links a JARX user; status 'pending'
-- until they tap Allow, then 'active'. One owner per person.
CREATE TABLE IF NOT EXISTS family_links (
  member_id TEXT PRIMARY KEY,
  guardian_id TEXT NOT NULL,
  status TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
