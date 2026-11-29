#!/usr/bin/env node
import { chmodSync, writeFileSync } from "node:fs";

const args = process.argv.slice(2);
const command = args[0];

function readFlag(name, fallback = undefined) {
  const idx = args.indexOf(`--${name}`);
  if (idx === -1 || idx + 1 >= args.length) return fallback;
  return args[idx + 1];
}

function csvCell(value) {
  let str = String(value ?? "");
  if (/^[=+\-@\t\r]/.test(str)) {
    str = `'${str}`;
  }
  return `"${str.replace(/"/g, '""')}"`;
}

async function parseJsonResponse(res) {
  const text = await res.text();
  if (!text) return { data: null, raw: "" };
  try {
    return { data: JSON.parse(text), raw: text };
  } catch {
    return { data: null, raw: text.slice(0, 300) };
  }
}

if (args.includes("--token")) {
  console.error("Error: Passing --token on the command line is disallowed (leaks to process list). Set PRISM_LICENSE_ADMIN_TOKEN in the environment instead.");
  process.exit(1);
}

const baseUrl = (readFlag("url", process.env.PRISM_LICENSE_API_URL) ?? "").replace(/\/+$/, "");
const adminToken = (process.env.PRISM_LICENSE_ADMIN_TOKEN ?? "").trim();

if (!command || !["generate", "revoke"].includes(command)) {
  console.error(`Usage:
  PRISM_LICENSE_API_URL=https://license.example.com PRISM_LICENSE_ADMIN_TOKEN=... \\
    node scripts/admin-cli.mjs generate --count 50 --channel afdian --max-devices 2 --format txt --out codes.txt

  PRISM_LICENSE_API_URL=https://license.example.com PRISM_LICENSE_ADMIN_TOKEN=... \\
    node scripts/admin-cli.mjs revoke --code PRISM-XXXX-XXXX-XXXX-XXXX`);
  process.exit(1);
}

if (!baseUrl || !adminToken) {
  console.error("Error: --url / PRISM_LICENSE_API_URL and PRISM_LICENSE_ADMIN_TOKEN are required.");
  process.exit(1);
}

if (command === "generate") {
  const count = Number.parseInt(readFlag("count", "1"), 10);
  const maxDevices = Number.parseInt(readFlag("max-devices", "2"), 10);
  const channel = readFlag("channel", "manual");
  const note = readFlag("note", "");
  const format = readFlag("format", "txt");
  const out = readFlag("out", "");

  if (!Number.isInteger(count) || count < 1 || count > 200) {
    console.error("Error: --count must be an integer between 1 and 200.");
    process.exit(1);
  }
  if (!Number.isInteger(maxDevices) || maxDevices < 1 || maxDevices > 10) {
    console.error("Error: --max-devices must be an integer between 1 and 10.");
    process.exit(1);
  }
  if (!["txt", "csv", "json"].includes(format)) {
    console.error("Error: --format must be one of txt, csv, json.");
    process.exit(1);
  }

  const res = await fetch(`${baseUrl}/v1/admin/licenses/generate`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: `Bearer ${adminToken}`,
    },
    body: JSON.stringify({ count, maxDevices, channel, note: note || undefined }),
  });

  const { data, raw } = await parseJsonResponse(res);
  if (!res.ok || !data || !Array.isArray(data.licenses)) {
    console.error("Failed:", res.status, data ?? raw);
    process.exit(1);
  }

  let output = "";
  if (format === "csv") {
    output = [
      "code,masked,max_devices,channel",
      ...data.licenses.map((l) => [l.code, l.masked, l.maxDevices, channel].map(csvCell).join(",")),
    ].join("\n") + "\n";
  } else if (format === "json") {
    output = JSON.stringify(data, null, 2) + "\n";
  } else {
    output = data.licenses.map((l) => l.code).join("\n") + "\n";
  }

  if (out) {
    writeFileSync(out, output, { encoding: "utf8", mode: 0o600 });
    chmodSync(out, 0o600);
    console.log(`Wrote ${data.count} activation codes to ${out} (mode 0600)`);
  } else {
    process.stdout.write(output);
  }
}

if (command === "revoke") {
  const code = readFlag("code", "");
  if (!code) {
    console.error("Error: --code is required.");
    process.exit(1);
  }
  const res = await fetch(`${baseUrl}/v1/admin/licenses/revoke`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: `Bearer ${adminToken}`,
    },
    body: JSON.stringify({ code }),
  });
  const { data, raw } = await parseJsonResponse(res);
  if (!res.ok || !data) {
    console.error("Failed:", res.status, data ?? raw);
    process.exit(1);
  }
  console.log("Revoked:", data);
}
