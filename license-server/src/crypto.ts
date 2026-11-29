import type { LicenseTicketPayload, SignedLicenseTicket } from "./types.ts";

// RFC 8410 DER prefixes to wrap raw 32-byte Ed25519 keys for Web Crypto API.
// Matches Swift CryptoKit Curve25519.Signing.PrivateKey / PublicKey rawRepresentation (32 bytes).
const ED25519_PKCS8_PREFIX = new Uint8Array([
  0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06,
  0x03, 0x2b, 0x65, 0x70, 0x04, 0x22, 0x04, 0x20,
]);

const ED25519_SPKI_PREFIX = new Uint8Array([
  0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65,
  0x70, 0x03, 0x21, 0x00,
]);

export function bytesToBase64(bytes: Uint8Array): string {
  let binary = "";
  for (let i = 0; i < bytes.length; i++) {
    binary += String.fromCharCode(bytes[i]);
  }
  return btoa(binary);
}

export function base64ToBytes(base64: string): Uint8Array<ArrayBuffer> {
  const normalized = base64.replace(/-/g, "+").replace(/_/g, "/");
  const padding = normalized.length % 4 === 0 ? "" : "=".repeat(4 - (normalized.length % 4));
  const binary = atob(normalized + padding);
  const bytes = new Uint8Array(new ArrayBuffer(binary.length));
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

export function bytesToBase64Url(bytes: Uint8Array): string {
  return bytesToBase64(bytes).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

export function bytesToHex(bytes: Uint8Array): string {
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

export async function sha256Hex(input: string): Promise<string> {
  const data = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return bytesToHex(new Uint8Array(digest));
}

/**
 * Deterministic canonical signing payload shared byte-for-byte with PrismCore (Swift).
 */
export function canonicalTicketMessage(payload: LicenseTicketPayload): string {
  const sortedFeatures = [...payload.features].sort().join(",");
  return [
    `prism-license-v${payload.version}`,
    `kind=${payload.kind}`,
    `features=${sortedFeatures}`,
    `device=${payload.deviceHash}`,
    `issued=${payload.issuedAt}`,
    `expires=${payload.expiresAt === null ? "none" : String(payload.expiresAt)}`,
    `license=${payload.licenseMasked ?? "none"}`,
    `maxDevices=${payload.maxDevices}`,
    `activeDevices=${payload.activeDevices}`,
  ].join("\n");
}

export async function importEd25519PrivateKey(rawPrivateKeyBase64: string): Promise<CryptoKey> {
  const raw = base64ToBytes(rawPrivateKeyBase64.trim());
  if (raw.length !== 32) {
    throw new Error(`Expected 32-byte Ed25519 raw private key, got ${raw.length} bytes.`);
  }
  const pkcs8 = new Uint8Array(ED25519_PKCS8_PREFIX.length + raw.length);
  pkcs8.set(ED25519_PKCS8_PREFIX, 0);
  pkcs8.set(raw, ED25519_PKCS8_PREFIX.length);
  return crypto.subtle.importKey("pkcs8", pkcs8, { name: "Ed25519" }, false, ["sign"]);
}

export async function importEd25519PublicKey(rawPublicKeyBase64: string): Promise<CryptoKey> {
  const raw = base64ToBytes(rawPublicKeyBase64.trim());
  if (raw.length !== 32) {
    throw new Error(`Expected 32-byte Ed25519 raw public key, got ${raw.length} bytes.`);
  }
  const spki = new Uint8Array(ED25519_SPKI_PREFIX.length + raw.length);
  spki.set(ED25519_SPKI_PREFIX, 0);
  spki.set(raw, ED25519_SPKI_PREFIX.length);
  return crypto.subtle.importKey("spki", spki, { name: "Ed25519" }, false, ["verify"]);
}

export async function signTicket(
  payload: LicenseTicketPayload,
  rawPrivateKeyBase64: string
): Promise<SignedLicenseTicket> {
  const key = await importEd25519PrivateKey(rawPrivateKeyBase64);
  const message = new TextEncoder().encode(canonicalTicketMessage(payload));
  const signatureBuffer = await crypto.subtle.sign("Ed25519", key, message);
  return {
    payload,
    signature: bytesToBase64Url(new Uint8Array(signatureBuffer)),
  };
}

export async function verifyTicket(
  ticket: SignedLicenseTicket,
  rawPublicKeyBase64: string
): Promise<boolean> {
  try {
    const key = await importEd25519PublicKey(rawPublicKeyBase64);
    const message = new TextEncoder().encode(canonicalTicketMessage(ticket.payload));
    const sig = base64ToBytes(ticket.signature);
    return await crypto.subtle.verify("Ed25519", key, sig, message);
  } catch {
    return false;
  }
}

export async function generateEd25519RawKeyPair(): Promise<{
  privateKeyBase64: string;
  publicKeyBase64: string;
}> {
  const pair = (await crypto.subtle.generateKey({ name: "Ed25519" }, true, [
    "sign",
    "verify",
  ])) as CryptoKeyPair;
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  const spki = new Uint8Array(await crypto.subtle.exportKey("spki", pair.publicKey));
  const rawPrivate = pkcs8.slice(pkcs8.length - 32);
  const rawPublic = spki.slice(spki.length - 32);
  return {
    privateKeyBase64: bytesToBase64(rawPrivate),
    publicKeyBase64: bytesToBase64(rawPublic),
  };
}
