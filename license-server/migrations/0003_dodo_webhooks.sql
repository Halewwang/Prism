-- Dodo Payments webhook synchronization & idempotency support

ALTER TABLE licenses ADD COLUMN external_license_id TEXT;
ALTER TABLE licenses ADD COLUMN external_payment_id TEXT;

CREATE INDEX IF NOT EXISTS idx_licenses_external_payment
  ON licenses(external_payment_id);

CREATE INDEX IF NOT EXISTS idx_licenses_external_license
  ON licenses(external_license_id);

CREATE TABLE IF NOT EXISTS webhook_events (
  event_id TEXT PRIMARY KEY,
  provider TEXT NOT NULL,
  event_type TEXT NOT NULL,
  processed_at INTEGER NOT NULL
);
