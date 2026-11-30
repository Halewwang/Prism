import { base64ToBytes, bytesToBase64 } from "./crypto.ts";

const WEBHOOK_TOLERANCE_SECONDS = 300;

function constantTimeEqualStrings(a: string, b: string): boolean {
  const encoder = new TextEncoder();
  const aBytes = encoder.encode(a);
  const bBytes = encoder.encode(b);
  if (aBytes.length !== bBytes.length) return false;
  let diff = 0;
  for (let i = 0; i < aBytes.length; i++) {
    diff |= aBytes[i] ^ bBytes[i];
  }
  return diff === 0;
}

function decodeWebhookSecret(secret: string): Uint8Array<ArrayBuffer> {
  const trimmed = secret.trim();
  if (trimmed.startsWith("whsec_")) {
    return base64ToBytes(trimmed.slice("whsec_".length));
  }
  const encoded = new TextEncoder().encode(trimmed);
  const copy = new Uint8Array(new ArrayBuffer(encoded.length));
  copy.set(encoded);
  return copy;
}

export async function computeStandardWebhookSignature(
  secret: string,
  webhookId: string,
  webhookTimestamp: string,
  rawBody: string
): Promise<string> {
  const keyBytes = decodeWebhookSecret(secret);
  const key = await crypto.subtle.importKey(
    "raw",
    keyBytes,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const message = new TextEncoder().encode(`${webhookId}.${webhookTimestamp}.${rawBody}`);
  const mac = await crypto.subtle.sign("HMAC", key, message);
  return `v1,${bytesToBase64(new Uint8Array(mac))}`;
}

export async function verifyStandardWebhook(params: {
  secret: string;
  webhookId: string;
  webhookTimestamp: string;
  webhookSignature: string;
  rawBody: string;
  nowSeconds: number;
}): Promise<boolean> {
  const { secret, webhookId, webhookTimestamp, webhookSignature, rawBody, nowSeconds } = params;
  if (!secret || !webhookId || !webhookTimestamp || !webhookSignature) {
    return false;
  }
  const ts = Number.parseInt(webhookTimestamp, 10);
  if (!Number.isFinite(ts) || Math.abs(nowSeconds - ts) > WEBHOOK_TOLERANCE_SECONDS) {
    return false;
  }

  let expected: string;
  try {
    expected = await computeStandardWebhookSignature(secret, webhookId, webhookTimestamp, rawBody);
  } catch {
    return false;
  }

  const candidates = webhookSignature
    .trim()
    .split(/\s+/)
    .filter((entry) => entry.startsWith("v1,"));
  for (const candidate of candidates) {
    if (constantTimeEqualStrings(candidate, expected)) {
      return true;
    }
  }
  return false;
}

export interface DodoWebhookEvent {
  type: string;
  data: Record<string, unknown>;
}

export function parseDodoWebhookEvent(rawBody: string): DodoWebhookEvent | null {
  try {
    const parsed = JSON.parse(rawBody) as Record<string, unknown>;
    if (!parsed || typeof parsed !== "object" || typeof parsed.type !== "string") {
      return null;
    }
    const data =
      parsed.data && typeof parsed.data === "object" && !Array.isArray(parsed.data)
        ? (parsed.data as Record<string, unknown>)
        : {};
    return { type: parsed.type, data };
  } catch {
    return null;
  }
}
