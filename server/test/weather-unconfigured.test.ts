import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
let token = "";

before(async () => {
  t = await startTestApp();
  token = (await t.registerUser("noweather")).accessToken;
});

after(async () => {
  await t.stop();
});

describe("GET /weather/forecast without a key", () => {
  it("answers 503", async () => {
    const r = await t.request("GET", "/weather/forecast?city=Goa", { token });
    assert.equal(r.status, 503);
    assert.equal(r.json.success, false);
  });
});
