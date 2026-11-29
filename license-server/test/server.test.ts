import assert from "node:assert/strict";
import test from "node:test";
import { handleRequest, InMemorySlidingWindowRateLimiter } from "../src/app.ts";
import { generateEd25519RawKeyPair, sha256Hex, verifyTicket } from "../src/crypto.ts";
import { D1LicenseStorage, InMemoryLicenseStorage } from "../src/storage.ts";
import type { D1Database, D1PreparedStatement, D1Result, SignedLicenseTicket, WorkerEnv } from "../src/types.ts";

async function makeHarness(envOverrides: Partial<WorkerEnv> = {}) {
  const keys = await generateEd25519RawKeyPair();
  const storage = new InMemoryLicenseStorage();
  const rateLimiter = new InMemorySlidingWindowRateLimiter();
  const env: WorkerEnv = {
    LICENSE_SIGNING_PRIVATE_KEY_BASE64: keys.privateKeyBase64,
    ADMIN_TOKEN: "test-admin-token-0123456789abcdef",
    DEFAULT_MAX_DEVICES: "2",
    TRIAL_DAYS: "7",
    ...envOverrides,
  };
  let now = 1_764_300_000;
  const send = (
    path: string,
    body?: unknown,
    headers: Record<string, string> = {},
    method = "POST",
    rawBody?: string
  ) =>
    handleRequest(
      new Request(`https://license.prism.test${path}`, {
        method,
        headers: {
          "content-type": "application/json",
          "cf-connecting-ip": "203.0.113.10",
          ...headers,
        },
        body: method === "GET" ? undefined : (rawBody ?? JSON.stringify(body ?? {})),
      }),
      env,
      storage,
      () => now,
      rateLimiter
    );

  return {
    keys,
    storage,
    env,
    send,
    getNow: () => now,
    advanceSeconds: (delta: number) => {
      now += delta;
    },
  };
}

test("health endpoint responds ok with nosniff header", async () => {
  const h = await makeHarness();
  const res = await h.send("/v1/health", undefined, {}, "GET");
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("x-content-type-options"), "nosniff");
  const data = (await res.json()) as { ok: boolean };
  assert.equal(data.ok, true);
});

test("7-day trial starts once, is idempotent while active, and rejects after expiry", async () => {
  const h = await makeHarness();
  const deviceHash = await sha256Hex("mac-trial-1");

  const first = await h.send("/v1/trial/start", { deviceHash });
  assert.equal(first.status, 200);
  const firstBody = (await first.json()) as { ticket: SignedLicenseTicket };
  assert.equal(firstBody.ticket.payload.kind, "trial");
  assert.deepEqual(firstBody.ticket.payload.features, ["pro_all", "link_preview"]);
  assert.equal(firstBody.ticket.payload.expiresAt, h.getNow() + 7 * 86_400);
  assert.equal(await verifyTicket(firstBody.ticket, h.keys.publicKeyBase64), true);

  // Advance 2 days and reinstall / request again -> returns same original expiresAt
  h.advanceSeconds(2 * 86_400);
  const second = await h.send("/v1/trial/start", { deviceHash });
  assert.equal(second.status, 200);
  const secondBody = (await second.json()) as { ticket: SignedLicenseTicket };
  assert.equal(secondBody.ticket.payload.expiresAt, firstBody.ticket.payload.expiresAt);
  assert.equal(await verifyTicket(secondBody.ticket, h.keys.publicKeyBase64), true);

  // Advance past 7 days -> rejected
  h.advanceSeconds(5 * 86_400 + 1);
  const expired = await h.send("/v1/trial/start", { deviceHash });
  assert.equal(expired.status, 409);
  const expiredBody = (await expired.json()) as { error: string };
  assert.equal(expiredBody.error, "trial_already_used");
});

test("license activation enforces 2-device limit, idempotency, deactivation, and revocation", async () => {
  const h = await makeHarness();
  const mac1 = await sha256Hex("mac-1");
  const mac2 = await sha256Hex("mac-2");
  const mac3 = await sha256Hex("mac-3");

  // Unauthorized admin call fails even with invalid JSON or missing signing key
  const unauth = await h.send("/v1/admin/licenses/generate", undefined, {}, "POST", "{bad-json");
  assert.equal(unauth.status, 401);

  // Generate 1 code
  const gen = await h.send(
    "/v1/admin/licenses/generate",
    { count: 1, channel: "afdian" },
    { authorization: `Bearer ${h.env.ADMIN_TOKEN}` }
  );
  assert.equal(gen.status, 201);
  const genBody = (await gen.json()) as {
    licenses: Array<{ code: string; masked: string; maxDevices: number }>;
  };
  assert.equal(genBody.licenses.length, 1);
  const code = genBody.licenses[0].code;
  assert.equal(genBody.licenses[0].maxDevices, 2);

  // Activate on Mac 1 (with messy whitespace/lowercase to test normalization)
  const act1 = await h.send("/v1/licenses/activate", {
    code: `  ${code.toLowerCase()}  `,
    deviceHash: mac1,
    deviceName: "Work MacBook Pro",
  });
  assert.equal(act1.status, 200);
  const act1Body = (await act1.json()) as { ticket: SignedLicenseTicket };
  assert.equal(act1Body.ticket.payload.kind, "lifetime");
  assert.deepEqual(act1Body.ticket.payload.features, ["pro_all", "link_preview"]);
  assert.equal(act1Body.ticket.payload.expiresAt, null);
  assert.equal(act1Body.ticket.payload.activeDevices, 1);
  assert.equal(act1Body.ticket.payload.maxDevices, 2);
  assert.equal(await verifyTicket(act1Body.ticket, h.keys.publicKeyBase64), true);

  // Re-activating same Mac 1 is idempotent (still 1 active device)
  const act1Again = await h.send("/v1/licenses/activate", {
    code,
    deviceHash: mac1,
    deviceName: "Work MacBook Pro",
  });
  assert.equal(act1Again.status, 200);
  const act1AgainBody = (await act1Again.json()) as { ticket: SignedLicenseTicket };
  assert.equal(act1AgainBody.ticket.payload.activeDevices, 1);

  // Activate on Mac 2 -> succeeds (2 / 2)
  const act2 = await h.send("/v1/licenses/activate", {
    code,
    deviceHash: mac2,
    deviceName: "Home Mac mini",
  });
  assert.equal(act2.status, 200);
  const act2Body = (await act2.json()) as { ticket: SignedLicenseTicket };
  assert.equal(act2Body.ticket.payload.activeDevices, 2);

  // Activate on Mac 3 -> blocked by 2-device limit
  const act3Blocked = await h.send("/v1/licenses/activate", {
    code,
    deviceHash: mac3,
    deviceName: "Travel MacBook Air",
  });
  assert.equal(act3Blocked.status, 409);
  const blockedBody = (await act3Blocked.json()) as { error: string; maxDevices: number };
  assert.equal(blockedBody.error, "device_limit_reached");
  assert.equal(blockedBody.maxDevices, 2);

  // Deactivate Mac 1 -> frees a slot
  const deact1 = await h.send("/v1/licenses/deactivate", {
    code,
    deviceHash: mac1,
  });
  assert.equal(deact1.status, 200);
  const deactBody = (await deact1.json()) as { deactivated: boolean; activeDevices: number };
  assert.equal(deactBody.deactivated, true);
  assert.equal(deactBody.activeDevices, 1);

  // Now Mac 3 can activate
  const act3Allowed = await h.send("/v1/licenses/activate", {
    code,
    deviceHash: mac3,
    deviceName: "Travel MacBook Air",
  });
  assert.equal(act3Allowed.status, 200);
  const act3Body = (await act3Allowed.json()) as { ticket: SignedLicenseTicket };
  assert.equal(act3Body.ticket.payload.activeDevices, 2);
  assert.equal(await verifyTicket(act3Body.ticket, h.keys.publicKeyBase64), true);

  // Revoke license -> subsequent activations fail
  const revoke = await h.send(
    "/v1/admin/licenses/revoke",
    { code },
    { authorization: `Bearer ${h.env.ADMIN_TOKEN}` }
  );
  assert.equal(revoke.status, 200);

  const afterRevoke = await h.send("/v1/licenses/activate", {
    code,
    deviceHash: mac1,
  });
  assert.equal(afterRevoke.status, 403);
  const revokedBody = (await afterRevoke.json()) as { error: string };
  assert.equal(revokedBody.error, "license_revoked");
});

test("concurrent activations enforce max_devices atomically and deduplicate same-device retries", async () => {
  const h = await makeHarness();
  const gen = await h.send(
    "/v1/admin/licenses/generate",
    { count: 1, maxDevices: 2 },
    { authorization: `Bearer ${h.env.ADMIN_TOKEN}` }
  );
  const { licenses } = (await gen.json()) as { licenses: Array<{ code: string }> };
  const code = licenses[0].code;

  // 4 concurrent retries from the same Mac should consume only 1 slot
  const sameMac = await sha256Hex("concurrent-same-mac");
  const sameMacResponses = await Promise.all(
    Array.from({ length: 4 }, (_, i) =>
      h.send(
        "/v1/licenses/activate",
        { code, deviceHash: sameMac },
        { "cf-connecting-ip": `198.51.100.${i + 1}` }
      )
    )
  );
  for (const res of sameMacResponses) {
    assert.equal(res.status, 200);
    const body = (await res.json()) as { ticket: SignedLicenseTicket };
    assert.equal(body.ticket.payload.activeDevices, 1);
  }

  // 6 concurrent distinct Macs competing for the remaining 1 seat -> exactly 1 succeeds, 5 hit 409
  const competingHashes = await Promise.all(
    Array.from({ length: 6 }, (_, i) => sha256Hex(`competing-mac-${i}`))
  );
  const competingResponses = await Promise.all(
    competingHashes.map((deviceHash, i) =>
      h.send(
        "/v1/licenses/activate",
        { code, deviceHash },
        { "cf-connecting-ip": `198.51.100.${i + 20}` }
      )
    )
  );
  const successes = competingResponses.filter((r) => r.status === 200);
  const limited = competingResponses.filter((r) => r.status === 409);
  assert.equal(successes.length, 1);
  assert.equal(limited.length, 5);
});

test("enforces request body size limit and per-route rate limiting", async () => {
  const h = await makeHarness();

  // Oversized body (> 8 KB) is rejected with 413
  const hugePayload = JSON.stringify({ deviceHash: "a".repeat(64), padding: "x".repeat(9000) });
  const oversized = await h.send("/v1/trial/start", undefined, {}, "POST", hugePayload);
  assert.equal(oversized.status, 413);
  assert.equal(((await oversized.json()) as { error: string }).error, "payload_too_large");

  // Trial endpoint rate limits after 5 requests per minute from the same IP
  for (let i = 0; i < 5; i++) {
    const deviceHash = await sha256Hex(`rate-limit-mac-${i}`);
    const res = await h.send("/v1/trial/start", { deviceHash }, { "cf-connecting-ip": "203.0.113.55" });
    assert.equal(res.status, 200);
  }
  const blocked = await h.send(
    "/v1/trial/start",
    { deviceHash: await sha256Hex("rate-limit-mac-6") },
    { "cf-connecting-ip": "203.0.113.55" }
  );
  assert.equal(blocked.status, 429);
  assert.equal(((await blocked.json()) as { error: string }).error, "rate_limited");
  assert.ok(Number(blocked.headers.get("retry-after")) >= 1);

  // Rate limit binding takes precedence when present
  let bindingCalledWith = "";
  const bindingHarness = await makeHarness({
    LICENSE_RATE_LIMITER: {
      async limit({ key }) {
        bindingCalledWith = key;
        return { success: false };
      },
    },
  });
  const boundBlocked = await bindingHarness.send(
    "/v1/licenses/activate",
    { code: "PRISM-7K9M-2X4P-Q8W3-V5N1", deviceHash: await sha256Hex("mac") },
    { "cf-connecting-ip": "192.0.2.99" }
  );
  assert.equal(boundBlocked.status, 429);
  assert.equal(bindingCalledWith, "license:192.0.2.99");
});

test("D1 batch license generation stays well under 50-query limit and rejects invalid counts", async () => {
  const capturedBatches: Array<Array<{ query: string; params: unknown[] }>> = [];

  const mockDb: D1Database = {
    prepare(query: string): D1PreparedStatement {
      let bound: unknown[] = [];
      const stmt: D1PreparedStatement & { _query: string; _getBound: () => unknown[] } = {
        _query: query,
        _getBound: () => bound,
        bind(...values: unknown[]) {
          bound = values;
          return stmt;
        },
        async first() {
          return null;
        },
        async all() {
          return { results: [] };
        },
        async run() {
          return { success: true, meta: { changes: 1 } };
        },
      };
      return stmt;
    },
    async batch<T = Record<string, unknown>>(statements: D1PreparedStatement[]): Promise<Array<D1Result<T>>> {
      capturedBatches.push(
        statements.map((s) => {
          const typed = s as D1PreparedStatement & { _query: string; _getBound: () => unknown[] };
          return { query: typed._query, params: typed._getBound() };
        })
      );
      return statements.map(() => ({ results: [], success: true, meta: { changes: 10 } }));
    },
  };

  const d1Storage = new D1LicenseStorage(mockDb);
  const env: WorkerEnv = {
    LICENSE_SIGNING_PRIVATE_KEY_BASE64: "", // Admin generate should work without signing key
    ADMIN_TOKEN: "test-admin-token-0123456789abcdef",
    DEFAULT_MAX_DEVICES: "2",
    TRIAL_DAYS: "7",
  };
  const limiter = new InMemorySlidingWindowRateLimiter();

  // Invalid count > 200 or non-integer rejected with 400
  const badCount = await handleRequest(
    new Request("https://license.prism.test/v1/admin/licenses/generate", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${env.ADMIN_TOKEN}`,
      },
      body: JSON.stringify({ count: 500 }),
    }),
    env,
    d1Storage,
    () => 1_764_300_000,
    limiter
  );
  assert.equal(badCount.status, 400);

  // Generating 100 codes sends exactly 1 atomic batch containing 10 multi-row INSERTs (<= 100 bound params each)
  const gen100 = await handleRequest(
    new Request("https://license.prism.test/v1/admin/licenses/generate", {
      method: "POST",
      headers: {
        "content-type": "application/json",
        authorization: `Bearer ${env.ADMIN_TOKEN}`,
      },
      body: JSON.stringify({ count: 100, channel: "afdian", maxDevices: 2 }),
    }),
    env,
    d1Storage,
    () => 1_764_300_000,
    limiter
  );
  assert.equal(gen100.status, 201);
  const genBody = (await gen100.json()) as { count: number; licenses: unknown[] };
  assert.equal(genBody.count, 100);
  assert.equal(genBody.licenses.length, 100);
  assert.equal(capturedBatches.length, 1);
  assert.equal(capturedBatches[0].length, 10);
  for (const stmt of capturedBatches[0]) {
    assert.equal(stmt.params.length, 100);
  }
});
