import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import bcrypt from "bcrypt";
import mongoose, { Types } from "mongoose";
import { moveEmbeddedTrips } from "../src/lib/move-trips";
import { startTestApp, type TestApp } from "./helpers/app";
let t: TestApp;
let signAccessToken: (userId: string) => string;
before(async () => {
  t = await startTestApp();
  // src/lib/tokens reads JWT_SECRET at import time, so it's loaded after
  // startTestApp has set the test environment.
  ({ signAccessToken } = require("../src/lib/tokens") as typeof import("../src/lib/tokens"));
});
after(async () => {
  await t.stop();
});
const users = () => mongoose.connection.collection("users");
const tripsCollection = () => mongoose.connection.collection("trips");
let userCounter = 0;
function embeddedTrip(title: string) {
  return {
    _id: new Types.ObjectId(),
    title,
    destination: "Old place",
    startDate: new Date("2025-01-01T00:00:00.000Z"),
    endDate: new Date("2025-01-03T00:00:00.000Z"),
    coverColor: "00AA00",
    budgetCurrency: "INR",
    itinerary: [
      {
        _id: new Types.ObjectId(),
        text: "Museum",
        date: new Date("2025-01-02T00:00:00.000Z"),
        completed: true,
        priority: 2,
        location: "Centre",
      },
    ],
    packingItems: [{ _id: new Types.ObjectId(), text: "Scarf", category: "Clothes", packed: false }],
    expenses: [
      {
        _id: new Types.ObjectId(),
        title: "Ticket",
        amount: 250,
        currency: "EUR",
        category: "Fun",
        date: new Date("2025-01-02T00:00:00.000Z"),
      },
    ],
  };
}
/** A user saved by the old server: trips embedded in the user document. */
async function insertOldUser(trips: ReturnType<typeof embeddedTrip>[]) {
  const _id = new Types.ObjectId();
  await users().insertOne({
    _id,
    username: "old",
    userEmail: `old-${++userCounter}@test.dev`,
    password: await bcrypt.hash("password123", 4),
    location: { type: "Point", coordinates: [0, 0] },
    isDiscoverable: false,
    recoveryCodeHashes: [],
    trips,
  });
  return _id;
}
describe("moving embedded trips", () => {
  it("moves them on the first GET /trips, keeping every _id", async () => {
    const trips = [embeddedTrip("First"), embeddedTrip("Second")];
    const userId = await insertOldUser(trips);
    const r = await t.request("GET", "/trips", { token: signAccessToken(userId.toString()) });
    assert.equal(r.status, 200);
    const data = r.json.data;
    assert.deepEqual(
      data.map((x: { _id: string }) => x._id),
      trips.map((x) => x._id.toString())
    );
    for (const [i, trip] of trips.entries()) {
      assert.equal(data[i].title, trip.title);
      assert.equal(data[i].itinerary[0]._id, trip.itinerary[0]._id.toString());
      assert.equal(data[i].itinerary[0].completed, true);
      assert.equal(data[i].packingItems[0]._id, trip.packingItems[0]._id.toString());
      assert.equal(data[i].expenses[0]._id, trip.expenses[0]._id.toString());
      assert.equal(data[i].expenses[0].currency, "EUR");
      assert.equal(data[i].userId, undefined);
    }
    const user = await users().findOne({ _id: userId });
    assert.equal(user?.trips, undefined);
    assert.equal(await tripsCollection().countDocuments({ userId }), 2);
    // A second call has nothing left to do.
    assert.deepEqual(await moveEmbeddedTrips(userId), { moved: 0, alreadyMoved: 0 });
  });
  it("moves them on the first item request too", async () => {
    const trip = embeddedTrip("Via items");
    const userId = await insertOldUser([trip]);
    const r = await t.request("GET", `/trips/${trip._id}/expenses`, {
      token: signAccessToken(userId.toString()),
    });
    assert.equal(r.status, 200);
    assert.equal(r.json.data[0]._id, trip.expenses[0]._id.toString());
  });
  it("never overwrites a copy that was already made and edited", async () => {
    const trip = embeddedTrip("Original");
    const userId = await insertOldUser([trip]);
    // As if an earlier run copied the trip, the user then edited it, and
    // the run stopped before removing the embedded array.
    await tripsCollection().insertOne({ ...trip, title: "Edited", userId });
    assert.deepEqual(await moveEmbeddedTrips(userId), { moved: 0, alreadyMoved: 1 });
    const copy = await tripsCollection().findOne({ _id: trip._id });
    assert.equal(copy?.title, "Edited");
    assert.equal((await users().findOne({ _id: userId }))?.trips, undefined);
  });
  it("keeps the array if a trip was added mid-move, and copies it next time", async () => {
    const first = embeddedTrip("Before");
    const late = embeddedTrip("Added by the old server");
    const userId = await insertOldUser([first]);
    // Simulates the old server instance (still running during a deploy)
    // pushing a trip between the copy and the unset.
    const collection = tripsCollection();
    const realBulkWrite = collection.bulkWrite.bind(collection);
    collection.bulkWrite = (async (...args: Parameters<typeof realBulkWrite>) => {
      const result = await realBulkWrite(...args);
      await users().updateOne({ _id: userId }, { $push: { trips: late } } as never);
      return result;
    }) as typeof collection.bulkWrite;
    try {
      assert.deepEqual(await moveEmbeddedTrips(userId), { moved: 1, alreadyMoved: 0 });
    } finally {
      delete (collection as { bulkWrite?: unknown }).bulkWrite;
    }
    assert.equal((await users().findOne({ _id: userId }))?.trips.length, 2);
    assert.deepEqual(await moveEmbeddedTrips(userId), { moved: 1, alreadyMoved: 1 });
    assert.equal((await users().findOne({ _id: userId }))?.trips, undefined);
    const ids = (await tripsCollection().find({ userId }).toArray()).map((x) => x._id.toString()).sort();
    assert.deepEqual(ids, [first._id.toString(), late._id.toString()].sort());
  });
  it("leaves other users' trips alone", async () => {
    const fresh = await t.registerUser("fresh");
    await t.request("POST", "/trips", {
      token: fresh.accessToken,
      body: { title: "Mine", destination: "Pune", startDate: "2026-01-01", endDate: "2026-01-02" },
    });
    const userId = await insertOldUser([embeddedTrip("Someone else's")]);
    await t.request("GET", "/trips", { token: signAccessToken(userId.toString()) });
    const mine = (await t.request("GET", "/trips", { token: fresh.accessToken })).json.data;
    assert.deepEqual(
      mine.map((x: { title: string }) => x.title),
      ["Mine"]
    );
  });
});
