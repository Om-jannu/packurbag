import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";
let t: TestApp;
let owner: TestUser;
let other: TestUser;
before(async () => {
  t = await startTestApp();
  owner = await t.registerUser("owner");
  other = await t.registerUser("other");
});
after(async () => {
  await t.stop();
});
const call = (user: TestUser, method: string, path: string, body?: unknown) =>
  t.request(method, path, { token: user.accessToken, body });
const minimalTrip = (title: string) => ({
  title,
  destination: "Goa",
  startDate: "2026-12-01T00:00:00.000Z",
  endDate: "2026-12-05T00:00:00.000Z",
});
async function createTrip(user: TestUser, title: string): Promise<string> {
  const r = await call(user, "POST", "/trips", minimalTrip(title));
  assert.equal(r.status, 201);
  const trips = (await call(user, "GET", "/trips")).json.data;
  return trips.find((x: { title: string }) => x.title === title)._id;
}
describe("trip response shape and defaults", () => {
  let tripId: string;
  before(async () => {
    tripId = await createTrip(owner, "Shape");
  });
  it("returns trips with their fields and arrays, without userId", async () => {
    const r = await call(owner, "GET", "/trips");
    assert.equal(r.status, 200);
    assert.equal(r.json.success, true);
    assert.equal(r.json.message, "Trips found");
    const trip = r.json.data.find((x: { _id: string }) => x._id === tripId);
    assert.deepEqual(Object.keys(trip).sort(), [
      "_id",
      "budgetCurrency",
      "coverColor",
      "destination",
      "endDate",
      "expenses",
      "itinerary",
      "packingItems",
      "startDate",
      "title",
    ]);
    assert.equal(trip.coverColor, "FF6B4A");
    assert.equal(trip.budgetCurrency, "INR");
    assert.equal(trip.startDate, "2026-12-01T00:00:00.000Z");
    assert.deepEqual([trip.itinerary, trip.packingItems, trip.expenses], [[], [], []]);
  });
  it("applies the item defaults", async () => {
    let r = await call(owner, "POST", `/trips/${tripId}/itinerary`, {
      text: "Beach",
      date: "2026-12-02T10:00:00.000Z",
    });
    assert.equal(r.status, 201);
    const item = (await call(owner, "GET", `/trips/${tripId}/itinerary`)).json.data[0];
    assert.equal(item.completed, false);
    assert.equal(item.priority, 0);
    assert.equal(item.location, "");
    assert.ok(item._id);
    assert.ok(item.dateOfCreation);
    r = await call(owner, "POST", `/trips/${tripId}/packing`, { text: "Hat" });
    assert.equal(r.status, 201);
    const packing = (await call(owner, "GET", `/trips/${tripId}/packing`)).json.data[0];
    assert.equal(packing.category, "General");
    assert.equal(packing.packed, false);
    assert.ok(packing._id);
    r = await call(owner, "POST", `/trips/${tripId}/expenses`, { title: "Taxi", amount: 300 });
    assert.equal(r.status, 201);
    assert.equal(r.json.message, "Expense added");
    const expense = r.json.data;
    assert.ok(expense._id);
    assert.equal(expense.title, "Taxi");
    assert.equal(expense.amount, 300);
    assert.equal(expense.currency, "INR");
    assert.equal(expense.category, "Other");
    assert.ok(expense.date);
    const listed = (await call(owner, "GET", `/trips/${tripId}/expenses`)).json.data;
    assert.deepEqual(listed, [expense]);
  });
  it("keeps trips in creation order", async () => {
    for (const title of ["Order 1", "Order 2", "Order 3"]) await createTrip(owner, title);
    const titles = (await call(owner, "GET", "/trips")).json.data.map((x: { title: string }) => x.title);
    assert.deepEqual(titles.filter((x: string) => x.startsWith("Order")), ["Order 1", "Order 2", "Order 3"]);
  });

  it("stores dates sent without an offset as UTC, whatever the server's timezone", async () => {
    // The v1.1.0 app sends dates like this. Run under TZ=Asia/Kolkata to see
    // the difference: read as local time, 20:00 would come back as 14:30Z.
    const r = await call(owner, "POST", "/trips", {
      title: "No offset",
      destination: "Goa",
      startDate: "2026-12-01T20:00:00.000",
      endDate: "2026-12-02T00:00:00.000",
    });
    assert.equal(r.status, 201);
    let trip = (await call(owner, "GET", "/trips")).json.data.find((x: { title: string }) => x.title === "No offset");
    const added = await call(owner, "POST", `/trips/${trip._id}/itinerary`, {
      text: "Dinner",
      date: "2026-12-01T20:00:00.000",
    });
    assert.equal(added.status, 201);
    trip = (await call(owner, "GET", "/trips")).json.data.find((x: { title: string }) => x.title === "No offset");
    assert.equal(trip.startDate, "2026-12-01T20:00:00.000Z");
    assert.equal(trip.endDate, "2026-12-02T00:00:00.000Z");
    assert.equal(trip.itinerary[0].date, "2026-12-01T20:00:00.000Z");
  });
  it("also reads offset-less dates with microseconds as UTC", async () => {
    // Dart's toIso8601String() adds microseconds, as in DateTime.now() on v1.1.0.
    const r = await call(owner, "POST", "/trips", {
      title: "Microseconds",
      destination: "Goa",
      startDate: "2026-12-01T20:00:00.123456",
      endDate: "2026-12-02T00:00:00.000",
    });
    assert.equal(r.status, 201);
    const trip = (await call(owner, "GET", "/trips")).json.data.find((x: { title: string }) => x.title === "Microseconds");
    assert.equal(trip.startDate, "2026-12-01T20:00:00.123Z");
  });
});
describe("ownership and ids", () => {
  let tripId: string;
  let itemId: string;
  let packingId: string;
  let expenseId: string;
  before(async () => {
    tripId = await createTrip(owner, "Private");
    await call(owner, "POST", `/trips/${tripId}/itinerary`, { text: "Fort", date: "2026-12-02T00:00:00.000Z" });
    await call(owner, "POST", `/trips/${tripId}/packing`, { text: "Passport" });
    expenseId = (await call(owner, "POST", `/trips/${tripId}/expenses`, { title: "Hotel", amount: 5000 })).json
      .data._id;
    itemId = (await call(owner, "GET", `/trips/${tripId}/itinerary`)).json.data[0]._id;
    packingId = (await call(owner, "GET", `/trips/${tripId}/packing`)).json.data[0]._id;
  });
  it("gives another user 404 everywhere and changes nothing", async () => {
    const before = (await call(owner, "GET", "/trips")).json.data.find((x: { _id: string }) => x._id === tripId);
    const attempts: [string, string, unknown?][] = [
      ["GET", `/trips/${tripId}/itinerary`],
      ["GET", `/trips/${tripId}/packing`],
      ["GET", `/trips/${tripId}/expenses`],
      ["PUT", `/trips/${tripId}`, { title: "Hacked" }],
      ["POST", `/trips/${tripId}/itinerary`, { text: "x", date: "2026-12-02T00:00:00.000Z" }],
      ["PUT", `/trips/${tripId}/itinerary/${itemId}`, { text: "Hacked" }],
      ["PUT", `/trips/${tripId}/itinerary/${itemId}/completedStatus`, { completed: true }],
      ["DELETE", `/trips/${tripId}/itinerary/${itemId}`],
      ["POST", `/trips/${tripId}/packing`, { text: "x" }],
      ["PUT", `/trips/${tripId}/packing/${packingId}`, { text: "Hacked" }],
      ["PUT", `/trips/${tripId}/packing/${packingId}/packedStatus`, { packed: true }],
      ["DELETE", `/trips/${tripId}/packing/${packingId}`],
      ["POST", `/trips/${tripId}/expenses`, { title: "x", amount: 1 }],
      ["PUT", `/trips/${tripId}/expenses/${expenseId}`, { title: "Hacked" }],
      ["DELETE", `/trips/${tripId}/expenses/${expenseId}`],
      ["DELETE", `/trips/${tripId}`],
    ];
    for (const [method, path, body] of attempts) {
      const r = await call(other, method, path, body);
      assert.equal(r.status, 404, `${method} ${path}`);
      assert.equal(r.json.message, "Trip not found", `${method} ${path}`);
    }
    const afterwards = (await call(owner, "GET", "/trips")).json.data.find((x: { _id: string }) => x._id === tripId);
    assert.deepEqual(afterwards, before);
    assert.equal((await call(other, "GET", "/trips")).json.data.length, 0);
  });
  it("answers invalid trip ids with 404", async () => {
    for (const [method, path] of [
      ["GET", "/trips/not-an-id/itinerary"],
      ["PUT", "/trips/not-an-id"],
      ["DELETE", "/trips/not-an-id"],
      ["DELETE", "/trips/not-an-id/expenses/also-bad"],
    ]) {
      const r = await call(owner, method, path, method === "PUT" ? { title: "x" } : undefined);
      assert.equal(r.status, 404, `${method} ${path}`);
      assert.equal(r.json.message, "Trip not found");
    }
  });
  it("answers invalid or unknown item ids with the item 404", async () => {
    const unknown = "0123456789abcdef01234567";
    const cases: [string, string, unknown, string][] = [
      ["PUT", `/trips/${tripId}/itinerary/bad`, { text: "x" }, "Itinerary item not found"],
      ["DELETE", `/trips/${tripId}/itinerary/${unknown}`, undefined, "Itinerary item not found"],
      ["PUT", `/trips/${tripId}/packing/${unknown}/packedStatus`, { packed: true }, "Packing item not found"],
      ["DELETE", `/trips/${tripId}/packing/bad`, undefined, "Packing item not found"],
      ["PUT", `/trips/${tripId}/expenses/bad`, { title: "x" }, "Expense not found"],
      ["DELETE", `/trips/${tripId}/expenses/${unknown}`, undefined, "Expense not found"],
    ];
    for (const [method, path, body, message] of cases) {
      const r = await call(owner, method, path, body);
      assert.equal(r.status, 404, `${method} ${path}`);
      assert.equal(r.json.message, message);
    }
  });
  it("edits and deletes items in place", async () => {
    let r = await call(owner, "PUT", `/trips/${tripId}/itinerary/${itemId}`, { text: "Old fort", priority: 3 });
    assert.equal(r.json.message, "Itinerary item updated");
    const item = (await call(owner, "GET", `/trips/${tripId}/itinerary`)).json.data[0];
    assert.equal(item.text, "Old fort");
    assert.equal(item.priority, 3);
    assert.equal(item._id, itemId);
    r = await call(owner, "PUT", `/trips/${tripId}/expenses/${expenseId}`, { amount: 4500 });
    assert.equal(r.json.message, "Expense updated");
    const expense = (await call(owner, "GET", `/trips/${tripId}/expenses`)).json.data[0];
    assert.equal(expense.amount, 4500);
    assert.equal(expense.title, "Hotel");
    r = await call(owner, "DELETE", `/trips/${tripId}/packing/${packingId}`);
    assert.equal(r.json.message, "Packing item deleted");
    assert.equal((await call(owner, "GET", `/trips/${tripId}/packing`)).json.data.length, 0);
    r = await call(owner, "DELETE", `/trips/${tripId}`);
    assert.equal(r.json.message, "Trip deleted successfully");
    assert.equal((await call(owner, "DELETE", `/trips/${tripId}`)).status, 404);
  });
});
describe("limits and concurrency", () => {
  it("caps a packing list at 300 items", async () => {
    const tripId = await createTrip(owner, "Packing limit");
    const path = `/trips/${tripId}/packing`;
    for (let batch = 0; batch < 3; batch++) {
      const items = Array.from({ length: 100 }, (_, i) => ({ text: `item ${batch}-${i}` }));
      assert.equal((await call(owner, "POST", path, items)).status, 201);
    }
    const r = await call(owner, "POST", path, { text: "one too many" });
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "A packing list can have up to 300 items");
    assert.equal((await call(owner, "GET", path)).json.data.length, 300);
  });
  it("keeps all 20 itinerary items added at the same time", async () => {
    const tripId = await createTrip(owner, "Parallel adds");
    const results = await Promise.all(
      Array.from({ length: 20 }, (_, i) =>
        call(owner, "POST", `/trips/${tripId}/itinerary`, { text: `stop ${i}`, date: "2026-12-02T00:00:00.000Z" })
      )
    );
    assert.ok(results.every((r) => r.status === 201));
    const items = (await call(owner, "GET", `/trips/${tripId}/itinerary`)).json.data;
    assert.equal(items.length, 20);
    assert.equal(new Set(items.map((x: { text: string }) => x.text)).size, 20);
  });
  it("keeps every packed toggle made at the same time", async () => {
    const tripId = await createTrip(owner, "Parallel toggles");
    const path = `/trips/${tripId}/packing`;
    await call(owner, "POST", path, Array.from({ length: 10 }, (_, i) => ({ text: `thing ${i}` })));
    const ids = (await call(owner, "GET", path)).json.data.map((x: { _id: string }) => x._id);
    const results = await Promise.all(
      ids.map((id: string) => call(owner, "PUT", `${path}/${id}/packedStatus`, { packed: true }))
    );
    assert.ok(results.every((r) => r.status === 200));
    const items = (await call(owner, "GET", path)).json.data;
    assert.ok(items.every((x: { packed: boolean }) => x.packed === true));
  });
});

describe("trip creation response and bulk itinerary", () => {
  const item = (text: string) => ({ text, date: "2026-12-02T00:00:00.000Z" });

  it("returns the new trip id when creating a trip", async () => {
    const r = await call(owner, "POST", "/trips", minimalTrip("With id"));
    assert.equal(r.status, 201);
    assert.equal(r.json.success, true);
    assert.equal(r.json.message, "Trip added successfully");
    const stored = (await call(owner, "GET", "/trips")).json.data.find(
      (x: { title: string }) => x.title === "With id"
    );
    assert.equal(r.json.data._id, stored._id);
  });

  it("adds an array of itinerary items", async () => {
    const tripId = await createTrip(owner, "Bulk add");
    const r = await call(owner, "POST", `/trips/${tripId}/itinerary`, [
      item("a"),
      { ...item("b"), location: "Fort", priority: 2 },
      item("c"),
    ]);
    assert.equal(r.status, 201);
    const items = (await call(owner, "GET", `/trips/${tripId}/itinerary`)).json.data;
    assert.deepEqual(items.map((x: { text: string }) => x.text), ["a", "b", "c"]);
    assert.equal(items[1].location, "Fort");
    assert.ok(items.every((x: { dateOfCreation?: string }) => x.dateOfCreation));
  });

  it("still accepts a single object", async () => {
    const tripId = await createTrip(owner, "Single add");
    const r = await call(owner, "POST", `/trips/${tripId}/itinerary`, item("solo"));
    assert.equal(r.status, 201);
    assert.equal(r.json.message, "Itinerary item added");
    assert.equal((await call(owner, "GET", `/trips/${tripId}/itinerary`)).json.data.length, 1);
  });

  it("rejects more than 50 items in one request and an empty array", async () => {
    const tripId = await createTrip(owner, "Bulk too many");
    const path = `/trips/${tripId}/itinerary`;
    const tooMany = Array.from({ length: 51 }, (_, i) => item(`s${i}`));
    assert.equal((await call(owner, "POST", path, tooMany)).status, 400);
    assert.equal((await call(owner, "POST", path, [])).status, 400);
    assert.equal((await call(owner, "GET", path)).json.data.length, 0);
  });

  it("adds nothing when one element is invalid", async () => {
    const tripId = await createTrip(owner, "Bulk invalid");
    const path = `/trips/${tripId}/itinerary`;
    for (const bad of [{ text: "", date: "2026-12-02" }, "nope", null, [1]]) {
      const r = await call(owner, "POST", path, [item("ok"), bad]);
      assert.equal(r.status, 400);
    }
    assert.equal((await call(owner, "GET", path)).json.data.length, 0);
  });

  it("adds nothing when the batch would pass 200 items per trip", async () => {
    const tripId = await createTrip(owner, "Bulk cap");
    const path = `/trips/${tripId}/itinerary`;
    for (let batch = 0; batch < 3; batch++) {
      const items = Array.from({ length: 50 }, (_, i) => item(`b${batch}-${i}`));
      assert.equal((await call(owner, "POST", path, items)).status, 201);
    }
    const nextFifty = Array.from({ length: 50 }, (_, i) => item(`c${i}`));
    assert.equal((await call(owner, "POST", path, nextFifty)).status, 201);
    const r = await call(owner, "POST", path, [item("one"), item("two")]);
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "A trip can have up to 200 activities");
    assert.equal((await call(owner, "GET", path)).json.data.length, 200);
  });

  it("doesn't let another user add items in bulk", async () => {
    const tripId = await createTrip(owner, "Bulk owner only");
    const r = await call(other, "POST", `/trips/${tripId}/itinerary`, [item("x")]);
    assert.equal(r.status, 404);
  });
});
