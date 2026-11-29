-- Prevent duplicate active activations for the same (license_id, device_hash)
-- under concurrent /v1/licenses/activate requests.

CREATE UNIQUE INDEX IF NOT EXISTS uq_activations_license_device_active
  ON activations(license_id, device_hash)
  WHERE deactivated_at IS NULL;
