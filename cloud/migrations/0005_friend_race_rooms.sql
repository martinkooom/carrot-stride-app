ALTER TABLE invite_races ADD COLUMN lobby INTEGER NOT NULL DEFAULT 0 CHECK (lobby IN (0, 1));
ALTER TABLE invite_races ADD COLUMN cancelled INTEGER NOT NULL DEFAULT 0 CHECK (cancelled IN (0, 1));
ALTER TABLE invite_races ADD COLUMN host_nickname TEXT;
ALTER TABLE invite_races ADD COLUMN host_uma_id TEXT;
ALTER TABLE invite_races ADD COLUMN guest_nickname TEXT;
ALTER TABLE invite_races ADD COLUMN guest_uma_id TEXT;
