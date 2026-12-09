CREATE TABLE Player (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  gates INTEGER NOT NULL DEFAULT 0 CHECK (gates >= 0),
  lifetime INTEGER NOT NULL DEFAULT 0,
  active TEXT NOT NULL REFERENCES Uma(id),
  bench1 TEXT REFERENCES Uma(id),
  bench2 TEXT REFERENCES Uma(id),
  health_connected INTEGER NOT NULL DEFAULT 0,
  created_day TEXT NOT NULL
);
CREATE TABLE Uma (
  id TEXT PRIMARY KEY,
  level INTEGER NOT NULL DEFAULT 1,
  xp_quarters INTEGER NOT NULL DEFAULT 0,
  points INTEGER NOT NULL DEFAULT 0 CHECK (points >= 0),
  training_focus TEXT NOT NULL DEFAULT 'mile',
  training_next TEXT,
  training_cursor INTEGER NOT NULL DEFAULT 0,
  aptitude_grades TEXT,
  bond_steps INTEGER NOT NULL DEFAULT 0,
  bond_half_remainder INTEGER NOT NULL DEFAULT 0 CHECK (bond_half_remainder IN (0, 1)),
  milestone_half_steps INTEGER NOT NULL DEFAULT 0,
  carrot_quarters INTEGER NOT NULL DEFAULT 0,
  bonus_remainder INTEGER NOT NULL DEFAULT 0,
  spd INTEGER NOT NULL,
  sta INTEGER NOT NULL,
  pwr INTEGER NOT NULL,
  guts INTEGER NOT NULL,
  wit INTEGER NOT NULL
);
CREATE TABLE StepLog (
  day TEXT PRIMARY KEY,
  steps INTEGER NOT NULL DEFAULT 0,
  levels INTEGER NOT NULL DEFAULT 0,
  last_sample_ms INTEGER
);
CREATE TABLE GachaHistory (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  pulled_at TEXT NOT NULL,
  banner TEXT NOT NULL,
  uma_id TEXT NOT NULL REFERENCES Uma(id),
  rarity TEXT NOT NULL,
  result TEXT NOT NULL
);

CREATE TABLE RaceLog (
  day TEXT NOT NULL,
  slot INTEGER NOT NULL CHECK (slot BETWEEN 1 AND 3),
  tier TEXT NOT NULL,
  uma_id TEXT NOT NULL REFERENCES Uma(id),
  places TEXT NOT NULL,
  distance TEXT,
  PRIMARY KEY (day, slot)
);

CREATE TABLE GardenPlot (
  crop TEXT PRIMARY KEY,
  ready_ms INTEGER,
  stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0)
);
CREATE TABLE OnlineAppleUse (
  reservation TEXT PRIMARY KEY
);

CREATE TABLE GardenSlot (
  slot INTEGER PRIMARY KEY CHECK (slot BETWEEN 1 AND 4),
  crop TEXT NOT NULL REFERENCES GardenPlot(crop),
  ready_ms INTEGER NOT NULL
);

CREATE TABLE UmaTrophy (
  uma_id TEXT NOT NULL REFERENCES Uma(id),
  tier TEXT NOT NULL,
  won_day TEXT NOT NULL,
  PRIMARY KEY (uma_id, tier)
);

CREATE TABLE MissionClaim (
  day TEXT NOT NULL,
  mission TEXT NOT NULL,
  PRIMARY KEY (day, mission)
);

CREATE TABLE LeaderboardProfile (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  token TEXT NOT NULL,
  nickname TEXT NOT NULL
);

CREATE TABLE CupBest (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  score INTEGER NOT NULL DEFAULT 0,
  grand_score INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE CupLegRecord (
  uma_id TEXT NOT NULL REFERENCES Uma(id),
  leg INTEGER NOT NULL CHECK (leg BETWEEN 0 AND 3),
  best_ms INTEGER NOT NULL,
  last_ms INTEGER NOT NULL,
  PRIMARY KEY (uma_id, leg)
);

CREATE TABLE CupBadge (
  uma_id TEXT PRIMARY KEY REFERENCES Uma(id)
);

CREATE TABLE UmaNeedLog (
  day TEXT NOT NULL,
  uma_id TEXT NOT NULL REFERENCES Uma(id),
  progress INTEGER NOT NULL DEFAULT 0 CHECK (progress >= 0),
  claimed INTEGER NOT NULL DEFAULT 0 CHECK (claimed IN (0, 1)),
  PRIMARY KEY (day, uma_id)
);
