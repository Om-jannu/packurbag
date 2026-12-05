import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp, type TestResponse } from "./helpers/app";

let t: TestApp;
let token = "";
before(async () => {
  t = await startTestApp();
  token = (await t.registerUser("validator")).accessToken;
});
after(async () => {
  await t.stop();
});

function assert400(r: TestResponse, message?: RegExp) {
  assert.equal(r.status, 400, `expected 400, got ${r.status} ${r.json?.message}`);
  if (message) assert.match(r.json.message, message);
}
const post = (path: string, body: unknown) => t.request("POST", path, { token, body });
const put = (path: string, body: unknown) => t.request("PUT", path, { token, body });
const get = (path: string) => t.request("GET", path, { token });

const goodTrip = {
  title: "Goa",
  destination: "Goa, India",
  startDate: "2026-12-20T00:00:00.000",
  endDate: "2026-12-27T00:00:00.000",
  coverColor: "FF6B4A",
  budgetAmount: 30000,
  budgetCurrency: "inr",
};

describe("malformed bodies", () => {
  it("answers invalid JSON with 400", async () => {
    assert400(await t.request("POST", "/login", { raw: "{not json" }), /valid JSON/);
  });

  it("answers a JSON null body with 400", async () => {
    assert400(await t.request("POST", "/login", { raw: "null" }));
  });

  it("answers an array body on /users/location with 400", async () => {
    assert400(await t.request("PUT", "/users/location", { token, raw: "[1,2]" }));
  });

  it("answers a 300 KB body with 413", async () => {
    const r = await t.request("POST", "/trips", {
      token,
      raw: JSON.stringify({ title: "x".repeat(300 * 1024) }),
    });
    assert.equal(r.status, 413);
  });
});

describe("trips, itinerary, packing and expenses", () => {
  let tripId = "";

  it("validates trips", async () => {
    assert400(await post("/trips", { ...goodTrip, title: "" }), /Title/);
    assert400(await post("/trips", { ...goodTrip, startDate: "banana" }), /Start date/);
    assert400(await post("/trips", { ...goodTrip, endDate: "2026-12-01T00:00:00.000" }), /End date/);
    assert400(await post("/trips", { ...goodTrip, budgetAmount: -5 }), /Budget/);
    assert400(await post("/trips", { ...goodTrip, budgetAmount: "lots" }), /Budget/);
    assert400(await post("/trips", { ...goodTrip, budgetCurrency: "RUPEES" }), /3-letter/);
    assert400(await post("/trips", { ...goodTrip, coverColor: "red" }), /hex/);
  });

  it("accepts a null budget, which the app sends when there is none", async () => {
    assert.equal((await post("/trips", { ...goodTrip, budgetAmount: null })).status, 201);
  });

  it("stores a valid trip with the currency uppercased", async () => {
    assert.equal((await post("/trips", goodTrip)).status, 201);
    const r = await get("/trips");
    const trip = r.json.data.find((x: { budgetAmount?: number }) => x.budgetAmount === 30000);
    assert.equal(trip.budgetCurrency, "INR");
    tripId = trip._id;
  });

  it("checks PUT dates against the stored start date", async () => {
    assert400(await put(`/trips/${tripId}`, { endDate: "2026-12-01T00:00:00.000" }), /End date/);
  });

  it("applies a partial PUT and keeps the other fields", async () => {
    const r = await put(`/trips/${tripId}`, { title: "Goa trip", itinerary: [], budgetAmount: null });
    assert.equal(r.json.success, true);
    const trips = await get("/trips");
    const updated = trips.json.data.find((x: { _id: string }) => x._id === tripId);
    assert.equal(updated.title, "Goa trip");
    assert.equal(updated.budgetAmount ?? null, null);
    assert.equal(updated.destination, "Goa, India");
  });

  it("validates itinerary items and the completed flag", async () => {
    const itinerary = `/trips/${tripId}/itinerary`;
    assert400(await post(itinerary, { text: "Beach", date: "2026-12-21T10:00:00.000", priority: 9 }), /Priority/);
    assert400(await post(itinerary, { text: "Beach", date: "nope" }), /Date/);
    const created = await post(itinerary, {
      text: "Beach",
      date: "2026-12-21T10:00:00.000",
      priority: 2,
      location: "Baga",
    });
    assert.equal(created.status, 201);
    const itemId = (await get(itinerary)).json.data[0]._id;
    assert400(await put(`${itinerary}/${itemId}/completedStatus`, { completed: "yes" }));
    assert.equal((await put(`${itinerary}/${itemId}/completedStatus`, { completed: true })).json.success, true);
    // The item PUT edits the text but leaves `completed` to its own route.
    await put(`${itinerary}/${itemId}`, { text: "Beach day", completed: false });
    const item = (await get(itinerary)).json.data[0];
    assert.equal(item.text, "Beach day");
    assert.equal(item.completed, true);
  });

  it("validates packing items and batches", async () => {
    const pk = `/trips/${tripId}/packing`;
    assert400(
      await post(pk, Array.from({ length: 101 }, (_, i) => ({ text: `item ${i}` }))),
      /at most 100/
    );
    assert400(await post(pk, []));
    assert400(await post(pk, [{ text: "Sunscreen", category: "Toiletries" }, { text: "" }]), /Item/);
    assert.equal((await post(pk, [{ text: "Sunscreen", category: "Toiletries" }, { text: "Hat" }])).status, 201);
    const items = (await get(pk)).json.data;
    assert.equal(items.find((p: { text: string }) => p.text === "Hat").category, "General");
    const hatId = items.find((p: { text: string }) => p.text === "Hat")._id;
    assert400(await put(`${pk}/${hatId}/packedStatus`, { packed: "yes" }));
    assert.equal((await put(`${pk}/${hatId}/packedStatus`, { packed: true })).json.success, true);
  });

  it("validates expenses", async () => {
    const ex = `/trips/${tripId}/expenses`;
    assert400(await post(ex, { title: "Dinner", amount: 0, currency: "INR" }), /Amount/);
    assert400(await post(ex, { title: "Dinner", amount: "12", currency: "INR" }), /Amount/);
    assert400(await post(ex, { title: "Dinner", amount: 1200, currency: "" }), /3-letter/);
    const r = await post(ex, {
      title: "Dinner",
      amount: 1200.5,
      currency: "usd",
      category: "Food",
      date: "2026-12-21T20:00:00.000",
    });
    assert.equal(r.status, 201);
    assert.equal(r.json.data.currency, "USD");
  });
});
