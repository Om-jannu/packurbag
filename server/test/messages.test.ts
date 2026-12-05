import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";

let t: TestApp;
let alice: TestUser;
let bob: TestUser;
let hermit: TestUser;
before(async () => {
  t = await startTestApp();
  alice = await t.registerUser("alice");
  bob = await t.registerUser("bob");
  // Never turns on discoverability.
  hermit = await t.registerUser("hermit");
  for (const u of [alice, bob]) {
    await t.request("PUT", "/users/location", {
      token: u.accessToken,
      body: { lat: 19.07, lng: 72.87, isDiscoverable: true },
    });
  }
});
after(async () => {
  await t.stop();
});

// Messages are ordered by createdAt, so the ordering tests wait a moment
// between sends rather than risk two landing in the same millisecond.
const tick = () => new Promise((resolve) => setTimeout(resolve, 5));
const send = (from: TestUser, receiverId: string, text: string) =>
  t.request("POST", "/messages", { token: from.accessToken, body: { receiverId, text } });
const conversation = (viewer: TestUser, otherId: string, query = "") =>
  t.request("GET", `/messages/${otherId}${query}`, { token: viewer.accessToken });

describe("sending", () => {
  it("rejects text over 1,000 characters", async () => {
    assert.equal((await send(alice, bob.id, "x".repeat(1001))).status, 400);
  });

  it("rejects messaging yourself", async () => {
    assert.equal((await send(alice, alice.id, "me")).status, 400);
  });

  it("rejects an invalid receiver id", async () => {
    assert.equal((await send(alice, "not-an-id", "hi")).status, 400);
  });

  it("answers an unknown receiver with 404", async () => {
    assert.equal((await send(alice, "0123456789abcdef01234567", "hi")).status, 404);
  });

  it("won't start a conversation with a non-discoverable traveler", async () => {
    const r = await send(alice, hermit.id, "hi");
    assert.equal(r.status, 403);
    assert.equal(r.json.message, "This traveler isn't accepting new messages");
  });

  it("sends with 201 and trims the text", async () => {
    const r = await send(alice, bob.id, "  hi bob  ");
    assert.equal(r.status, 201);
    assert.equal(r.json.data.text, "hi bob");
  });

  it("continues a conversation after the receiver opts out, once they replied", async () => {
    await tick();
    assert.equal((await send(bob, alice.id, "hi alice")).status, 201);
    await t.request("PUT", "/users/location", { token: bob.accessToken, body: { isDiscoverable: false } });
    await tick();
    assert.equal((await send(alice, bob.id, "still there?")).status, 201);
  });

  it("answers a sender whose account was deleted with 404 and stores nothing", async () => {
    // Their access token is still a valid JWT for up to 15 minutes.
    const ghost = await t.registerUser("ghost");
    await t.models.User.deleteOne({ _id: ghost.id });
    const r = await send(ghost, alice.id, "hi");
    assert.equal(r.status, 404);
    assert.equal(r.json.message, "User not found");
    assert.equal(await t.models.Message.countDocuments({ senderId: ghost.id }), 0);
  });

  it("has a 1-year TTL index on createdAt", async () => {
    const index = (await t.models.Message.collection.indexes()).find(
      (i) => i.key?.createdAt === 1 && Object.keys(i.key).length === 1
    );
    assert.equal(index?.expireAfterSeconds, 31_536_000);
  });
});

describe("reading", () => {
  it("returns the conversation oldest first", async () => {
    const r = await conversation(alice, bob.id);
    const texts = r.json.data.map((m: { text: string }) => m.text);
    assert.deepEqual(texts, ["hi bob", "hi alice", "still there?"]);
  });

  it("pages with limit and before", async () => {
    const latest = await conversation(alice, bob.id, "?limit=2");
    assert.deepEqual(
      latest.json.data.map((m: { text: string }) => m.text),
      ["hi alice", "still there?"]
    );
    const oldest = latest.json.data[0].createdAt;
    const older = await conversation(alice, bob.id, `?before=${encodeURIComponent(oldest)}`);
    assert.deepEqual(older.json.data.map((m: { text: string }) => m.text), ["hi bob"]);
  });

  it("returns only newer messages, oldest first, with after", async () => {
    const all = (await conversation(alice, bob.id)).json.data;
    const r = await conversation(alice, bob.id, `?after=${encodeURIComponent(all[0].createdAt)}`);
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.data.map((m: { text: string }) => m.text), ["hi alice", "still there?"]);
  });
  it("returns an empty list when nothing is newer than after", async () => {
    const all = (await conversation(alice, bob.id)).json.data;
    const newest = all[all.length - 1].createdAt;
    const r = await conversation(alice, bob.id, `?after=${encodeURIComponent(newest)}`);
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.data, []);
  });
  it("returns the next messages after the cursor when limit is set", async () => {
    const all = (await conversation(alice, bob.id)).json.data;
    const r = await conversation(
      alice,
      bob.id,
      `?after=${encodeURIComponent(all[0].createdAt)}&limit=1`
    );
    assert.deepEqual(r.json.data.map((m: { text: string }) => m.text), ["hi alice"]);
  });
  it("rejects a bad after date", async () => {
    const r = await conversation(alice, bob.id, "?after=banana");
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "after must be an ISO date");
  });
  it("rejects a bad before date and an invalid user id", async () => {
    assert.equal((await conversation(alice, bob.id, "?before=banana")).status, 400);
    assert.equal((await conversation(alice, "not-an-id")).status, 400);
  });
});

describe("rate limit", () => {
  it("lets a fresh sender send 60 messages and refuses the 61st with Retry-After", async () => {
    const sender = await t.registerUser("chatty");
    for (let i = 0; i < 60; i++) {
      const r = await send(sender, alice.id, `message ${i}`);
      assert.equal(r.status, 201, `message ${i} got ${r.status}`);
    }
    const r = await send(sender, alice.id, "one too many");
    assert.equal(r.status, 429);
    assert.ok(Number(r.headers.get("retry-after")) > 0);
  });
});
