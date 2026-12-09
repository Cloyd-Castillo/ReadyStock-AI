// Phase 3 (F8 accounts, F9 household sync). New tables only: the original
// single-user tables in db.js are not touched, so the old REST API keeps
// working on existing databases.
//
// Shared data is stored per household and keyed by the random `uid` the app
// gives every row. Every change gets the next value of one global counter
// (`sync_seq`); a phone's sync cursor is the last value it has seen.

const familySchema = `
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  email TEXT NOT NULL UNIQUE,
  password_hash TEXT NOT NULL,
  name TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS sessions (
  token_hash TEXT PRIMARY KEY,
  user_id INTEGER NOT NULL REFERENCES users (id) ON DELETE CASCADE,
  created_at TEXT NOT NULL,
  expires_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_sessions_user ON sessions (user_id);

CREATE TABLE IF NOT EXISTS households (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  invite_code TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS members (
  user_id INTEGER PRIMARY KEY REFERENCES users (id) ON DELETE CASCADE,
  household_id INTEGER NOT NULL REFERENCES households (id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('owner', 'member')),
  joined_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_members_household ON members (household_id, joined_at);

CREATE TABLE IF NOT EXISTS sync_seq (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  value INTEGER NOT NULL
);

INSERT OR IGNORE INTO sync_seq (id, value) VALUES (1, 0);

CREATE TABLE IF NOT EXISTS sync_supplies (
  household_id INTEGER NOT NULL REFERENCES households (id) ON DELETE CASCADE,
  uid TEXT NOT NULL,
  name_key TEXT NOT NULL,
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  seq INTEGER NOT NULL,
  PRIMARY KEY (household_id, uid)
);

CREATE INDEX IF NOT EXISTS idx_sync_supplies_seq ON sync_supplies (household_id, seq);
CREATE INDEX IF NOT EXISTS idx_sync_supplies_name ON sync_supplies (household_id, name_key);

CREATE TABLE IF NOT EXISTS sync_history (
  household_id INTEGER NOT NULL REFERENCES households (id) ON DELETE CASCADE,
  uid TEXT NOT NULL,
  supply_uid TEXT NOT NULL,
  supply_name TEXT NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('added', 'used')),
  amount INTEGER NOT NULL CHECK (amount > 0),
  unit TEXT NOT NULL,
  source TEXT NOT NULL CHECK (source IN ('create', 'edit', 'adjust')),
  created_at TEXT NOT NULL,
  user_id INTEGER REFERENCES users (id) ON DELETE SET NULL,
  seq INTEGER NOT NULL,
  PRIMARY KEY (household_id, uid)
);

CREATE INDEX IF NOT EXISTS idx_sync_history_seq ON sync_history (household_id, seq);

CREATE TABLE IF NOT EXISTS sync_shopping (
  household_id INTEGER NOT NULL REFERENCES households (id) ON DELETE CASCADE,
  uid TEXT NOT NULL,
  data TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  deleted_at TEXT,
  seq INTEGER NOT NULL,
  PRIMARY KEY (household_id, uid)
);

CREATE INDEX IF NOT EXISTS idx_sync_shopping_seq ON sync_shopping (household_id, seq);

CREATE TABLE IF NOT EXISTS sync_aliases (
  household_id INTEGER NOT NULL REFERENCES households (id) ON DELETE CASCADE,
  uid TEXT NOT NULL,
  target_uid TEXT NOT NULL,
  seq INTEGER NOT NULL,
  PRIMARY KEY (household_id, uid)
);

CREATE INDEX IF NOT EXISTS idx_sync_aliases_seq ON sync_aliases (household_id, seq);
`;

module.exports = { familySchema };
