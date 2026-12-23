import assert from "node:assert/strict";
import { createServer } from "node:http";
import { randomUUID } from "node:crypto";
import test from "node:test";
import { createVercelEntrypoint } from "../api/index.js";
import { createPersonalTestSession, personalTestConfiguration } from "../src/personalTest/personalTestService.js";

const TOKEN = "A".repeat(42) + "A";
const env = {
  PERSONAL_TEST_ENABLED: "true",
  PERSONAL_TEST_TOKEN: TOKEN,
  GOOGLE_API_KEY: "test-google-key",
  GRAPHHOPPER_API_KEY: "test-graphhopper-key"
};

async function withServer(handler, run) {
  const server = createServer(handler);
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try { await run(base); } finally { await new Promise((resolve) => server.close(resolve)); }
}

test("personal test lane rejects missing or wrong tokens before any planning", async () => {
  await withServer(createVercelEntrypoint({ env }), async (base) => {
    assert.equal((await fetch(`${base}/healthz`)).status, 200);
    assert.equal((await fetch(`${base}/api/personal/healthz`)).status, 401);
    const wrong = await fetch(`${base}/api/llm-plan-route`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `TrailMindRouteSession ${"B".repeat(43)}` },
      body: "{}"
    });
    assert.equal(wrong.status, 401);
    assert.equal((await fetch(`${base}/api/owner-access/challenge`, { method: "POST" })).status, 404);
  });
});

test("personal test lane admits the configured token into the existing endpoints", async () => {
  await withServer(createVercelEntrypoint({ env }), async (base) => {
    const health = await fetch(`${base}/api/personal/healthz`, {
      headers: { Authorization: `TrailMindRouteSession ${TOKEN}` }
    });
    assert.equal(health.status, 200);
    assert.deepEqual(await health.json(), { status: "ready", mode: "personal-test" });
    const invalid = await fetch(`${base}/api/parse-intent`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `TrailMindRouteSession ${TOKEN}`,
        "X-TrailMind-Request-ID": randomUUID() },
      body: JSON.stringify({ unexpected: true })
    });
    assert.equal(invalid.status, 400);
  });
});

test("personal test session enforces replay protection and the daily cap", async () => {
  let clock = 0;
  const session = createPersonalTestSession({ token: TOKEN, dailyRequests: 2, now: () => clock });
  const headers = () => ({ authorization: `TrailMindRouteSession ${TOKEN}`, "x-trailmind-request-id": randomUUID() });
  const first = headers();
  await session.authorize({ headers: first, cost: 3 });
  await assert.rejects(session.authorize({ headers: first, cost: 3 }), { code: "request_replayed" });
  await session.authorize({ headers: headers(), cost: 3 });
  await assert.rejects(session.authorize({ headers: headers(), cost: 3 }), { code: "app_attest_rate_limited" });
  clock += 86_400_000;
  await session.authorize({ headers: headers(), cost: 3 });
});

test("personal test configuration requires a strong token and both provider keys", () => {
  assert.throws(() => personalTestConfiguration({ ...env, PERSONAL_TEST_TOKEN: "short" }));
  assert.throws(() => personalTestConfiguration({ ...env, GRAPHHOPPER_API_KEY: "" }));
  assert.equal(personalTestConfiguration(env).dailyRequests, 40);
});

test("personal test lane passes on configured hiking maps and nothing by default", () => {
  const maps = { DYNAMIC_HIKING_JUNCTIONS_ARCHIVE: "https://maps.example.org/junctions/regions.json",
    DYNAMIC_HIKING_TERRAIN_ARCHIVE: " https://maps.example.org/junctions/regions.json " };
  const configured = personalTestConfiguration({ ...env, ...maps }).providerEnv;
  assert.equal(configured.DYNAMIC_HIKING_JUNCTIONS_ARCHIVE, maps.DYNAMIC_HIKING_JUNCTIONS_ARCHIVE);
  assert.equal(configured.DYNAMIC_HIKING_TERRAIN_ARCHIVE, maps.DYNAMIC_HIKING_JUNCTIONS_ARCHIVE);
  assert.equal(Object.keys(personalTestConfiguration(env).providerEnv).some((key) => key.endsWith("_ARCHIVE")), false);
});
