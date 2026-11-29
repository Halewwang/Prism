-- Prism Pro License & 7-day Trial Schema (Cloudflare D1 / SQLite)

CREATE TABLE IF NOT EXISTS licenses (
  id TEXT PRIMARY KEY,
  code_hash TEXT NOT NULL UNIQUE,
  code_masked TEXT NOT NULL,
  plan TEXT NOT NULL DEFAULT 'pro_lifetime',
  max_devices INTEGER NOT NULL DEFAULT 2,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'revoked')),
  channel TEXT NOT NULL DEFAULT 'manual',
  note TEXT,
  created_at INTEGER NOT NULL,
  revoked_at INTEGER
);

CREATE TABLE IF NOT EXISTS activations (
  id TEXT PRIMARY KEY,
  license_id TEXT NOT NULL,
  device_hash TEXT NOT NULL,
  device_name TEXT,
  activated_at INTEGER NOT NULL,
  deactivated_at INTEGER,
  FOREIGN KEY (license_id) REFERENCES licenses(id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_activations_license_active
  ON activations(license_id, deactivated_at);

CREATE INDEX IF NOT EXISTS idx_activations_license_device
  ON activations(license_id, device_hash, deactivated_at);

CREATE TABLE IF NOT EXISTS trials (
  device_hash TEXT PRIMARY KEY,
  started_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL
);
