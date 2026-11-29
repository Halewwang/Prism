#!/usr/bin/env node
import { generateEd25519RawKeyPair } from "../src/crypto.ts";

const { privateKeyBase64, publicKeyBase64 } = await generateEd25519RawKeyPair();

console.log("=== Prism License Ed25519 Keypair ===");
console.log("");
console.log("1) Worker Secret (KEEP PRIVATE - NEVER COMMIT):");
console.log(`LICENSE_SIGNING_PRIVATE_KEY_BASE64=${privateKeyBase64}`);
console.log("");
console.log("2) Swift Client Public Key (paste into PrismLicenseTrust.swift):");
console.log(`publicKeyBase64 = "${publicKeyBase64}"`);
