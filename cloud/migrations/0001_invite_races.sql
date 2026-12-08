CREATE TABLE invite_races (
  code TEXT PRIMARY KEY,
  host_token TEXT NOT NULL,
  host_name TEXT NOT NULL,
  host_style TEXT NOT NULL,
  guest_token TEXT,
  guest_name TEXT,
  guest_style TEXT,
  host_time INTEGER,
  guest_time INTEGER,
  expires INTEGER NOT NULL
);
CREATE INDEX invite_races_expiry ON invite_races(expires);
