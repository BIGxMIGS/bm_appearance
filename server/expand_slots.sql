-- Offline only, once, on the original five-slot standalone schema. Back up first.
-- Stop on the first error. Do not run against a framework or customised schema.
BEGIN IMMEDIATE;
CREATE TABLE creator_characters_32(
 id INTEGER PRIMARY KEY AUTOINCREMENT, account INTEGER NOT NULL REFERENCES creator_accounts(id),
 slot INTEGER NOT NULL CHECK(slot BETWEEN 1 AND 32), first_name TEXT NOT NULL, last_name TEXT NOT NULL,
 appearance TEXT NOT NULL, revision INTEGER NOT NULL DEFAULT 1, archived INTEGER NOT NULL DEFAULT 0,
 UNIQUE(account,slot));
INSERT INTO creator_characters_32(id,account,slot,first_name,last_name,appearance,revision,archived)
SELECT id,account,slot,first_name,last_name,appearance,revision,archived FROM creator_characters;
INSERT INTO sqlite_sequence(name,seq)
SELECT 'creator_characters_32',seq FROM sqlite_sequence WHERE name='creator_characters'
AND NOT EXISTS(SELECT 1 FROM sqlite_sequence WHERE name='creator_characters_32');
UPDATE sqlite_sequence SET seq=max(seq,coalesce((SELECT seq FROM sqlite_sequence WHERE name='creator_characters'),0)) WHERE name='creator_characters_32';
ALTER TABLE creator_characters RENAME TO creator_characters_before_expansion;
ALTER TABLE creator_characters_32 RENAME TO creator_characters;
COMMIT;
