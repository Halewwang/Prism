#!/usr/bin/env node
import { writeFileSync } from "node:fs";

const args = process.argv.slice(2);
const command = args[0];

function readFlag(name, fallback = undefined) {
  const idx = args.indexOf(`--${name}`);
  if (idx === -1 || idx + 1 >= args.length) return fallback;
  return args[idx + 1];
}

const baseUrl = (readFlag("url", process.env.PRISM_LICENSE_API_URL) ?? "").replace(/\/+$/, "");
const adminToken = readFlag("token", process.env.PRISM_LICENSE_ADMIN_TOKEN) ?? "";

if (!command || !["generate", "revoke"].includes(command)) {
  console.error(`Usage:
  PRISM_LICENSE_API_URL=https://license.example.com PRISM_LICENSE_ADMIN_TOKEN=... \\
    node scripts/admin-cli.mjs generate --count 50 --channel afdian --max-devices 2 --format txt --out codes.txt

  PRISM_LICENSE_API_URL=https://license.example.com PRISM_LICENSE_ADMIN_TOKEN=... \\
    node scripts/admin-cli.mjs revoke --code PRISM-XXXX-XXXX-XXXX-XXXX`);
  process.exit(1);
}

if (!baseUrl || !adminToken) {
  console.error("Error: --url / PRISM_LICENSE_API_URL and --token / PRISM_LICENSE_ADMIN_TOKEN are required.");
  process.exit(1);
}

if (command === "generate") {
  const count = Number.parseInt(readFlag("count", "1"), 10);
  const maxDevices = Number.parseInt(readFlag("max-devices", "2"), 10);
  const channel = readFlag("channel", "manual");
  const note = readFlag("note", "");
  const format = readFlag("format", "txt");
  const out = readFlag("out", "");

  const res = await fetch(`${baseUrl}/v1/admin/licenses/generate`, {
    method: "POST",
    headers: {
      "content-type": "application/json",
      authorization: `Bearer ${adminToken}`,
    },
    body: JSON.stringify({ count, maxDevices, channel, note: note || undefined }),
  });

  const data = await res.json();
  if (!res.ok) {
    console.error("Failed:", res.status, data);
    process.exit(1);
  }

  let output = "";
  if (format === "csv") {
    output = ["code,masked,max_devices,channel", ...data.licenses.map((l) => `${l.code},${l.masked},${l.maxDevices},${channel}`)].join("\n") + "\n";
  } else if (format === "json") {
    output = JSON.stringify(data, null, 2) + "\n";
  } else {
    output = data.licenses.map((l) => l.code).join("\n") + "\n";
  }

  if (out) {
    writeFileSync(out, output, "utf8");
    console.log(`Wrote ${data.count} activation codes to ${out}`);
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
  const data = await res.json();
  if (!res.ok) {
    console.error("Failed:", res.status, data);
    process.exit(1);
  }
  console.log("Revoked:", data);
}
