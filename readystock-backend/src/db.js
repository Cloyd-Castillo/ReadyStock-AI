const fs = require('fs');
const path = require('path');
const { DatabaseSync } = require('node:sqlite');
const { familySchema } = require('./family/schema');

const schema = `
CREATE TABLE IF NOT EXISTS supplies (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL CHECK (length(trim(name)) BETWEEN 1 AND 100),
  category TEXT NOT NULL CHECK (category IN ('Disaster Kit', 'Food', 'Medical', 'Tools', 'Others')),
  quantity INTEGER NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  unit TEXT NOT NULL CHECK (unit IN ('Supply', 'Pieces', 'Packs', 'Bottles', 'Cans', 'Boxes', 'Kits', 'Sacks')),
  priority TEXT NOT NULL CHECK (priority IN ('Essential', 'Important', 'Others')),
  min_stock INTEGER CHECK (min_stock IS NULL OR min_stock >= 0),
  expiry_date TEXT CHECK (expiry_date IS NULL OR expiry_date GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'),
  notes TEXT NOT NULL DEFAULT '',
  icon TEXT NOT NULL DEFAULT 'default' CHECK (icon IN ('rice', 'medical', 'tools', 'water', 'default')),
  created_at TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE UNIQUE INDEX IF NOT EXISTS idx_supplies_name ON supplies (lower(name));
CREATE INDEX IF NOT EXISTS idx_supplies_category ON supplies (category);

CREATE TABLE IF NOT EXISTS usage_history (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  supply_id INTEGER REFERENCES supplies (id) ON DELETE SET NULL,
  supply_name TEXT NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('added', 'used')),
  amount INTEGER NOT NULL CHECK (amount > 0),
  unit TEXT NOT NULL,
  title TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_history_created ON usage_history (created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_history_supply ON usage_history (supply_id);

CREATE TABLE IF NOT EXISTS notifications (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  supply_id INTEGER REFERENCES supplies (id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('low', 'out', 'available', 'expiry')),
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  dedupe_key TEXT UNIQUE,
  dismissed INTEGER NOT NULL DEFAULT 0 CHECK (dismissed IN (0, 1)),
  created_at TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_notifications_active ON notifications (dismissed, created_at DESC, id DESC);

CREATE TABLE IF NOT EXISTS settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

INSERT OR IGNORE INTO settings (key, value) VALUES ('notifications_enabled', 'true');
INSERT OR IGNORE INTO settings (key, value) VALUES ('language', 'English');
`;

function openDatabase(dbPath) {
  if (dbPath !== ':memory:') {
    fs.mkdirSync(path.dirname(dbPath), { recursive: true });
  }
  const raw = new DatabaseSync(dbPath);
  raw.exec('PRAGMA journal_mode = WAL');
  raw.exec('PRAGMA foreign_keys = ON');
  raw.exec('PRAGMA busy_timeout = 5000');
  raw.exec(schema);
  raw.exec(familySchema);

  let depth = 0;

  function transaction(fn) {
    return (...args) => {
      if (depth > 0) {
        return fn(...args);
      }
      raw.exec('BEGIN IMMEDIATE');
      depth += 1;
      try {
        const result = fn(...args);
        raw.exec('COMMIT');
        return result;
      } catch (err) {
        try {
          raw.exec('ROLLBACK');
        } catch (rollbackErr) {
          console.error(rollbackErr);
        }
        throw err;
      } finally {
        depth -= 1;
      }
    };
  }

  return {
    prepare: (sql) => raw.prepare(sql),
    exec: (sql) => raw.exec(sql),
    close: () => raw.close(),
    transaction,
  };
}

module.exports = { openDatabase };
