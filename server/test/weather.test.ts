import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

// A fake key, with fetch stubbed so nothing reaches OpenWeatherMap. Its own
// file (and so its own process), because config/env.ts reads the key at import.
let t: TestApp;
let token = "";
const realFetch = globalThis.fetch;
let upstream: () => Response;
let lastUrl = "";

before(async () => {
  t = await startTestApp({ env: { WEATHER_API_KEY: "fake" } });
  token = (await t.registerUser("weather")).accessToken;
  globalThis.fetch = (async (input: unknown) => {
    lastUrl = String(input);
    return upstream();
  }) as typeof fetch;
});

after(async () => {
  globalThis.fetch = realFetch;
  await t.stop();
});

const json = (body: unknown, status: number) =>
  new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

// 2030-01-01 is a Tuesday. dt values are UTC seconds.
const utc = (iso: string) => Math.floor(Date.parse(iso) / 1000);

describe("GET /weather/forecast", () => {
  it("summarizes 3-hourly steps into days in the city's timezone", async () => {
    upstream = () =>
      json(
        {
          city: { name: "Goa", timezone: 19800 },
          list: [
            // 23:00 UTC on 1 Jan is 04:30 on 2 Jan in India.
            { dt: utc("2030-01-01T23:00:00Z"), main: { temp_min: 20, temp_max: 22 }, weather: [{ main: "Clouds" }], pop: 0.1 },
            { dt: utc("2030-01-02T03:00:00Z"), main: { temp_min: 24, temp_max: 31.04 }, weather: [{ main: "Rain" }], pop: 0.7, rain: { "3h": 1.25 } },
            { dt: utc("2030-01-02T06:00:00Z"), main: { temp_min: 25, temp_max: 33 }, weather: [{ main: "Rain" }], pop: 0.3, rain: { "3h": 2 } },
            { dt: utc("2030-01-02T09:00:00Z"), main: { temp_min: 23, temp_max: 28 }, weather: [{ main: "Clear" }], pop: 0 },
          ],
        },
        200
      );
    const r = await t.request("GET", "/weather/forecast?city=Goa", { token });
    assert.equal(r.status, 200);
    assert.equal(r.json.success, true);
    assert.equal(r.json.data.cityName, "Goa");
    assert.deepEqual(r.json.data.days, [
      { date: "2030-01-02", minC: 20, maxC: 33, rainChance: 0.7, rainMm: 3.3, condition: "Rain" },
    ]);
    assert.match(lastUrl, /\/data\/2\.5\/forecast\?/);
    assert.match(lastUrl, /units=metric/);
    assert.match(lastUrl, /q=Goa/);
  });

  it("returns at most five days, oldest first", async () => {
    const list = Array.from({ length: 7 }, (_, i) => ({
      dt: utc("2030-01-01T12:00:00Z") + i * 86400,
      main: { temp_min: i, temp_max: i + 5 },
      weather: [{ main: "Clear" }],
    }));
    upstream = () => json({ city: { name: "Oslo", timezone: 0 }, list }, 200);
    const r = await t.request("GET", "/weather/forecast?city=Oslo", { token });
    assert.equal(r.json.data.days.length, 5);
    assert.equal(r.json.data.days[0].date, "2030-01-01");
    assert.equal(r.json.data.days[4].date, "2030-01-05");
  });

  it("rejects a missing or over-long city", async () => {
    const missing = await t.request("GET", "/weather/forecast", { token });
    assert.equal(missing.status, 400);
    const long = await t.request("GET", `/weather/forecast?city=${"a".repeat(101)}`, { token });
    assert.equal(long.status, 400);
  });

  it("requires a login", async () => {
    const r = await t.request("GET", "/weather/forecast?city=Goa");
    assert.equal(r.status, 401);
  });

  it("maps upstream 404 to 404, 429 to 503 and anything else to 502", async () => {
    upstream = () => json({ message: "city not found" }, 404);
    assert.equal((await t.request("GET", "/weather/forecast?city=Nowhere", { token })).status, 404);
    upstream = () => json({ message: "limit" }, 429);
    assert.equal((await t.request("GET", "/weather/forecast?city=Goa", { token })).status, 503);
    upstream = () => json({ message: "bad key" }, 401);
    assert.equal((await t.request("GET", "/weather/forecast?city=Goa", { token })).status, 502);
  });
});
