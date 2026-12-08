ALTER TABLE invite_races ADD COLUMN host_apple INTEGER NOT NULL DEFAULT 0 CHECK (host_apple IN (0, 1));
ALTER TABLE invite_races ADD COLUMN guest_apple INTEGER NOT NULL DEFAULT 0 CHECK (guest_apple IN (0, 1));
