import {
  generateLicenseCode,
  hashLicenseCode,
  isValidDeviceHash,
  isValidLicenseCodeFormat,
  maskLicenseCode,
  normalizeLicenseCode,
} from "./codes.ts";
import { signTicket } from "./crypto.ts";
import { parseDodoWebhookEvent, verifyStandardWebhook } from "./dodo.ts";
import type { LicenseStorage } from "./storage.ts";
import type { LicenseRecord, LicenseTicketPayload, ProFeatureID, RateLimitBinding, WorkerEnv } from "./types.ts";

const SECONDS_PER_DAY = 86_400;
const MAX_REQUEST_BODY_BYTES = 8 * 1024;
const MAX_WEBHOOK_BODY_BYTES = 64 * 1024;
// 200 licenses = 20 multi-row INSERT statements (10 rows/stmt), staying well under D1 Free Tier's 50-query limit.
const MAX_BATCH_GENERATE_COUNT = 200;
const GRANTED_PRO_FEATURES: ProFeatureID[] = ["pro_all", "link_preview"];

type RateLimitBucket = "trial" | "license" | "admin";

const FALLBACK_RATE_LIMITS: Record<RateLimitBucket, { limit: number; windowSeconds: number }> = {
  trial: { limit: 5, windowSeconds: 60 },
  license: { limit: 20, windowSeconds: 60 },
  admin: { limit: 10, windowSeconds: 60 },
};

export interface FallbackRateLimiter {
  check(bucket: RateLimitBucket, key: string, nowSeconds: number): { allowed: boolean; retryAfterSeconds: number };
}

export class InMemorySlidingWindowRateLimiter implements FallbackRateLimiter {
  private readonly entries = new Map<string, number[]>();
  private readonly maxKeys: number;

  constructor(maxKeys = 4096) {
    this.maxKeys = maxKeys;
  }

  check(bucket: RateLimitBucket, key: string, nowSeconds: number): { allowed: boolean; retryAfterSeconds: number } {
    const config = FALLBACK_RATE_LIMITS[bucket];
    const compositeKey = `${bucket}:${key}`;
    const cutoff = nowSeconds - config.windowSeconds;

    let timestamps = this.entries.get(compositeKey);
    if (timestamps) {
      timestamps = timestamps.filter((t) => t > cutoff);
      if (timestamps.length === 0) {
        this.entries.delete(compositeKey);
      }
    }

    if (timestamps && timestamps.length >= config.limit) {
      this.entries.set(compositeKey, timestamps);
      const oldest = timestamps[0];
      const retryAfterSeconds = Math.max(1, oldest + config.windowSeconds - nowSeconds);
      return { allowed: false, retryAfterSeconds };
    }

    if (!this.entries.has(compositeKey) && this.entries.size >= this.maxKeys) {
      // Evict oldest map entry to keep isolate memory bounded under random-IP floods.
      const firstKey = this.entries.keys().next().value;
      if (firstKey !== undefined) {
        this.entries.delete(firstKey);
      }
    }

    const updated = timestamps ? [...timestamps, nowSeconds] : [nowSeconds];
    this.entries.set(compositeKey, updated);
    return { allowed: true, retryAfterSeconds: 0 };
  }
}

const defaultFallbackRateLimiter = new InMemorySlidingWindowRateLimiter();

function jsonResponse(body: unknown, status = 200, extraHeaders?: Record<string, string>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json; charset=utf-8",
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
      ...extraHeaders,
    },
  });
}

function errorResponse(
  error: string,
  message: string,
  status: number,
  extra?: Record<string, unknown>,
  extraHeaders?: Record<string, string>
): Response {
  return jsonResponse({ error, message, ...extra }, status, extraHeaders);
}

type BodyParseResult =
  | { ok: true; body: Record<string, unknown> }
  | { ok: false; reason: "too_large" | "invalid_json" };

async function readJsonBody(request: Request): Promise<BodyParseResult> {
  const declaredLength = request.headers.get("content-length");
  if (declaredLength !== null) {
    const parsedLength = Number(declaredLength);
    if (Number.isFinite(parsedLength) && parsedLength > MAX_REQUEST_BODY_BYTES) {
      return { ok: false, reason: "too_large" };
    }
  }

  let bytes: Uint8Array;
  if (request.body) {
    const reader = request.body.getReader();
    const chunks: Uint8Array[] = [];
    let total = 0;
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (!value) continue;
        total += value.byteLength;
        if (total > MAX_REQUEST_BODY_BYTES) {
          await reader.cancel();
          return { ok: false, reason: "too_large" };
        }
        chunks.push(value);
      }
    } catch {
      return { ok: false, reason: "invalid_json" };
    }
    bytes = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
  } else {
    try {
      const buffer = await request.arrayBuffer();
      if (buffer.byteLength > MAX_REQUEST_BODY_BYTES) {
        return { ok: false, reason: "too_large" };
      }
      bytes = new Uint8Array(buffer);
    } catch {
      return { ok: false, reason: "invalid_json" };
    }
  }

  const text = new TextDecoder().decode(bytes);
  if (!text.trim()) {
    return { ok: true, body: {} };
  }
  try {
    const parsed = JSON.parse(text);
    if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
      return { ok: true, body: parsed as Record<string, unknown> };
    }
    return { ok: false, reason: "invalid_json" };
  } catch {
    return { ok: false, reason: "invalid_json" };
  }
}

async function constantTimeEqual(a: string, b: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [aDigest, bDigest] = await Promise.all([
    crypto.subtle.digest("SHA-256", encoder.encode(a)),
    crypto.subtle.digest("SHA-256", encoder.encode(b)),
  ]);
  const aBytes = new Uint8Array(aDigest);
  const bBytes = new Uint8Array(bDigest);
  let diff = 0;
  for (let i = 0; i < aBytes.length; i++) {
    diff |= aBytes[i] ^ bBytes[i];
  }
  return diff === 0;
}

async function isAuthorizedAdmin(request: Request, env: WorkerEnv): Promise<boolean> {
  if (!env.ADMIN_TOKEN || env.ADMIN_TOKEN.length < 16) return false;
  const auth = request.headers.get("authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return false;
  const token = auth.slice("Bearer ".length).trim();
  if (!token) return false;
  return constantTimeEqual(token, env.ADMIN_TOKEN);
}

function resolveClientKey(request: Request): string {
  const cfIp = request.headers.get("cf-connecting-ip")?.trim();
  if (cfIp) return cfIp;
  const forwarded = request.headers.get("x-forwarded-for")?.split(",")[0]?.trim();
  if (forwarded) return forwarded;
  return "unknown";
}

function bindingForBucket(env: WorkerEnv, bucket: RateLimitBucket): RateLimitBinding | undefined {
  switch (bucket) {
    case "trial":
      return env.TRIAL_RATE_LIMITER;
    case "license":
      return env.LICENSE_RATE_LIMITER;
    case "admin":
      return env.ADMIN_RATE_LIMITER;
  }
}

async function enforceRateLimit(
  request: Request,
  env: WorkerEnv,
  bucket: RateLimitBucket,
  nowSeconds: number,
  fallbackLimiter: FallbackRateLimiter
): Promise<Response | null> {
  const key = `${bucket}:${resolveClientKey(request)}`;
  const binding = bindingForBucket(env, bucket);
  if (binding) {
    const result = await binding.limit({ key });
    if (!result.success) {
      return errorResponse(
        "rate_limited",
        "Too many requests. Please try again later.",
        429,
        undefined,
        { "retry-after": String(FALLBACK_RATE_LIMITS[bucket].windowSeconds) }
      );
    }
    return null;
  }

  const fallbackResult = fallbackLimiter.check(bucket, resolveClientKey(request), nowSeconds);
  if (!fallbackResult.allowed) {
    return errorResponse(
      "rate_limited",
      "Too many requests. Please try again later.",
      429,
      undefined,
      { "retry-after": String(fallbackResult.retryAfterSeconds) }
    );
  }
  return null;
}

function rateLimitBucketForPath(path: string): RateLimitBucket | null {
  if (path === "/v1/trial/start") return "trial";
  if (path === "/v1/licenses/activate" || path === "/v1/licenses/deactivate") return "license";
  if (path === "/v1/admin/licenses/generate" || path === "/v1/admin/licenses/revoke") return "admin";
  return null;
}

async function readBoundedText(
  request: Request,
  maxBytes: number
): Promise<{ ok: true; text: string } | { ok: false; reason: "too_large" | "invalid_body" }> {
  const declaredLength = request.headers.get("content-length");
  if (declaredLength !== null) {
    const parsedLength = Number(declaredLength);
    if (Number.isFinite(parsedLength) && parsedLength > maxBytes) {
      return { ok: false, reason: "too_large" };
    }
  }

  let bytes: Uint8Array;
  if (request.body) {
    const reader = request.body.getReader();
    const chunks: Uint8Array[] = [];
    let total = 0;
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (!value) continue;
        total += value.byteLength;
        if (total > maxBytes) {
          await reader.cancel();
          return { ok: false, reason: "too_large" };
        }
        chunks.push(value);
      }
    } catch {
      return { ok: false, reason: "invalid_body" };
    }
    bytes = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
  } else {
    try {
      const buffer = await request.arrayBuffer();
      if (buffer.byteLength > maxBytes) {
        return { ok: false, reason: "too_large" };
      }
      bytes = new Uint8Array(buffer);
    } catch {
      return { ok: false, reason: "invalid_body" };
    }
  }

  return { ok: true, text: new TextDecoder().decode(bytes) };
}

async function handleDodoWebhook(
  request: Request,
  env: WorkerEnv,
  storage: LicenseStorage,
  now: number,
  defaultMaxDevices: number
): Promise<Response> {
  if (!env.DODO_WEBHOOK_SECRET) {
    return errorResponse("webhook_not_configured", "Dodo webhook secret is not configured.", 500);
  }
  const raw = await readBoundedText(request, MAX_WEBHOOK_BODY_BYTES);
  if (!raw.ok) {
    if (raw.reason === "too_large") {
      return errorResponse("payload_too_large", "Webhook body exceeds maximum allowed size.", 413);
    }
    return errorResponse("invalid_json", "Invalid webhook body.", 400);
  }

  const webhookId = request.headers.get("webhook-id") ?? "";
  const webhookTimestamp = request.headers.get("webhook-timestamp") ?? "";
  const webhookSignature = request.headers.get("webhook-signature") ?? "";

  const verified = await verifyStandardWebhook({
    secret: env.DODO_WEBHOOK_SECRET,
    webhookId,
    webhookTimestamp,
    webhookSignature,
    rawBody: raw.text,
    nowSeconds: now,
  });
  if (!verified) {
    return errorResponse("invalid_webhook_signature", "Webhook signature verification failed.", 401);
  }

  const event = parseDodoWebhookEvent(raw.text);
  if (!event) {
    return errorResponse("invalid_json", "Invalid webhook JSON payload.", 400);
  }

  if (await storage.hasProcessedWebhookEvent(webhookId)) {
    return jsonResponse({ ok: true, duplicate: true, eventType: event.type });
  }

  if (event.type === "license_key.created") {
    const rawKey = typeof event.data.key === "string" ? event.data.key : "";
    const normalizedKey = normalizeLicenseCode(rawKey);
    if (!isValidLicenseCodeFormat(normalizedKey)) {
      return errorResponse("invalid_license_key", "Received license key format is invalid.", 400);
    }
    const codeHash = await hashLicenseCode(normalizedKey);
    const masked = maskLicenseCode(normalizedKey);
    const rawLimit =
      typeof event.data.activations_limit === "number" && event.data.activations_limit > 0
        ? Math.floor(event.data.activations_limit)
        : defaultMaxDevices;
    const maxDevices = Math.min(Math.max(rawLimit, 1), 10);
    const externalLicenseId = typeof event.data.id === "string" ? event.data.id : null;
    const externalPaymentId = typeof event.data.payment_id === "string" ? event.data.payment_id : null;
    const customerId = typeof event.data.customer_id === "string" ? event.data.customer_id : null;
    const isRevoked = event.data.status === "disabled" || event.data.status === "expired";

    await storage.upsertExternalLicense({
      id: crypto.randomUUID(),
      codeHash,
      codeMasked: masked,
      plan: "pro_lifetime",
      maxDevices,
      status: isRevoked ? "revoked" : "active",
      channel: "dodo",
      note: customerId ? `dodo:${customerId}` : "dodo",
      createdAt: now,
      revokedAt: isRevoked ? now : null,
      externalLicenseId,
      externalPaymentId,
    });
    await storage.recordWebhookEvent(webhookId, "dodo", event.type, now);
    return jsonResponse({ ok: true, synced: true, masked, maxDevices });
  }

  if (event.type === "refund.succeeded" || event.type === "dispute.opened") {
    const paymentId =
      typeof event.data.payment_id === "string"
        ? event.data.payment_id
        : typeof event.data.id === "string"
          ? event.data.id
          : "";
    const revokedCount = paymentId
      ? await storage.revokeLicensesByExternalPaymentId(paymentId, now)
      : 0;
    await storage.recordWebhookEvent(webhookId, "dodo", event.type, now);
    return jsonResponse({ ok: true, eventType: event.type, revokedCount });
  }

  await storage.recordWebhookEvent(webhookId, "dodo", event.type, now);
  return jsonResponse({ ok: true, ignored: true, eventType: event.type });
}

export async function handleRequest(
  request: Request,
  env: WorkerEnv,
  storage: LicenseStorage,
  nowSeconds: () => number = () => Math.floor(Date.now() / 1000),
  fallbackRateLimiter: FallbackRateLimiter = defaultFallbackRateLimiter
): Promise<Response> {
  try {
    return await routeRequest(request, env, storage, nowSeconds, fallbackRateLimiter);
  } catch {
    return errorResponse("internal_error", "An internal server error occurred.", 500);
  }
}

async function routeRequest(
  request: Request,
  env: WorkerEnv,
  storage: LicenseStorage,
  nowSeconds: () => number,
  fallbackRateLimiter: FallbackRateLimiter
): Promise<Response> {
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, "") || "/";

  if (request.method === "GET" && path === "/v1/health") {
    return jsonResponse({ ok: true, service: "prism-license-server" });
  }

  if (request.method !== "POST") {
    return errorResponse("method_not_allowed", "Method not allowed.", 405);
  }

  const now = nowSeconds();
  const defaultMaxDevices = Math.max(1, Number.parseInt(env.DEFAULT_MAX_DEVICES ?? "2", 10) || 2);

  if (path === "/v1/webhooks/dodo") {
    return handleDodoWebhook(request, env, storage, now, defaultMaxDevices);
  }

  const bucket = rateLimitBucketForPath(path);
  if (!bucket) {
    return errorResponse("not_found", "Endpoint not found.", 404);
  }

  const rateLimitedResponse = await enforceRateLimit(request, env, bucket, now, fallbackRateLimiter);
  if (rateLimitedResponse) {
    return rateLimitedResponse;
  }

  // Authenticate admin routes before parsing JSON body or checking signing key.
  if (bucket === "admin") {
    if (!(await isAuthorizedAdmin(request, env))) {
      return errorResponse("unauthorized", "Invalid admin token.", 401);
    }
  }

  const parsedBody = await readJsonBody(request);
  if (!parsedBody.ok) {
    if (parsedBody.reason === "too_large") {
      return errorResponse("payload_too_large", "Request body exceeds the maximum allowed size.", 413);
    }
    return errorResponse("invalid_json", "Request body must be a JSON object.", 400);
  }
  const body = parsedBody.body;

  const trialDays = Math.max(1, Number.parseInt(env.TRIAL_DAYS ?? "7", 10) || 7);

  if (path === "/v1/trial/start") {
    if (!env.LICENSE_SIGNING_PRIVATE_KEY_BASE64) {
      return errorResponse("server_misconfigured", "Signing key is not configured.", 500);
    }

    const deviceHash = typeof body.deviceHash === "string" ? body.deviceHash.trim().toLowerCase() : "";
    if (!isValidDeviceHash(deviceHash)) {
      return errorResponse("invalid_device_hash", "A valid SHA-256 device hash is required.", 400);
    }

    const trial = await storage.getOrCreateTrial({
      deviceHash,
      startedAt: now,
      expiresAt: now + trialDays * SECONDS_PER_DAY,
    });
    if (trial.expiresAt <= now) {
      return errorResponse("trial_already_used", "This Mac has already used its 7-day free trial.", 409, {
        startedAt: trial.startedAt,
        expiresAt: trial.expiresAt,
      });
    }

    const payload: LicenseTicketPayload = {
      version: 1,
      kind: "trial",
      features: GRANTED_PRO_FEATURES,
      deviceHash,
      issuedAt: now,
      expiresAt: trial.expiresAt,
      licenseMasked: null,
      maxDevices: 1,
      activeDevices: 1,
    };
    const ticket = await signTicket(payload, env.LICENSE_SIGNING_PRIVATE_KEY_BASE64);
    return jsonResponse({ ticket });
  }

  if (path === "/v1/licenses/activate") {
    if (!env.LICENSE_SIGNING_PRIVATE_KEY_BASE64) {
      return errorResponse("server_misconfigured", "Signing key is not configured.", 500);
    }

    const rawCode = typeof body.code === "string" ? body.code : "";
    const deviceHash = typeof body.deviceHash === "string" ? body.deviceHash.trim().toLowerCase() : "";
    const deviceName =
      typeof body.deviceName === "string" ? body.deviceName.trim().slice(0, 80) || null : null;

    const normalizedCode = normalizeLicenseCode(rawCode);
    if (!isValidLicenseCodeFormat(normalizedCode)) {
      return errorResponse("invalid_code_format", "Activation code format is invalid.", 400);
    }
    if (!isValidDeviceHash(deviceHash)) {
      return errorResponse("invalid_device_hash", "A valid SHA-256 device hash is required.", 400);
    }

    const codeHash = await hashLicenseCode(normalizedCode);
    const license = await storage.findLicenseByCodeHash(codeHash);
    if (!license) {
      return errorResponse("license_not_found", "Activation code was not found.", 404);
    }
    if (license.status === "revoked") {
      return errorResponse("license_revoked", "This activation code has been revoked.", 403);
    }

    const activation = await storage.activateDevice({
      id: crypto.randomUUID(),
      licenseId: license.id,
      deviceHash,
      deviceName,
      activatedAt: now,
      deactivatedAt: null,
    });

    if (activation.outcome === "license_not_found") {
      return errorResponse("license_not_found", "Activation code was not found.", 404);
    }
    if (activation.outcome === "license_revoked") {
      return errorResponse("license_revoked", "This activation code has been revoked.", 403);
    }
    if (activation.outcome === "device_limit_reached") {
      return errorResponse(
        "device_limit_reached",
        `This license is already active on ${activation.maxDevices} Macs. Deactivate one Mac before activating another.`,
        409,
        { maxDevices: activation.maxDevices, activeDevices: activation.activeDevices }
      );
    }

    const payload: LicenseTicketPayload = {
      version: 1,
      kind: "lifetime",
      features: GRANTED_PRO_FEATURES,
      deviceHash,
      issuedAt: now,
      expiresAt: null,
      licenseMasked: license.codeMasked,
      maxDevices: activation.maxDevices,
      activeDevices: activation.activeDevices,
    };
    const ticket = await signTicket(payload, env.LICENSE_SIGNING_PRIVATE_KEY_BASE64);
    return jsonResponse({ ticket });
  }

  if (path === "/v1/licenses/deactivate") {
    const rawCode = typeof body.code === "string" ? body.code : "";
    const deviceHash = typeof body.deviceHash === "string" ? body.deviceHash.trim().toLowerCase() : "";

    const normalizedCode = normalizeLicenseCode(rawCode);
    if (!isValidLicenseCodeFormat(normalizedCode)) {
      return errorResponse("invalid_code_format", "Activation code format is invalid.", 400);
    }
    if (!isValidDeviceHash(deviceHash)) {
      return errorResponse("invalid_device_hash", "A valid SHA-256 device hash is required.", 400);
    }

    const codeHash = await hashLicenseCode(normalizedCode);
    const license = await storage.findLicenseByCodeHash(codeHash);
    if (!license) {
      return errorResponse("license_not_found", "Activation code was not found.", 404);
    }

    const deactivated = await storage.deactivateActivation(license.id, deviceHash, now);
    const remaining = await storage.listActiveActivations(license.id);
    return jsonResponse({
      deactivated,
      maxDevices: license.maxDevices,
      activeDevices: remaining.length,
    });
  }

  if (path === "/v1/admin/licenses/generate") {
    let count = 1;
    if (body.count !== undefined) {
      if (
        typeof body.count !== "number" ||
        !Number.isInteger(body.count) ||
        body.count < 1 ||
        body.count > MAX_BATCH_GENERATE_COUNT
      ) {
        return errorResponse(
          "invalid_count",
          `count must be an integer between 1 and ${MAX_BATCH_GENERATE_COUNT}.`,
          400
        );
      }
      count = body.count;
    }

    let maxDevices = defaultMaxDevices;
    if (body.maxDevices !== undefined) {
      if (
        typeof body.maxDevices !== "number" ||
        !Number.isInteger(body.maxDevices) ||
        body.maxDevices < 1 ||
        body.maxDevices > 10
      ) {
        return errorResponse("invalid_max_devices", "maxDevices must be an integer between 1 and 10.", 400);
      }
      maxDevices = body.maxDevices;
    }

    const channel =
      typeof body.channel === "string" && body.channel.trim()
        ? body.channel.trim().slice(0, 40)
        : "manual";
    const note =
      typeof body.note === "string" && body.note.trim() ? body.note.trim().slice(0, 200) : null;

    const generated: Array<{ id: string; code: string; masked: string; maxDevices: number }> = [];
    const records: LicenseRecord[] = [];
    for (let i = 0; i < count; i++) {
      const code = generateLicenseCode();
      const codeHash = await hashLicenseCode(code);
      const masked = maskLicenseCode(code);
      const id = crypto.randomUUID();
      records.push({
        id,
        codeHash,
        codeMasked: masked,
        plan: "pro_lifetime",
        maxDevices,
        status: "active",
        channel,
        note,
        createdAt: now,
        revokedAt: null,
      });
      generated.push({ id, code, masked, maxDevices });
    }

    await storage.createLicensesBatch(records);
    return jsonResponse({ count: generated.length, channel, maxDevices, licenses: generated }, 201);
  }

  if (path === "/v1/admin/licenses/revoke") {
    const rawCode = typeof body.code === "string" ? body.code : "";
    const normalizedCode = normalizeLicenseCode(rawCode);
    if (!isValidLicenseCodeFormat(normalizedCode)) {
      return errorResponse("invalid_code_format", "Activation code format is invalid.", 400);
    }
    const codeHash = await hashLicenseCode(normalizedCode);
    const revoked = await storage.revokeLicenseByCodeHash(codeHash, now);
    if (!revoked) {
      return errorResponse("license_not_found", "Activation code was not found.", 404);
    }
    return jsonResponse({ revoked: true, masked: maskLicenseCode(normalizedCode) });
  }

  return errorResponse("not_found", "Endpoint not found.", 404);
}
