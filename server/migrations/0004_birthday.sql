-- Run ONCE on the live database, after 0003 (schema.sql already has it for
-- new databases): npx wrangler d1 execute jarx --remote --file=migrations/0004_birthday.sql
-- Birthday wish (2.4.5+64): the person's birthday, 'YYYY-MM-DD'.
ALTER TABLE users ADD COLUMN birthday TEXT;
