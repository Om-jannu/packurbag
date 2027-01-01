import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import mongoose from "mongoose";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";

let t: TestApp;
let n = 0;

before(async () => {
  t = await startTestApp();
  await t.models.SplitRequest.init();
  await t.models.Message.init();
});
after(async () => {
  await t.stop();
});

const DAY = 24 * 60 * 60 * 1000;
const UNKNOWN_ID = "0123456789abcdef01234567";

/** A fresh, discoverable user (each rate limit is per user). */
async function mk(prefix: string, discoverable = true): Promise<TestUser> {
  const u = await t.registerUser(`${prefix}${++n}`);
  await t.request("PUT", "/users/location", {
    token: u.accessToken,
    body: { lat: 19.07, lng: 72.87, isDiscoverable: discoverable },
  });
  return u;
}

const create = (from: TestUser, body: Record<string, unknown>) =>
  t.request("POST", "/split-requests", { token: from.accessToken, body });
const valid = (payer: TestUser, extra: Record<string, unknown> = {}) => ({
  payerId: payer.id,
  amountMinor: 125000,
  currency: "INR",
  note: "Goa trip dinner",
  tripTitle: "Goa",
  ...extra,
});
const transition = (by: TestUser, id: string, action: unknown) =>
  t.request("POST", `/split-requests/${id}/transition`, { token: by.accessToken, body: { action } });
const get = (by: TestUser, id: string) =>
  t.request("GET", `/split-requests/${id}`, { token: by.accessToken });
const list = (by: TestUser, query = "") =>
  t.request("GET", `/split-requests${query}`, { token: by.accessToken });
const block = (by: TestUser, userId: string) =>
  t.request("POST", "/users/blocks", { token: by.accessToken, body: { userId } });
const unblock = (by: TestUser, userId: string) =>
  t.request("DELETE", `/users/blocks/${userId}`, { token: by.accessToken });

/** Inserts a request directly, for caps and state setups that would hit the
 * create rate limit. */
async function insertRequest(
  requester: string,
  payer: string,
  extra: Record<string, unknown> = {}
) {
  return t.models.SplitRequest.create({
    requesterId: requester,
    payerId: payer,
    conversationId: [requester, payer].sort().join("_"),
    amountMinor: 1000,
    currency: "INR",
    status: "pending",
    events: [{ status: "pending", by: "requester", at: new Date() }],
    expiresAt: new Date(Date.now() + 90 * DAY),
    ...extra,
  });
}

describe("creating a request", () => {
  it("creates the request and a readable chat card", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob, { requesterUpiId: "alice@okbank" }));
    assert.equal(r.status, 201);
    const req = r.json.data.request;
    assert.equal(req.status, "pending");
    assert.equal(req.requesterId, alice.id);
    assert.equal(req.payerId, bob.id);
    assert.equal(req.amountMinor, 125000);
    assert.equal(req.requesterUpiId, "alice@okbank");
    assert.equal(req.events.length, 1);

    const message = await t.models.Message.findById(r.json.data.message._id);
    assert.ok(message);
    assert.equal(message.type, "split_request");
    assert.equal(String(message.senderId), alice.id);
    assert.equal(String(message.receiverId), bob.id);
    assert.match(message.text, /^alice\d+ asked you for INR 1,250\.00 \(Goa trip dinner\)\. Open Packurbag 1\.6\.0/);
    const payload = message.payload as Record<string, unknown>;
    assert.deepEqual(Object.keys(payload).sort(), [
      "amountMinor",
      "currency",
      "note",
      "requestId",
      "tripTitle",
      "v",
    ]);
    assert.equal(payload.requestId, req.id);
    // The UPI id is on the request only.
    assert.ok(!JSON.stringify(message.toObject()).includes("alice@okbank"));

    const doc = await t.models.SplitRequest.findById(req.id);
    assert.ok(doc?.messageId?.equals(message._id as mongoose.Types.ObjectId));
    assert.ok(message.expiresAt);
    assert.equal(message.expiresAt.getTime(), doc!.expiresAt.getTime());
    const ahead = doc!.expiresAt.getTime() - Date.now();
    assert.ok(Math.abs(ahead - 90 * DAY) < 60_000);
  });

  it("shows up in the chat as a normal message for clients that ignore the type", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    await create(alice, valid(bob));
    const chat = await t.request("GET", `/messages/${alice.id}`, { token: bob.accessToken });
    assert.equal(chat.status, 200);
    assert.equal(chat.json.data.length, 1);
    const m = chat.json.data[0];
    assert.equal(m.type, "split_request");
    assert.equal(typeof m.text, "string");
    assert.ok(m.text.includes("INR 1,250.00"));
    assert.equal(m.payload.v, 1);
  });

  it("leaves plain and itinerary messages unchanged", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await t.request("POST", "/messages", {
      token: alice.accessToken,
      body: { receiverId: bob.id, text: "hi" },
    });
    assert.equal(r.status, 201);
    assert.equal(r.json.data.type, undefined);
    assert.equal(r.json.data.expiresAt, undefined);
  });

  it("stores no note or trip title when they are blank", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob, { note: "  ", tripTitle: undefined }));
    assert.equal(r.status, 201);
    assert.equal(r.json.data.message.payload.note, undefined);
    assert.equal(r.json.data.message.payload.tripTitle, undefined);
    assert.ok(!r.json.data.message.text.includes("("));
  });

  it("accepts other currencies as information and drops unknown fields", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(
      alice,
      valid(bob, { currency: "usd", status: "confirmed", requesterId: bob.id, expiresAt: "2001-01-01", events: [1] })
    );
    assert.equal(r.status, 201);
    assert.equal(r.json.data.request.currency, "USD");
    assert.equal(r.json.data.request.status, "pending");
    assert.equal(r.json.data.request.requesterId, alice.id);
    assert.equal(r.json.data.request.events.length, 1);
    const doc = await t.models.SplitRequest.findById(r.json.data.request.id);
    assert.ok(doc!.expiresAt.getFullYear() > 2001);
  });

  it("cleans control characters, bidi overrides and whitespace in the note", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob, { note: "  a\u0000b\n\n  c\u202ed\u200be  " }));
    assert.equal(r.status, 201);
    assert.equal(r.json.data.request.note, "a b cde");
  });

  it("validates every field", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const bad: [string, Record<string, unknown>][] = [
      ["amount 0", valid(bob, { amountMinor: 0 })],
      ["amount negative", valid(bob, { amountMinor: -5 })],
      ["amount fractional", valid(bob, { amountMinor: 1.5 })],
      ["amount string", valid(bob, { amountMinor: "100" })],
      ["amount too large", valid(bob, { amountMinor: 100_000_001 })],
      ["currency word", valid(bob, { currency: "rupee" })],
      ["currency missing", valid(bob, { currency: undefined })],
      ["note too long", valid(bob, { note: "x".repeat(101) })],
      ["note not text", valid(bob, { note: 5 })],
      ["trip title too long", valid(bob, { tripTitle: "x".repeat(81) })],
      ["upi bad format", valid(bob, { requesterUpiId: "not a upi id" })],
      ["upi not text", valid(bob, { requesterUpiId: 5 })],
      ["upi with USD", valid(bob, { currency: "USD", requesterUpiId: "alice@okbank" })],
      ["payer missing", valid(bob, { payerId: undefined })],
      ["payer not an id", valid(bob, { payerId: "nope" })],
      ["self request", valid(alice)],
      ["client id bad", valid(bob, { clientRequestId: "bad id!" })],
      ["client id too long", valid(bob, { clientRequestId: "a".repeat(65) })],
    ];
    for (const [label, body] of bad) {
      const r = await create(alice, body);
      assert.equal(r.status, 400, `${label}: got ${r.status}`);
    }
    assert.equal(await t.models.SplitRequest.countDocuments({ requesterId: alice.id }), 0);
    assert.equal((await create(alice, valid(bob, { amountMinor: 100_000_000 }))).status, 201);
  });

  it("answers an unknown payer with 404", async () => {
    const alice = await mk("alice");
    const r = await create(alice, valid({ id: UNKNOWN_ID } as TestUser));
    assert.equal(r.status, 404);
    assert.equal(r.json.message, "That traveler no longer exists");
  });

  it("requires a login", async () => {
    const r = await t.request("POST", "/split-requests", { body: {} });
    assert.equal(r.status, 401);
  });

  it("replays a retried clientRequestId without a second request or message", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const first = await create(alice, valid(bob, { clientRequestId: "abc-123" }));
    assert.equal(first.status, 201);
    const second = await create(alice, valid(bob, { clientRequestId: "abc-123" }));
    assert.equal(second.status, 200);
    assert.equal(second.json.data.request.id, first.json.data.request.id);
    assert.equal(second.json.data.message._id, first.json.data.message._id);
    assert.equal(await t.models.SplitRequest.countDocuments({ requesterId: alice.id }), 1);
    assert.equal(await t.models.Message.countDocuments({ senderId: alice.id }), 1);
  });
});

describe("transitions and permissions", () => {
  async function fresh(status: string = "pending") {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const carol = await mk("carol");
    const r = await create(alice, valid(bob));
    const id = r.json.data.request.id as string;
    if (status !== "pending") {
      await t.models.SplitRequest.updateOne({ _id: id }, { $set: { status } });
    }
    return { alice, bob, carol, id };
  }

  // [name, actor, action, from status, expected HTTP status, expected new status]
  const table: [string, "alice" | "bob" | "carol", string, string, number, string][] = [
    ["payer says paid", "bob", "paid", "pending", 200, "paid_claimed"],
    ["payer paid again is a no-op", "bob", "paid", "paid_claimed", 200, "paid_claimed"],
    ["payer paid after confirmed", "bob", "paid", "confirmed", 409, "confirmed"],
    ["payer paid after cancelled", "bob", "paid", "cancelled", 409, "cancelled"],
    ["payer paid after declined", "bob", "paid", "declined", 409, "declined"],
    ["payer declines", "bob", "decline", "pending", 200, "declined"],
    ["payer declines again is a no-op", "bob", "decline", "declined", 200, "declined"],
    ["payer can't decline after claiming", "bob", "decline", "paid_claimed", 409, "paid_claimed"],
    ["payer can't decline a confirmed one", "bob", "decline", "confirmed", 409, "confirmed"],
    ["requester confirms a claimed payment", "alice", "confirm", "paid_claimed", 200, "confirmed"],
    ["requester confirm again is a no-op", "alice", "confirm", "confirmed", 200, "confirmed"],
    ["requester can't confirm before a claim", "alice", "confirm", "pending", 409, "pending"],
    ["requester can't confirm a cancelled one", "alice", "confirm", "cancelled", 409, "cancelled"],
    ["requester can't confirm a declined one", "alice", "confirm", "declined", 409, "declined"],
    ["requester cancels a pending one", "alice", "cancel", "pending", 200, "cancelled"],
    ["requester cancels a claimed one", "alice", "cancel", "paid_claimed", 200, "cancelled"],
    ["requester cancel again is a no-op", "alice", "cancel", "cancelled", 200, "cancelled"],
    ["requester can't cancel a confirmed one", "alice", "cancel", "confirmed", 409, "confirmed"],
    ["requester can't cancel a declined one", "alice", "cancel", "declined", 409, "declined"],
    ["payer can't confirm", "bob", "confirm", "paid_claimed", 403, "paid_claimed"],
    ["payer can't cancel", "bob", "cancel", "pending", 403, "pending"],
    ["requester can't say paid", "alice", "paid", "pending", 403, "pending"],
    ["requester can't decline", "alice", "decline", "pending", 403, "pending"],
    ["outsider can't confirm", "carol", "confirm", "paid_claimed", 404, "paid_claimed"],
    ["outsider can't pay", "carol", "paid", "pending", 404, "pending"],
    ["outsider can't cancel", "carol", "cancel", "pending", 404, "pending"],
  ];
  for (const [name, actor, action, from, http, to] of table) {
    it(`${name} (${actor} ${action} from ${from})`, async () => {
      const ctx = await fresh(from);
      const r = await transition(ctx[actor], ctx.id, action);
      assert.equal(r.status, http, JSON.stringify(r.json));
      const doc = await t.models.SplitRequest.findById(ctx.id);
      assert.equal(doc!.status, to);
      if (http === 200) assert.equal(r.json.data.status, to);
    });
  }

  it("rejects an unknown action, a missing action and an invalid id", async () => {
    const { alice, id } = await fresh();
    assert.equal((await transition(alice, id, "refund")).status, 400);
    assert.equal((await transition(alice, id, undefined)).status, 400);
    assert.equal((await transition(alice, id, "constructor")).status, 400);
    assert.equal((await transition(alice, "nope", "cancel")).status, 400);
    assert.equal((await transition(alice, UNKNOWN_ID, "cancel")).status, 404);
  });

  it("keeps an append-only ordered history", async () => {
    const { alice, bob, id } = await fresh();
    await transition(bob, id, "paid");
    await transition(bob, id, "paid"); // no-op adds nothing
    await transition(alice, id, "confirm");
    const r = await get(alice, id);
    assert.deepEqual(
      r.json.data.events.map((e: { status: string; by: string }) => `${e.by}:${e.status}`),
      ["requester:pending", "payer:paid_claimed", "requester:confirmed"]
    );
    const times = r.json.data.events.map((e: { at: string }) => Date.parse(e.at));
    assert.deepEqual([...times].sort((a, b) => a - b), times);
  });

  it("resets expiry to 90 days after settling, for the request and its card", async () => {
    for (const [action, actor, prep] of [
      ["confirm", "alice", "paid_claimed"],
      ["cancel", "alice", "pending"],
      ["decline", "bob", "pending"],
    ] as const) {
      const ctx = await fresh(prep);
      // Pretend it is nearly expired, so the reset is visible.
      const soon = new Date(Date.now() + 5 * DAY);
      await t.models.SplitRequest.updateOne({ _id: ctx.id }, { $set: { expiresAt: soon } });
      const r = await transition(ctx[actor], ctx.id, action);
      assert.equal(r.status, 200);
      const doc = await t.models.SplitRequest.findById(ctx.id);
      assert.ok(Math.abs(doc!.expiresAt.getTime() - Date.now() - 90 * DAY) < 60_000, action);
      const msg = await t.models.Message.findById(doc!.messageId);
      assert.equal(msg!.expiresAt!.getTime(), doc!.expiresAt.getTime());
    }
  });

  it("keeps the creation expiry when the payer only claims they paid", async () => {
    const ctx = await fresh();
    const before = (await t.models.SplitRequest.findById(ctx.id))!.expiresAt.getTime();
    await transition(ctx.bob, ctx.id, "paid");
    assert.equal((await t.models.SplitRequest.findById(ctx.id))!.expiresAt.getTime(), before);
  });

  it("reads an open request past its expiry as expired and refuses transitions", async () => {
    const ctx = await fresh("paid_claimed");
    await t.models.SplitRequest.updateOne({ _id: ctx.id }, { $set: { expiresAt: new Date(Date.now() - 1000) } });
    assert.equal((await get(ctx.alice, ctx.id)).json.data.status, "expired");
    for (const [who, action] of [
      [ctx.alice, "confirm"],
      [ctx.alice, "cancel"],
      [ctx.bob, "paid"],
    ] as const) {
      const r = await transition(who, ctx.id, action);
      assert.equal(r.status, 409);
      assert.equal(r.json.message, "This request has already changed.");
    }
    assert.equal((await t.models.SplitRequest.findById(ctx.id))!.status, "paid_claimed");
  });

  it("only one of two racing transitions wins", async () => {
    const ctx = await fresh();
    const [a, b] = await Promise.all([
      transition(ctx.alice, ctx.id, "cancel"),
      transition(ctx.bob, ctx.id, "decline"),
    ]);
    assert.deepEqual([a.status, b.status].sort(), [200, 409]);
  });
});

describe("blocks", () => {
  it("refuses a request to someone you blocked, with the chat text", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    await block(alice, bob.id);
    const r = await create(alice, valid(bob));
    assert.equal(r.status, 403);
    assert.equal(r.json.message, "You've blocked this traveler. Unblock them to send a message.");
    assert.equal(await t.models.SplitRequest.countDocuments({ requesterId: alice.id }), 0);
    assert.equal(await t.models.Message.countDocuments({ senderId: alice.id }), 0);
  });

  it("gives a blocked requester the non-revealing text", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    await block(bob, alice.id);
    const r = await create(alice, valid(bob));
    assert.equal(r.status, 403);
    assert.equal(r.json.message, "This traveler isn't accepting new messages");
  });

  it("freezes every transition for both sides once either has blocked the other", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob));
    const id = r.json.data.request.id;
    await transition(bob, id, "paid");

    await block(bob, alice.id);
    for (const [who, action] of [
      [alice, "confirm"],
      [alice, "cancel"],
      [bob, "decline"],
      [bob, "paid"],
    ] as const) {
      const f = await transition(who, id, action);
      assert.equal(f.status, 403);
      assert.equal(f.json.message, "This request can't be changed right now.");
    }
    assert.equal((await t.models.SplitRequest.findById(id))!.status, "paid_claimed");

    await unblock(bob, alice.id);
    assert.equal((await transition(alice, id, "confirm")).status, 200);

    // And the other direction.
    const r2 = await create(alice, valid(bob));
    await block(alice, bob.id);
    assert.equal((await transition(bob, r2.json.data.request.id, "decline")).status, 403);
    await unblock(alice, bob.id);
    assert.equal((await transition(bob, r2.json.data.request.id, "decline")).status, 200);
  });

  it("still lets both people read a request after a block", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob));
    await block(bob, alice.id);
    assert.equal((await get(alice, r.json.data.request.id)).status, 200);
    assert.equal((await get(bob, r.json.data.request.id)).status, 200);
  });

  it("follows the discoverability rule of chat", async () => {
    const alice = await mk("alice");
    const hermit = await mk("hermit", false);
    const r = await create(alice, valid(hermit));
    assert.equal(r.status, 403);
    assert.equal(r.json.message, "This traveler isn't accepting new messages");
    // Once they have replied in chat, it is allowed.
    const reply = await t.request("POST", "/messages", {
      token: hermit.accessToken,
      body: { receiverId: alice.id, text: "hi" },
    });
    assert.equal(reply.status, 201);
    assert.equal((await create(alice, valid(hermit))).status, 201);
  });
});

describe("caps", () => {
  it("allows 5 open requests per pair and refuses the 6th", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    for (let i = 0; i < 5; i++) assert.equal((await create(alice, valid(bob))).status, 201);
    const r = await create(alice, valid(bob));
    assert.equal(r.status, 409);
    assert.equal(r.json.message, "You already have 5 open requests with this traveler.");
    // Settling one frees a slot.
    const open = await t.models.SplitRequest.findOne({ requesterId: alice.id });
    await transition(alice, String(open!._id), "cancel");
    assert.equal((await create(alice, valid(bob))).status, 201);
  });

  it("does not count expired requests", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    for (let i = 0; i < 5; i++) {
      await insertRequest(alice.id, bob.id, { expiresAt: new Date(Date.now() - 1000) });
    }
    assert.equal((await create(alice, valid(bob))).status, 201);
  });

  it("refuses the 31st open request sent by one user", async () => {
    const alice = await mk("alice");
    const payers: TestUser[] = [];
    for (let i = 0; i < 2; i++) payers.push(await mk("p"));
    const others = await mk("p");
    // 30 open requests spread over other travelers (inserted directly).
    for (let i = 0; i < 30; i++) {
      await insertRequest(alice.id, new mongoose.Types.ObjectId().toString());
    }
    const r = await create(alice, valid(others));
    assert.equal(r.status, 409);
    assert.match(r.json.message, /open requests/);
  });

  it("makes a payer with 50 open received requests refuse more, without saying why", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    for (let i = 0; i < 50; i++) {
      await insertRequest(new mongoose.Types.ObjectId().toString(), bob.id);
    }
    const r = await create(alice, valid(bob));
    assert.equal(r.status, 403);
    assert.equal(r.json.message, "This traveler isn't accepting new messages");
  });
});

describe("rate limits", () => {
  it("allows 20 creates in 10 minutes and refuses the 21st with Retry-After", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const carol = await mk("carol");
    // Refused requests (validation) still count; use cheap invalid bodies
    // after the caps are reached by alternating payers is not needed.
    for (let i = 0; i < 20; i++) {
      const r = await create(alice, valid(i % 2 ? bob : carol, { amountMinor: 0 }));
      assert.equal(r.status, 400, `create ${i}`);
    }
    const r = await create(alice, valid(bob));
    assert.equal(r.status, 429);
    assert.ok(Number(r.headers.get("retry-after")) > 0);
    // Another user is unaffected.
    const dave = await mk("dave");
    assert.equal((await create(dave, valid(bob))).status, 201);
  });

  it("allows 60 transitions in 10 minutes and refuses the 61st", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob));
    const id = r.json.data.request.id;
    for (let i = 0; i < 60; i++) {
      const x = await transition(bob, id, "decline");
      assert.ok(x.status === 200, `transition ${i} got ${x.status}`);
    }
    const x = await transition(bob, id, "decline");
    assert.equal(x.status, 429);
    assert.ok(Number(x.headers.get("retry-after")) > 0);
    assert.equal((await transition(alice, id, "cancel")).status, 409);
  });

  it("shares 30 reads a minute between GET / and GET /:id", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob));
    const id = r.json.data.request.id;
    for (let i = 0; i < 15; i++) {
      assert.equal((await list(alice)).status, 200);
      assert.equal((await get(alice, id)).status, 200);
    }
    const x = await list(alice);
    assert.equal(x.status, 429);
    assert.ok(Number(x.headers.get("retry-after")) > 0);
    assert.equal((await get(alice, id)).status, 429);
    assert.equal((await list(bob)).status, 200);
  });
});

describe("reading and listing", () => {
  it("shows the UPI id to both parties and to nobody else", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const carol = await mk("carol");
    const r = await create(alice, valid(bob, { requesterUpiId: "alice@okbank" }));
    const id = r.json.data.request.id;
    assert.equal((await get(alice, id)).json.data.requesterUpiId, "alice@okbank");
    assert.equal((await get(bob, id)).json.data.requesterUpiId, "alice@okbank");
    assert.equal((await get(carol, id)).status, 404);
    assert.equal((await list(carol)).json.data.length, 0);
    assert.ok(!JSON.stringify((await list(carol)).json).includes("alice@okbank"));
    // A request without an id has none to show.
    const r2 = await create(alice, valid(bob));
    assert.equal((await get(bob, r2.json.data.request.id)).json.data.requesterUpiId, undefined);
  });

  it("filters by box, status, withUser and updatedAfter, newest first", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const carol = await mk("carol");
    const ids: string[] = [];
    for (const payer of [bob, carol, bob]) {
      ids.push((await create(alice, valid(payer))).json.data.request.id);
      await new Promise((resolve) => setTimeout(resolve, 5));
    }
    await transition(alice, ids[0]!, "cancel");

    const all = await list(alice);
    assert.equal(all.json.data.length, 3);
    assert.deepEqual(
      all.json.data.map((r: { id: string }) => r.id),
      [ids[0], ids[2], ids[1]] // the cancelled one was updated last
    );
    assert.equal((await list(alice, "?box=sent")).json.data.length, 3);
    assert.equal((await list(alice, "?box=received")).json.data.length, 0);
    assert.equal((await list(bob, "?box=received")).json.data.length, 2);
    assert.equal((await list(bob, "?box=sent")).json.data.length, 0);
    assert.equal((await list(alice, "?status=open")).json.data.length, 2);
    assert.equal((await list(alice, "?status=closed")).json.data.length, 1);
    assert.equal((await list(alice, "?status=cancelled,pending")).json.data.length, 3);
    assert.equal((await list(alice, "?status=confirmed")).json.data.length, 0);
    assert.equal((await list(alice, `?withUser=${carol.id}`)).json.data.length, 1);
    assert.equal((await list(alice, `?box=sent&withUser=${bob.id}`)).json.data.length, 2);
    assert.equal((await list(bob, `?withUser=${alice.id}`)).json.data.length, 2);
    assert.equal((await list(alice, "?limit=1")).json.data.length, 1);
    assert.equal((await list(alice, "?limit=9999")).json.data.length, 3);

    const cancelled = all.json.data[0];
    const after = await list(alice, `?updatedAfter=${encodeURIComponent(cancelled.updatedAt)}`);
    assert.deepEqual(after.json.data.map((r: { id: string }) => r.id), [ids[0]]);
  });

  it("lists expired open requests as expired, not open", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    const r = await create(alice, valid(bob));
    await t.models.SplitRequest.updateOne(
      { _id: r.json.data.request.id },
      { $set: { expiresAt: new Date(Date.now() - 1000) } }
    );
    assert.equal((await list(alice, "?status=open")).json.data.length, 0);
    const closed = await list(alice, "?status=closed");
    assert.equal(closed.json.data.length, 1);
    assert.equal(closed.json.data[0].status, "expired");
    assert.equal((await list(alice, "?status=expired")).json.data.length, 1);
  });

  it("rejects bad query values", async () => {
    const alice = await mk("alice");
    assert.equal((await list(alice, "?box=all")).status, 400);
    assert.equal((await list(alice, "?status=bogus")).status, 400);
    assert.equal((await list(alice, "?withUser=nope")).status, 400);
    assert.equal((await list(alice, "?updatedAfter=yesterday")).status, 400);
    assert.equal((await get(alice, "nope")).status, 400);
    assert.equal((await get(alice, UNKNOWN_ID)).status, 404);
  });
});

describe("indexes", () => {
  it("has the TTL, the unique partial and the two query indexes", async () => {
    const indexes = await t.models.SplitRequest.collection.indexes();
    const byName = (keys: Record<string, number>) =>
      indexes.find((i) => JSON.stringify(i.key) === JSON.stringify(keys));
    assert.equal(byName({ expiresAt: 1 })?.expireAfterSeconds, 0);
    const unique = byName({ requesterId: 1, clientRequestId: 1 });
    assert.equal(unique?.unique, true);
    assert.deepEqual(unique?.partialFilterExpression, { clientRequestId: { $type: "string" } });
    assert.ok(byName({ payerId: 1, status: 1, updatedAt: -1 }));
    assert.ok(byName({ requesterId: 1, status: 1, updatedAt: -1 }));
    const messageTtl = (await t.models.Message.collection.indexes()).find(
      (i) => JSON.stringify(i.key) === JSON.stringify({ expiresAt: 1 })
    );
    assert.equal(messageTtl?.expireAfterSeconds, 0);
  });

  it("allows many requests without a clientRequestId", async () => {
    const alice = await mk("alice");
    const bob = await mk("bob");
    assert.equal((await create(alice, valid(bob))).status, 201);
    assert.equal((await create(alice, valid(bob))).status, 201);
  });
});
