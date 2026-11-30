export type TicketKind = "trial" | "lifetime";

export type ProFeatureID = "pro_all" | "link_preview";

export interface LicenseTicketPayload {
  version: 1;
  kind: TicketKind;
  features: ProFeatureID[];
  deviceHash: string;
  issuedAt: number; // Unix epoch seconds
  expiresAt: number | null; // Unix epoch seconds for trial; null for lifetime
  licenseMasked: string | null;
  maxDevices: number;
  activeDevices: number;
}

export interface SignedLicenseTicket {
  payload: LicenseTicketPayload;
  signature: string; // Base64URL (no padding) of raw 64-byte Ed25519 signature
}

export interface LicenseRecord {
  id: string;
  codeHash: string;
  codeMasked: string;
  plan: string;
  maxDevices: number;
  status: "active" | "revoked";
  channel: string;
  note: string | null;
  createdAt: number;
  revokedAt: number | null;
  externalLicenseId?: string | null;
  externalPaymentId?: string | null;
}

export interface ActivationRecord {
  id: string;
  licenseId: string;
  deviceHash: string;
  deviceName: string | null;
  activatedAt: number;
  deactivatedAt: number | null;
}

export interface TrialRecord {
  deviceHash: string;
  startedAt: number;
  expiresAt: number;
}

export interface RateLimitBinding {
  limit(options: { key: string }): Promise<{ success: boolean }>;
}

export interface WorkerEnv {
  DB?: D1Database;
  LICENSE_SIGNING_PRIVATE_KEY_BASE64: string;
  ADMIN_TOKEN: string;
  DODO_WEBHOOK_SECRET?: string;
  DEFAULT_MAX_DEVICES?: string;
  TRIAL_DAYS?: string;
  TRIAL_RATE_LIMITER?: RateLimitBinding;
  LICENSE_RATE_LIMITER?: RateLimitBinding;
  ADMIN_RATE_LIMITER?: RateLimitBinding;
}

export interface D1Result<T = Record<string, unknown>> {
  results: T[];
  success: boolean;
  meta?: { changes?: number };
}

export interface D1Database {
  prepare(query: string): D1PreparedStatement;
  batch<T = Record<string, unknown>>(statements: D1PreparedStatement[]): Promise<Array<D1Result<T>>>;
}

export interface D1PreparedStatement {
  bind(...values: unknown[]): D1PreparedStatement;
  first<T = Record<string, unknown>>(): Promise<T | null>;
  all<T = Record<string, unknown>>(): Promise<{ results: T[] }>;
  run(): Promise<{ success: boolean; meta?: { changes?: number } }>;
}
