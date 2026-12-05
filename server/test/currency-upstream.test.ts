import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

// A fake key, with fetch stubbed so nothing reaches Open Exchange Rates.
// Its own file (and so its own process), because currency.routes.ts reads
// the key and keeps its cache at module level.
let t: TestApp;
let token = "";
const realFetch = globalThis.fetch;
let upstream: () => Response;

before(async () => {
  t = await startTestApp({ env: { OPEN_EXCHANGE_RATES_APP_ID: "fake" } });
  token = (await t.registerUser("money")).accessToken;
  globalThis.fetch = (async () => upstream()) as typeof fetch;
});
after(async () => {
  globalThis.fetch = realFetch;
  await t.stop();
});

const json = (body: unknown, status: number) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

describe("currency with an upstream", () => {
  it("answers an upstream auth failure with 502, not 401", async () => {
    upstream = () => json({ error: true, status: 401, message: "invalid_app_id" }, 401);
    const r = await t.request("GET", "/currency/rates", { token });
    assert.equal(r.status, 502);
    assert.equal(r.json.success, false);
  });

  it("passes the upstream rates through", async () => {
    upstream = () => json({ rates: { USD: 1 } }, 200);
    const r = await t.request("GET", "/currency/rates", { token });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json, { rates: { USD: 1 } });
  });
});
