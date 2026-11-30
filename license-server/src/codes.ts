import { sha256Hex } from "./crypto.ts";

// Crockford Base32 alphabet without ambiguous characters (I, L, O, U).
const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";
const PRISM_CODE_PATTERN =
  /^PRISM-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$/;
// External partner license keys (e.g. Dodo Payments auto-generated keys)
const EXTERNAL_CODE_PATTERN = /^[A-Z0-9][A-Z0-9_-]{14,62}[A-Z0-9]$/;
const DEVICE_HASH_PATTERN = /^[a-f0-9]{64}$/;

export function normalizeLicenseCode(raw: string): string {
  const cleaned = raw
    .trim()
    .toUpperCase()
    .replace(/[\u2010-\u2015\u2212\uFE58\uFE63\uFF0D]/g, "-")
    .replace(/\s+/g, "");
  if (cleaned.startsWith("PRISM") && !cleaned.includes("-") && cleaned.length === 21) {
    const body = cleaned.slice(5);
    return `PRISM-${body.slice(0, 4)}-${body.slice(4, 8)}-${body.slice(8, 12)}-${body.slice(12, 16)}`;
  }
  return cleaned;
}

export function isValidLicenseCodeFormat(normalizedCode: string): boolean {
  if (normalizedCode.startsWith("PRISM-")) {
    return PRISM_CODE_PATTERN.test(normalizedCode);
  }
  if (!EXTERNAL_CODE_PATTERN.test(normalizedCode)) {
    return false;
  }
  const alnumCount = normalizedCode.replace(/[^A-Z0-9]/g, "").length;
  return alnumCount >= 12;
}

export function isValidDeviceHash(deviceHash: string): boolean {
  return DEVICE_HASH_PATTERN.test(deviceHash);
}

export function maskLicenseCode(normalizedCode: string): string {
  const parts = normalizedCode.split("-");
  if (parts.length === 5 && parts[0] === "PRISM") {
    return `${parts[0]}-****-****-****-${parts[4]}`;
  }
  if (normalizedCode.length >= 10) {
    return `${normalizedCode.slice(0, 4)}-****-${normalizedCode.slice(-4)}`;
  }
  return "****-****";
}

export async function hashLicenseCode(normalizedCode: string): Promise<string> {
  return sha256Hex(`prism-code-v1:${normalizedCode}`);
}

export function generateLicenseCode(): string {
  const bytes = new Uint8Array(16);
  crypto.getRandomValues(bytes);
  let body = "";
  for (let i = 0; i < 16; i++) {
    body += ALPHABET[bytes[i] % ALPHABET.length];
  }
  return `PRISM-${body.slice(0, 4)}-${body.slice(4, 8)}-${body.slice(8, 12)}-${body.slice(12, 16)}`;
}
