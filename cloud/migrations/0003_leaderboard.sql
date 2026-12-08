CREATE TABLE leaderboard (
  player_key TEXT PRIMARY KEY,
  nickname TEXT NOT NULL,
  lifetime_steps INTEGER NOT NULL CHECK (lifetime_steps BETWEEN 0 AND 2000000000),
  uma_name TEXT NOT NULL,
  uma_level INTEGER NOT NULL CHECK (uma_level BETWEEN 1 AND 10000000),
  uma_power INTEGER NOT NULL CHECK (uma_power BETWEEN 0 AND 5000),
  updated_at INTEGER NOT NULL
);

CREATE INDEX leaderboard_steps ON leaderboard(lifetime_steps DESC, updated_at, player_key);
CREATE INDEX leaderboard_power ON leaderboard(uma_power DESC, updated_at, player_key);
