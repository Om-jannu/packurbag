import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
let token = "";
const trip = { destination: "Goa", startDate: "2026-03-10", endDate: "2026-03-12" };

let userNumber = 0;
// The per-user limits (5 plans, 10 bookings an hour) are shared by every
// request a user makes, so tests that send many requests use new users.
async function freshToken(): Promise<string> {
  return (await t.registerUser(`ai-${++userNumber}`)).accessToken;
}

before(async () => {
  t = await startTestApp();
  token = (await t.registerUser("noai")).accessToken;
});
after(async () => {
  await t.stop();
});

describe("AI routes without a Groq key", () => {
  it("requires a login", async () => {
    assert.equal((await t.request("POST", "/ai/plan-trip", { body: trip })).status, 401);
    assert.equal((await t.request("POST", "/ai/parse-booking", { body: { text: "x" } })).status, 401);
  });

  it("answers 503 for valid input", async () => {
    const plan = await t.request("POST", "/ai/plan-trip", { token, body: trip });
    assert.equal(plan.status, 503);
    assert.equal(plan.json.success, false);
    const booking = await t.request("POST", "/ai/parse-booking", { token, body: { text: "Flight AI 101" } });
    assert.equal(booking.status, 503);
  });

  it("rejects bad plan-trip input with 400", async () => {
    const bad: unknown[] = [
      {},
      { ...trip, destination: "" },
      { ...trip, destination: 5 },
      { ...trip, destination: "x".repeat(101) },
      { ...trip, startDate: "nope" },
      { ...trip, endDate: "2026-03-09" },
      { ...trip, endDate: "2026-03-30" },
      { ...trip, budget: -1 },
      { ...trip, budget: "lots" },
      { ...trip, budget: 1e10 },
      { ...trip, budgetCurrency: "RUPEES" },
      { ...trip, interests: "food" },
      { ...trip, interests: Array.from({ length: 9 }, () => "a") },
      { ...trip, interests: ["x".repeat(41)] },
      { ...trip, interests: [5] },
    ];
    for (const body of bad) {
      const r = await t.request("POST", "/ai/plan-trip", { token: await freshToken(), body });
      assert.equal(r.status, 400, JSON.stringify(body));
    }
    assert.equal((await t.request("POST", "/ai/plan-trip", { token: await freshToken(), raw: "{nope" })).status, 400);
  });

  it("accepts a 14-day trip and full optional fields (reaches 503)", async () => {
    const r = await t.request("POST", "/ai/plan-trip", {
      token: await freshToken(),
      body: { ...trip, endDate: "2026-03-23", budget: 1000, budgetCurrency: "usd", interests: ["Food"] },
    });
    assert.equal(r.status, 503);
  });

  it("rejects bad parse-booking input with 400", async () => {
    for (const body of [{}, { text: 5 }, { text: "   " }, { text: "x".repeat(6001) }]) {
      const r = await t.request("POST", "/ai/parse-booking", { token: await freshToken(), body });
      assert.equal(r.status, 400, JSON.stringify(body));
    }
  });

  it("limits plan-trip to 5 an hour per user, separately from parse-booking", async () => {
    const user = (await t.registerUser("plan-limit")).accessToken;
    for (let i = 0; i < 5; i++) {
      assert.equal((await t.request("POST", "/ai/plan-trip", { token: user, body: trip })).status, 503);
    }
    const sixth = await t.request("POST", "/ai/plan-trip", { token: user, body: trip });
    assert.equal(sixth.status, 429);
    assert.ok(sixth.headers.get("retry-after"));
    assert.equal((await t.request("POST", "/ai/parse-booking", { token: user, body: { text: "hi" } })).status, 503);
  });

  it("limits parse-booking to 10 an hour per user", async () => {
    const user = (await t.registerUser("booking-limit")).accessToken;
    for (let i = 0; i < 10; i++) {
      assert.equal((await t.request("POST", "/ai/parse-booking", { token: user, body: { text: "hi" } })).status, 503);
    }
    assert.equal((await t.request("POST", "/ai/parse-booking", { token: user, body: { text: "hi" } })).status, 429);
  });
});
