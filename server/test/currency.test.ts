import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

// The helper blanks OPEN_EXCHANGE_RATES_APP_ID, so this is a server with no
// currency key configured.
let t: TestApp;
let token = "";
before(async () => {
  t = await startTestApp();
  token = (await t.registerUser("money")).accessToken;
});
after(async () => {
  await t.stop();
});

describe("currency without a key", () => {
  it("needs a token", async () => {
    assert.equal((await t.request("GET", "/currency/rates")).status, 401);
  });

  it("answers /currency/rates and /currency/currencies with 503", async () => {
    for (const path of ["/currency/rates", "/currency/currencies"]) {
      const r = await t.request("GET", path, { token });
      assert.equal(r.status, 503);
      assert.equal(r.json.success, false);
    }
  });
});
