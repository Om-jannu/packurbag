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

describe("itinerary cards", () => {
  const payload = () => ({
    v: 1,
    title: "Goa trip",
    destination: "Goa",
    startDate: "2026-12-01",
    endDate: "2026-12-05T00:00:00.000Z",
    items: [
      { text: "Beach", date: "2026-12-02T00:00:00.000Z", location: "Baga", priority: 2 },
      { text: "Fort", date: "2026-12-03" },
    ],
  });
  const card = (from: TestUser, to: string, body: Record<string, unknown>) =>
    t.request("POST", "/messages", {
      token: from.accessToken,
      body: { receiverId: to, text: "Goa trip\n- Beach", type: "itinerary", ...body },
    });
  let carol: TestUser;
  let dave: TestUser;
  before(async () => {
    carol = await t.registerUser("carol");
    dave = await t.registerUser("dave");
    for (const u of [carol, dave]) {
      await t.request("PUT", "/users/location", {
        token: u.accessToken,
        body: { lat: 19.07, lng: 72.87, isDiscoverable: true },
      });
    }
  });

  it("stores and returns an itinerary card with its text fallback", async () => {
    const r = await card(carol, dave.id, { payload: payload() });
    assert.equal(r.status, 201);
    assert.equal(r.json.data.type, "itinerary");
    assert.equal(r.json.data.text, "Goa trip\n- Beach");
    const got = (await conversation(dave, carol.id)).json.data;
    const msg = got[got.length - 1];
    assert.equal(msg.type, "itinerary");
    assert.deepEqual(msg.payload, {
      v: 1,
      title: "Goa trip",
      destination: "Goa",
      startDate: "2026-12-01",
      endDate: "2026-12-05",
      items: [
        { text: "Beach", date: "2026-12-02", location: "Baga", priority: 2 },
        { text: "Fort", date: "2026-12-03" },
      ],
    });
  });

  it("keeps plain messages free of type and payload", async () => {
    const r = await send(carol, dave.id, "just text");
    assert.equal(r.status, 201);
    assert.equal(r.json.data.type, undefined);
    assert.equal(r.json.data.payload, undefined);
    const explicit = await card(carol, dave.id, { type: "text", text: "explicit text" });
    assert.equal(explicit.status, 201);
    assert.equal(explicit.json.data.type, undefined);
    assert.equal(explicit.json.data.text, "explicit text");
  });

  it("drops unknown keys instead of storing them", async () => {
    const p = { ...payload(), secret: "x", items: [{ text: "A", date: "2026-12-02", budget: 99, id: "z" }] };
    const r = await card(carol, dave.id, { payload: { ...p, extra: { a: 1 } } });
    assert.equal(r.status, 201);
    const stored = await t.models.Message.findById(r.json.data._id).lean();
    assert.deepEqual(Object.keys(stored!.payload as object).sort(), [
      "destination",
      "endDate",
      "items",
      "startDate",
      "title",
      "v",
    ]);
    assert.deepEqual((stored!.payload as { items: object[] }).items, [{ text: "A", date: "2026-12-02" }]);
  });

  it("rejects invalid payloads", async () => {
    const bad: unknown[] = [
      undefined,
      null,
      "text",
      [],
      { ...payload(), v: 2 },
      { ...payload(), items: [] },
      { ...payload(), items: Array.from({ length: 101 }, () => ({ text: "x", date: "2026-12-02" })) },
      { ...payload(), items: [{ text: "x".repeat(501), date: "2026-12-02" }] },
      { ...payload(), items: [{ text: "x", date: "banana" }] },
      { ...payload(), items: [{ text: "x", date: "2026-12-02", priority: 9 }] },
      { ...payload(), items: ["nope"] },
      { ...payload(), title: "t".repeat(101) },
      { ...payload(), startDate: "0001-01-01" },
      { ...payload(), startDate: "2026-12-09", endDate: "2026-12-05" },
    ];
    for (const p of bad) {
      const r = await card(carol, dave.id, { payload: p });
      assert.equal(r.status, 400, JSON.stringify(p)?.slice(0, 80));
    }
  });

  it("rejects an oversized payload", async () => {
    const items = Array.from({ length: 100 }, () => ({
      text: "x".repeat(500),
      date: "2026-12-02",
      location: "y".repeat(200),
    }));
    const r = await card(carol, dave.id, { payload: { ...payload(), items } });
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "Itinerary is too large to share");
  });

  it("rejects a payload on a text message and unknown types", async () => {
    assert.equal((await card(carol, dave.id, { type: "text", payload: payload() })).status, 400);
    assert.equal((await send(carol, dave.id, "hi")).status, 201);
    const noType = await t.request("POST", "/messages", {
      token: carol.accessToken,
      body: { receiverId: dave.id, text: "hi", payload: payload() },
    });
    assert.equal(noType.status, 400);
    assert.equal((await card(carol, dave.id, { type: "video", payload: payload() })).status, 400);
  });

  it("still requires the text fallback and enforces its length", async () => {
    assert.equal((await card(carol, dave.id, { text: "", payload: payload() })).status, 400);
    assert.equal((await card(carol, dave.id, { text: "x".repeat(1001), payload: payload() })).status, 400);
  });

  it("refuses cards between blocked travelers", async () => {
    const erin = await t.registerUser("erin");
    const frank = await t.registerUser("frank");
    for (const u of [erin, frank]) {
      await t.request("PUT", "/users/location", {
        token: u.accessToken,
        body: { lat: 19.07, lng: 72.87, isDiscoverable: true },
      });
    }
    const block = await t.request("POST", "/users/blocks", {
      token: frank.accessToken,
      body: { userId: erin.id },
    });
    assert.ok(block.status < 300, `block returned ${block.status}`);
    const r = await card(erin, frank.id, { payload: payload() });
    assert.equal(r.status, 403);
    const back = await card(frank, erin.id, { payload: payload() });
    assert.equal(back.status, 403);
    assert.equal(await t.models.Message.countDocuments({ senderId: erin.id }), 0);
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
describe("read rate limit", () => {
  it("lets a user read a conversation 30 times a minute and refuses the 31st with Retry-After", async () => {
    const reader = await t.registerUser("reader");
    for (let i = 0; i < 30; i++) {
      const r = await conversation(reader, alice.id);
      assert.equal(r.status, 200, `read ${i} got ${r.status}`);
    }
    const r = await conversation(reader, alice.id);
    assert.equal(r.status, 429);
    assert.ok(Number(r.headers.get("retry-after")) > 0);
    // The limit is per user.
    assert.equal((await conversation(alice, bob.id)).status, 200);
  });

  it("does not limit a normal 4 second poll cadence (16 polls in a minute)", async () => {
    const poller = await t.registerUser("poller");
    for (let i = 0; i < 16; i++) {
      assert.equal((await conversation(poller, bob.id, "?after=2030-01-01T00:00:00.000Z")).status, 200);
    }
  });
});

describe("split request cards", () => {
  it("refuses to send a split_request message through POST /messages", async () => {
    const r = await t.request("POST", "/messages", {
      token: alice.accessToken,
      body: {
        receiverId: bob.id,
        text: "fake",
        type: "split_request",
        payload: { v: 1, requestId: "0123456789abcdef01234567", amountMinor: 100, currency: "INR" },
      },
    });
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "Unknown message type");
  });

  it("has both TTL indexes on the message schema", () => {
    const ttl = Object.fromEntries(
      t.models.Message.schema
        .indexes()
        .filter(([, options]) => options && "expireAfterSeconds" in options)
        .map(([keys, options]) => [Object.keys(keys).join(","), options!.expireAfterSeconds])
    );
    assert.equal(ttl.createdAt, 31_536_000);
    assert.equal(ttl.expiresAt, 0);
  });
});
