import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";

let t: TestApp;
before(async () => {
  t = await startTestApp();
});
after(async () => {
  await t.stop();
});

const setLocation = (u: TestUser, body: unknown) =>
  t.request("PUT", "/users/location", { token: u.accessToken, body });
const nearby = (u: TestUser) => t.request("GET", "/travelers/nearby", { token: u.accessToken });
const names = (r: { json: { data?: { username: string }[] } }) =>
  (r.json.data ?? []).map((x) => x.username);

describe("nearby travelers", () => {
  let alice: TestUser;
  let bob: TestUser;
  let carol: TestUser;

  before(async () => {
    alice = await t.registerUser("alice");
    bob = await t.registerUser("bob");
    // Discoverable, but never shares a location.
    carol = await t.registerUser("carol");
  });

  it("tells a non-discoverable user to turn discoverability on", async () => {
    const r = await nearby(alice);
    assert.equal(r.json.success, false);
    assert.match(r.json.message, /discoverability/);
  });

  it("rejects bad coordinates and a non-boolean isDiscoverable", async () => {
    assert.equal((await setLocation(alice, { lat: 999, lng: 10 })).status, 400);
    assert.equal((await setLocation(alice, { lat: 19, lng: 200 })).status, 400);
    assert.equal((await setLocation(alice, { lat: "19", lng: "72" })).status, 400);
    assert.equal((await setLocation(alice, { isDiscoverable: "yes" })).status, 400);
  });

  it("tells a discoverable user without a location to share it", async () => {
    assert.equal((await setLocation(carol, { isDiscoverable: true })).status, 200);
    const r = await nearby(carol);
    assert.equal(r.json.success, false);
    assert.match(r.json.message, /location/i);
  });

  it("finds a discoverable traveler nearby, in whole kilometres", async () => {
    assert.equal((await setLocation(alice, { lat: 19.07612, lng: 72.87765, isDiscoverable: true })).status, 200);
    assert.equal((await setLocation(bob, { lat: 19.1, lng: 72.9, isDiscoverable: true })).status, 200);
    const r = await nearby(alice);
    assert.equal(r.json.success, true);
    assert.ok(names(r).includes("bob"));
    const row = r.json.data.find((x: { username: string }) => x.username === "bob");
    assert.ok(Number.isInteger(row.distanceKm));
    assert.ok(row.distanceKm >= 1);
  });

  it("excludes discoverable users who never shared a location", async () => {
    assert.ok(!names(await nearby(alice)).includes("carol"));
  });

  it("stores coordinates rounded to 2 decimal places", async () => {
    const stored = await t.models.User.findById(alice.id);
    assert.deepEqual(stored!.location.coordinates, [72.88, 19.08]);
  });

  it("excludes a location older than 7 days", async () => {
    await t.models.User.updateOne(
      { _id: bob.id },
      { locationUpdatedAt: new Date(Date.now() - 8 * 24 * 60 * 60 * 1000) }
    );
    assert.ok(!names(await nearby(alice)).includes("bob"));
    // Back to fresh for the next test.
    await setLocation(bob, { lat: 19.1, lng: 72.9 });
    assert.ok(names(await nearby(alice)).includes("bob"));
  });

  it("opting out clears the location and removes the user from results", async () => {
    assert.equal((await setLocation(bob, { isDiscoverable: false })).status, 200);
    const stored = await t.models.User.findById(bob.id);
    assert.deepEqual(stored!.location.coordinates, [0, 0]);
    assert.equal(stored!.locationUpdatedAt, undefined);
    assert.ok(!names(await nearby(alice)).includes("bob"));
  });
});
