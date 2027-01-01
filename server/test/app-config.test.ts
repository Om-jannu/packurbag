import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
const original = process.env.MIN_APP_VERSION;

before(async () => {
  t = await startTestApp();
});
after(async () => {
  if (original === undefined) delete process.env.MIN_APP_VERSION;
  else process.env.MIN_APP_VERSION = original;
  await t.stop();
});

async function minVersion(): Promise<unknown> {
  const r = await t.request("GET", "/app-config");
  assert.equal(r.status, 200);
  assert.equal(r.json.success, true);
  return r.json.data.minAppVersion;
}

describe("GET /app-config", () => {
  it("answers null without a token when unset", async () => {
    delete process.env.MIN_APP_VERSION;
    assert.equal(await minVersion(), null);
  });

  it("returns a valid version and follows env changes", async () => {
    process.env.MIN_APP_VERSION = "1.4.0";
    assert.equal(await minVersion(), "1.4.0");
    process.env.MIN_APP_VERSION = " 1.5.2 ";
    assert.equal(await minVersion(), "1.5.2");
    delete process.env.MIN_APP_VERSION;
    assert.equal(await minVersion(), null);
  });

  it("treats malformed values as unset", async () => {
    for (const bad of ["v1.4", "abc", "1.4.0; drop", "1".repeat(600), "", "1.4", "1.2.3.4", "-1.0.0"]) {
      process.env.MIN_APP_VERSION = bad;
      assert.equal(await minVersion(), null, bad.slice(0, 20));
    }
  });

  it("is cacheable for five minutes", async () => {
    const r = await t.request("GET", "/app-config");
    assert.equal(r.headers.get("cache-control"), "public, max-age=300");
  });

  it("limits one IP to 60 requests per window, not other IPs", async () => {
    delete process.env.MIN_APP_VERSION;
    const ip = "203.0.113.77";
    for (let i = 0; i < 60; i++) {
      assert.equal((await t.request("GET", "/app-config", { ip })).status, 200);
    }
    assert.equal((await t.request("GET", "/app-config", { ip })).status, 429);
    assert.equal((await t.request("GET", "/app-config", { ip: "203.0.113.78" })).status, 200);
  });

  it("leaves /ping and /health alone", async () => {
    assert.equal((await t.request("GET", "/ping")).json.pong, true);
    const h = await t.request("GET", "/health");
    assert.ok(!("minAppVersion" in h.json));
  });
});
