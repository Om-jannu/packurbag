import { after, before, describe, it, mock } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
before(async () => {
  t = await startTestApp();
});
after(async () => {
  await t.stop();
});

describe("request log", () => {
  it("leaves out the query string", async () => {
    const log = mock.method(console, "log", () => {});
    try {
      await t.request("GET", "/ping?city=Goa&lat=12.9");
    } finally {
      log.mock.restore();
    }
    const lines = log.mock.calls.map((call) => call.arguments.join(" "));
    assert.ok(lines.some((line) => line.includes("/ping")));
    assert.ok(lines.every((line) => !line.includes("city") && !line.includes("lat=")));
  });
});
