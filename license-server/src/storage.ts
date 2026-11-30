import type {
  ActivationRecord,
  D1Database,
  D1PreparedStatement,
  LicenseRecord,
  TrialRecord,
} from "./types.ts";

export type ActivateDeviceResult =
  | { outcome: "activated" | "already_active"; activeDevices: number; maxDevices: number }
  | { outcome: "license_revoked" }
  | { outcome: "license_not_found" }
  | { outcome: "device_limit_reached"; activeDevices: number; maxDevices: number };

export interface LicenseStorage {
  createLicense(record: LicenseRecord): Promise<void>;
  createLicensesBatch(records: LicenseRecord[]): Promise<void>;
  upsertExternalLicense(record: LicenseRecord): Promise<void>;
  findLicenseByCodeHash(codeHash: string): Promise<LicenseRecord | null>;
  revokeLicenseByCodeHash(codeHash: string, revokedAt: number): Promise<boolean>;
  revokeLicensesByExternalPaymentId(externalPaymentId: string, revokedAt: number): Promise<number>;

  listActiveActivations(licenseId: string): Promise<ActivationRecord[]>;
  activateDevice(record: ActivationRecord): Promise<ActivateDeviceResult>;
  deactivateActivation(licenseId: string, deviceHash: string, deactivatedAt: number): Promise<boolean>;

  findTrial(deviceHash: string): Promise<TrialRecord | null>;
  getOrCreateTrial(record: TrialRecord): Promise<TrialRecord>;

  hasProcessedWebhookEvent(eventId: string): Promise<boolean>;
  recordWebhookEvent(eventId: string, provider: string, eventType: string, processedAt: number): Promise<void>;
}

interface LicenseRow {
  id: string;
  code_hash: string;
  code_masked: string;
  plan: string;
  max_devices: number;
  status: "active" | "revoked";
  channel: string;
  note: string | null;
  created_at: number;
  revoked_at: number | null;
  external_license_id?: string | null;
  external_payment_id?: string | null;
}

interface LicenseStatusRow {
  status: "active" | "revoked";
  max_devices: number;
}

interface ActivationRow {
  id: string;
  license_id: string;
  device_hash: string;
  device_name: string | null;
  activated_at: number;
  deactivated_at: number | null;
}

interface ActiveDeviceHashRow {
  device_hash: string;
}

interface TrialRow {
  device_hash: string;
  started_at: number;
  expires_at: number;
}

// SQLite/D1 allows up to 100 bound parameters per statement; licenses has 10 columns.
const LICENSE_BATCH_CHUNK_SIZE = 10;

export class D1LicenseStorage implements LicenseStorage {
  private readonly db: D1Database;

  constructor(db: D1Database) {
    this.db = db;
  }

  async createLicense(record: LicenseRecord): Promise<void> {
    await this.createLicensesBatch([record]);
  }

  async createLicensesBatch(records: LicenseRecord[]): Promise<void> {
    if (records.length === 0) return;

    const statements: D1PreparedStatement[] = [];
    for (let offset = 0; offset < records.length; offset += LICENSE_BATCH_CHUNK_SIZE) {
      const chunk = records.slice(offset, offset + LICENSE_BATCH_CHUNK_SIZE);
      const placeholders = chunk.map(() => "(?, ?, ?, ?, ?, ?, ?, ?, ?, ?)").join(", ");
      const params: unknown[] = [];
      for (const record of chunk) {
        params.push(
          record.id,
          record.codeHash,
          record.codeMasked,
          record.plan,
          record.maxDevices,
          record.status,
          record.channel,
          record.note,
          record.createdAt,
          record.revokedAt
        );
      }
      statements.push(
        this.db
          .prepare(
            `INSERT INTO licenses (id, code_hash, code_masked, plan, max_devices, status, channel, note, created_at, revoked_at)
             VALUES ${placeholders}`
          )
          .bind(...params)
      );
    }

    // D1 executes batch() atomically inside an implicit SQLite transaction.
    await this.db.batch(statements);
  }

  async upsertExternalLicense(record: LicenseRecord): Promise<void> {
    await this.db
      .prepare(
        `INSERT INTO licenses (id, code_hash, code_masked, plan, max_devices, status, channel, note, created_at, revoked_at, external_license_id, external_payment_id)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(code_hash) DO UPDATE SET
           max_devices = excluded.max_devices,
           external_license_id = COALESCE(excluded.external_license_id, licenses.external_license_id),
           external_payment_id = COALESCE(excluded.external_payment_id, licenses.external_payment_id)`
      )
      .bind(
        record.id,
        record.codeHash,
        record.codeMasked,
        record.plan,
        record.maxDevices,
        record.status,
        record.channel,
        record.note,
        record.createdAt,
        record.revokedAt,
        record.externalLicenseId ?? null,
        record.externalPaymentId ?? null
      )
      .run();
  }

  async findLicenseByCodeHash(codeHash: string): Promise<LicenseRecord | null> {
    const row = await this.db
      .prepare(`SELECT * FROM licenses WHERE code_hash = ? LIMIT 1`)
      .bind(codeHash)
      .first<LicenseRow>();
    if (!row) return null;
    return {
      id: row.id,
      codeHash: row.code_hash,
      codeMasked: row.code_masked,
      plan: row.plan,
      maxDevices: Number(row.max_devices),
      status: row.status,
      channel: row.channel,
      note: row.note,
      createdAt: Number(row.created_at),
      revokedAt: row.revoked_at === null ? null : Number(row.revoked_at),
      externalLicenseId: row.external_license_id ?? null,
      externalPaymentId: row.external_payment_id ?? null,
    };
  }

  async revokeLicenseByCodeHash(codeHash: string, revokedAt: number): Promise<boolean> {
    const result = await this.db
      .prepare(
        `UPDATE licenses
         SET status = 'revoked', revoked_at = COALESCE(revoked_at, ?)
         WHERE code_hash = ?`
      )
      .bind(revokedAt, codeHash)
      .run();
    return (result.meta?.changes ?? 0) > 0;
  }

  async revokeLicensesByExternalPaymentId(externalPaymentId: string, revokedAt: number): Promise<number> {
    const result = await this.db
      .prepare(
        `UPDATE licenses
         SET status = 'revoked', revoked_at = COALESCE(revoked_at, ?)
         WHERE external_payment_id = ? AND status != 'revoked'`
      )
      .bind(revokedAt, externalPaymentId)
      .run();
    return result.meta?.changes ?? 0;
  }

  async listActiveActivations(licenseId: string): Promise<ActivationRecord[]> {
    const { results } = await this.db
      .prepare(`SELECT * FROM activations WHERE license_id = ? AND deactivated_at IS NULL ORDER BY activated_at ASC`)
      .bind(licenseId)
      .all<ActivationRow>();
    return results.map((row) => ({
      id: row.id,
      licenseId: row.license_id,
      deviceHash: row.device_hash,
      deviceName: row.device_name,
      activatedAt: Number(row.activated_at),
      deactivatedAt: row.deactivated_at === null ? null : Number(row.deactivated_at),
    }));
  }

  async activateDevice(record: ActivationRecord): Promise<ActivateDeviceResult> {
    const insertStmt = this.db
      .prepare(
        `INSERT OR IGNORE INTO activations (id, license_id, device_hash, device_name, activated_at, deactivated_at)
         SELECT ?, ?, ?, ?, ?, NULL
         WHERE EXISTS (SELECT 1 FROM licenses WHERE id = ? AND status = 'active')
           AND NOT EXISTS (
             SELECT 1 FROM activations
             WHERE license_id = ? AND device_hash = ? AND deactivated_at IS NULL
           )
           AND (
             SELECT COUNT(*) FROM activations
             WHERE license_id = ? AND deactivated_at IS NULL
           ) < (SELECT max_devices FROM licenses WHERE id = ?)`
      )
      .bind(
        record.id,
        record.licenseId,
        record.deviceHash,
        record.deviceName,
        record.activatedAt,
        record.licenseId,
        record.licenseId,
        record.deviceHash,
        record.licenseId,
        record.licenseId
      );

    const licenseStmt = this.db
      .prepare(`SELECT status, max_devices FROM licenses WHERE id = ? LIMIT 1`)
      .bind(record.licenseId);

    const activeStmt = this.db
      .prepare(`SELECT device_hash FROM activations WHERE license_id = ? AND deactivated_at IS NULL`)
      .bind(record.licenseId);

    const [insertRes, licenseRes, activeRes] = await this.db.batch([insertStmt, licenseStmt, activeStmt]);
    const licenseRow = (licenseRes?.results?.[0] as unknown as LicenseStatusRow | undefined) ?? null;
    if (!licenseRow) {
      return { outcome: "license_not_found" };
    }
    if (licenseRow.status === "revoked") {
      return { outcome: "license_revoked" };
    }

    const activeRows = (activeRes?.results as unknown as ActiveDeviceHashRow[] | undefined) ?? [];
    const maxDevices = Number(licenseRow.max_devices);
    const activeDevices = activeRows.length;
    const isActiveNow = activeRows.some((row) => row.device_hash === record.deviceHash);

    if (isActiveNow) {
      return {
        outcome: (insertRes?.meta?.changes ?? 0) > 0 ? "activated" : "already_active",
        activeDevices,
        maxDevices,
      };
    }

    return {
      outcome: "device_limit_reached",
      activeDevices,
      maxDevices,
    };
  }

  async deactivateActivation(
    licenseId: string,
    deviceHash: string,
    deactivatedAt: number
  ): Promise<boolean> {
    const result = await this.db
      .prepare(
        `UPDATE activations
         SET deactivated_at = ?
         WHERE license_id = ? AND device_hash = ? AND deactivated_at IS NULL`
      )
      .bind(deactivatedAt, licenseId, deviceHash)
      .run();
    return (result.meta?.changes ?? 0) > 0;
  }

  async findTrial(deviceHash: string): Promise<TrialRecord | null> {
    const row = await this.db
      .prepare(`SELECT * FROM trials WHERE device_hash = ? LIMIT 1`)
      .bind(deviceHash)
      .first<TrialRow>();
    if (!row) return null;
    return {
      deviceHash: row.device_hash,
      startedAt: Number(row.started_at),
      expiresAt: Number(row.expires_at),
    };
  }

  async getOrCreateTrial(record: TrialRecord): Promise<TrialRecord> {
    const insertStmt = this.db
      .prepare(`INSERT OR IGNORE INTO trials (device_hash, started_at, expires_at) VALUES (?, ?, ?)`)
      .bind(record.deviceHash, record.startedAt, record.expiresAt);
    const selectStmt = this.db
      .prepare(`SELECT device_hash, started_at, expires_at FROM trials WHERE device_hash = ? LIMIT 1`)
      .bind(record.deviceHash);

    const [, selectRes] = await this.db.batch([insertStmt, selectStmt]);
    const row = selectRes?.results?.[0] as unknown as TrialRow | undefined;
    if (!row) {
      throw new Error("Failed to read trial record after insert.");
    }
    return {
      deviceHash: row.device_hash,
      startedAt: Number(row.started_at),
      expiresAt: Number(row.expires_at),
    };
  }

  async hasProcessedWebhookEvent(eventId: string): Promise<boolean> {
    const row = await this.db
      .prepare(`SELECT event_id FROM webhook_events WHERE event_id = ? LIMIT 1`)
      .bind(eventId)
      .first<{ event_id: string }>();
    return row !== null;
  }

  async recordWebhookEvent(
    eventId: string,
    provider: string,
    eventType: string,
    processedAt: number
  ): Promise<void> {
    await this.db
      .prepare(
        `INSERT OR IGNORE INTO webhook_events (event_id, provider, event_type, processed_at)
         VALUES (?, ?, ?, ?)`
      )
      .bind(eventId, provider, eventType, processedAt)
      .run();
  }
}

export class InMemoryLicenseStorage implements LicenseStorage {
  private readonly licenses = new Map<string, LicenseRecord>();
  private readonly licensesById = new Map<string, LicenseRecord>();
  private readonly activations: ActivationRecord[] = [];
  private readonly trials = new Map<string, TrialRecord>();
  private readonly webhookEvents = new Set<string>();

  async createLicense(record: LicenseRecord): Promise<void> {
    await this.createLicensesBatch([record]);
  }

  async createLicensesBatch(records: LicenseRecord[]): Promise<void> {
    const pendingHashes = new Set<string>();
    for (const record of records) {
      if (this.licenses.has(record.codeHash) || pendingHashes.has(record.codeHash)) {
        throw new Error("Duplicate license code hash");
      }
      pendingHashes.add(record.codeHash);
    }
    for (const record of records) {
      const copy = { ...record };
      this.licenses.set(copy.codeHash, copy);
      this.licensesById.set(copy.id, copy);
    }
  }

  async upsertExternalLicense(record: LicenseRecord): Promise<void> {
    const existing = this.licenses.get(record.codeHash);
    if (existing) {
      existing.maxDevices = record.maxDevices;
      existing.externalLicenseId = record.externalLicenseId ?? existing.externalLicenseId ?? null;
      existing.externalPaymentId = record.externalPaymentId ?? existing.externalPaymentId ?? null;
      return;
    }
    const copy = { ...record };
    this.licenses.set(copy.codeHash, copy);
    this.licensesById.set(copy.id, copy);
  }

  async findLicenseByCodeHash(codeHash: string): Promise<LicenseRecord | null> {
    const found = this.licenses.get(codeHash);
    return found ? { ...found } : null;
  }

  async revokeLicenseByCodeHash(codeHash: string, revokedAt: number): Promise<boolean> {
    const found = this.licenses.get(codeHash);
    if (!found) return false;
    found.status = "revoked";
    found.revokedAt = found.revokedAt ?? revokedAt;
    return true;
  }

  async revokeLicensesByExternalPaymentId(externalPaymentId: string, revokedAt: number): Promise<number> {
    let count = 0;
    for (const license of this.licenses.values()) {
      if (license.externalPaymentId === externalPaymentId && license.status !== "revoked") {
        license.status = "revoked";
        license.revokedAt = license.revokedAt ?? revokedAt;
        count += 1;
      }
    }
    return count;
  }

  async listActiveActivations(licenseId: string): Promise<ActivationRecord[]> {
    return this.activations
      .filter((a) => a.licenseId === licenseId && a.deactivatedAt === null)
      .map((a) => ({ ...a }));
  }

  async activateDevice(record: ActivationRecord): Promise<ActivateDeviceResult> {
    const license = this.licensesById.get(record.licenseId);
    if (!license) {
      return { outcome: "license_not_found" };
    }
    if (license.status === "revoked") {
      return { outcome: "license_revoked" };
    }

    const active = this.activations.filter(
      (a) => a.licenseId === record.licenseId && a.deactivatedAt === null
    );
    const existing = active.find((a) => a.deviceHash === record.deviceHash);
    if (existing) {
      return {
        outcome: "already_active",
        activeDevices: active.length,
        maxDevices: license.maxDevices,
      };
    }

    if (active.length >= license.maxDevices) {
      return {
        outcome: "device_limit_reached",
        activeDevices: active.length,
        maxDevices: license.maxDevices,
      };
    }

    this.activations.push({ ...record, deactivatedAt: null });
    return {
      outcome: "activated",
      activeDevices: active.length + 1,
      maxDevices: license.maxDevices,
    };
  }

  async deactivateActivation(
    licenseId: string,
    deviceHash: string,
    deactivatedAt: number
  ): Promise<boolean> {
    let changed = false;
    for (const activation of this.activations) {
      if (
        activation.licenseId === licenseId &&
        activation.deviceHash === deviceHash &&
        activation.deactivatedAt === null
      ) {
        activation.deactivatedAt = deactivatedAt;
        changed = true;
      }
    }
    return changed;
  }

  async findTrial(deviceHash: string): Promise<TrialRecord | null> {
    const found = this.trials.get(deviceHash);
    return found ? { ...found } : null;
  }

  async getOrCreateTrial(record: TrialRecord): Promise<TrialRecord> {
    const existing = this.trials.get(record.deviceHash);
    if (existing) {
      return { ...existing };
    }
    const copy = { ...record };
    this.trials.set(copy.deviceHash, copy);
    return { ...copy };
  }

  async hasProcessedWebhookEvent(eventId: string): Promise<boolean> {
    return this.webhookEvents.has(eventId);
  }

  async recordWebhookEvent(
    eventId: string,
    _provider: string,
    _eventType: string,
    _processedAt: number
  ): Promise<void> {
    this.webhookEvents.add(eventId);
  }
}
