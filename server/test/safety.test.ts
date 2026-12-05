import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";
import Report from "../src/models/reportSchema";

let t: TestApp;
let amy: TestUser;
let ben: TestUser;
let cal: TestUser;

before(async () => {
  t = await startTestApp();
  amy = await t.registerUser("amy");
  ben = await t.registerUser("ben");
  cal = await t.registerUser("cal");
  for (const u of [amy, ben, cal]) {
    await t.request("PUT", "/users/location", {
      token: u.accessToken,
      body: { lat: 12.97, lng: 77.59, isDiscoverable: true },
    });
  }
});

after(async () => {
  await t.stop();
});

const UNKNOWN_ID = "0123456789abcdef01234567";

// Messages are ordered by createdAt, so sends that must keep their order
// wait a moment rather than risk two landing in the same millisecond.
const tick = () => new Promise((resolve) => setTimeout(resolve, 5));

const nearbyNames = async (u: TestUser) => {
  const r = await t.request("GET", "/travelers/nearby", { token: u.accessToken });
  return (r.json.data ?? []).map((x: { username: string }) => x.username);
};
const send = (from: TestUser, to: TestUser, text: string) =>
  t.request("POST", "/messages", { token: from.accessToken, body: { receiverId: to.id, text } });
const block = (by: TestUser, userId: unknown) =>
  t.request("POST", "/users/blocks", { token: by.accessToken, body: { userId } });
const unblock = (by: TestUser, userId: string) =>
  t.request("DELETE", `/users/blocks/${userId}`, { token: by.accessToken });
const report = (by: TestUser, body: unknown) =>
  t.request("POST", "/reports", { token: by.accessToken, body });

describe("blocking", () => {
  it("both see each other before a block", async () => {
    assert.ok((await nearbyNames(amy)).includes("ben"));
    assert.ok((await nearbyNames(ben)).includes("amy"));
  });

  it("rejects blocking yourself, an invalid id and an unknown traveler", async () => {
    let r = await block(amy, amy.id);
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "You can't block yourself");
    assert.equal((await block(amy, "not-an-id")).status, 400);
    assert.equal((await block(amy, undefined)).status, 400);
    r = await block(amy, UNKNOWN_ID);
    assert.equal(r.status, 404);
    assert.equal(r.json.message, "That traveler no longer exists");
  });

  it("blocks, and blocking twice is fine with no duplicate", async () => {
    let r = await block(amy, ben.id);
    assert.equal(r.status, 200);
    assert.equal(r.json.message, "Traveler blocked");
    r = await block(amy, ben.id);
    assert.equal(r.status, 200);
    const stored = await t.models.User.findById(amy.id).select("blockedUserIds");
    assert.deepEqual(stored!.blockedUserIds.map(String), [ben.id]);
  });

  it("lists blocked travelers with their usernames", async () => {
    const r = await t.request("GET", "/users/blocks", { token: amy.accessToken });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.data, [{ userId: ben.id, username: "ben" }]);
  });

  it("hides both sides from each other in Nearby", async () => {
    const amySees = await nearbyNames(amy);
    assert.ok(!amySees.includes("ben"));
    assert.ok(amySees.includes("cal"));
    const benSees = await nearbyNames(ben);
    assert.ok(!benSees.includes("amy"));
    assert.ok(benSees.includes("cal"));
  });

  it("refuses messages in both directions with different texts", async () => {
    let r = await send(ben, amy, "hello?");
    assert.equal(r.status, 403);
    // The same text as for an opted-out traveler, so ben can't tell.
    assert.equal(r.json.message, "This traveler isn't accepting new messages");
    r = await send(amy, ben, "hi");
    assert.equal(r.status, 403);
    assert.equal(r.json.message, "You've blocked this traveler. Unblock them to send a message.");
  });

  it("keeps the history readable", async () => {
    const r = await t.request("GET", `/messages/${ben.id}`, { token: amy.accessToken });
    assert.equal(r.status, 200);
    assert.equal(r.json.success, true);
  });

  it("doesn't include the block list in the login response", async () => {
    const r = await t.request("POST", "/login", {
      body: { userEmail: amy.email, password: amy.password },
    });
    assert.equal(r.json.success, true);
    assert.equal(r.json.data.blockedUserIds, undefined);
  });

  it("unblocks (idempotently) and restores Nearby and messaging", async () => {
    assert.equal((await unblock(amy, "not-an-id")).status, 400);
    let r = await unblock(amy, ben.id);
    assert.equal(r.status, 200);
    assert.equal(r.json.message, "Traveler unblocked");
    r = await unblock(amy, ben.id);
    assert.equal(r.status, 200);
    assert.ok((await nearbyNames(amy)).includes("ben"));
    assert.ok((await nearbyNames(ben)).includes("amy"));
    assert.equal((await send(ben, amy, "hello again")).status, 201);
    assert.equal((await send(amy, ben, "hi ben")).status, 201);
    r = await t.request("GET", "/users/blocks", { token: amy.accessToken });
    assert.deepEqual(r.json.data, []);
  });
});

describe("reporting", () => {
  before(async () => {
    for (let i = 1; i <= 25; i++) {
      const r = await send(i % 2 ? amy : cal, i % 2 ? cal : amy, `m${i}`);
      assert.equal(r.status, 201);
      await tick();
    }
  });

  it("rejects a bad reason, a long note, yourself and an unknown traveler", async () => {
    let r = await report(amy, { reportedUserId: cal.id, reason: "boring" });
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "Choose a reason for the report");
    r = await report(amy, { reportedUserId: cal.id, reason: "spam", note: "x".repeat(501) });
    assert.equal(r.status, 400);
    r = await report(amy, { reportedUserId: amy.id, reason: "spam" });
    assert.equal(r.status, 400);
    r = await report(amy, { reportedUserId: UNKNOWN_ID, reason: "spam" });
    assert.equal(r.status, 404);
    assert.equal(await Report.countDocuments(), 0);
  });

  it("stores the reason, note and exactly the last 20 messages, oldest first", async () => {
    const r = await report(amy, { reportedUserId: cal.id, reason: "harassment", note: "  rude  " });
    assert.equal(r.status, 201);
    assert.equal(r.json.message, "Report sent. Thanks for letting us know.");
    const stored = await Report.findOne({ reporterId: amy.id }).lean();
    assert.ok(stored);
    assert.equal(String(stored.reportedUserId), cal.id);
    assert.equal(stored.reason, "harassment");
    assert.equal(stored.note, "rude");
    assert.equal(stored.status, "open");
    assert.deepEqual(
      stored.messages.map((m) => m.text),
      Array.from({ length: 20 }, (_, i) => `m${i + 6}`)
    );
    assert.equal(String(stored.messages[19].senderId), amy.id);
  });

  it("changes nothing for the reported traveler", async () => {
    assert.ok((await nearbyNames(amy)).includes("cal"));
    assert.equal((await send(cal, amy, "still here")).status, 201);
  });

  it("rejects a report from an account deleted while its access token is still valid", async () => {
    const gone = await t.registerUser("gone");
    await t.models.User.deleteOne({ _id: gone.id });
    const r = await report(gone, { reportedUserId: cal.id, reason: "spam" });
    assert.equal(r.status, 404);
    assert.equal(await Report.countDocuments({ reporterId: gone.id }), 0);
  });

  it("allows 10 reports a day per traveler", async () => {
    const rex = await t.registerUser("rex");
    for (let i = 0; i < 10; i++) {
      assert.equal((await report(rex, { reportedUserId: cal.id, reason: "spam" })).status, 201);
    }
    const r = await report(rex, { reportedUserId: cal.id, reason: "spam" });
    assert.equal(r.status, 429);
  });
});
