import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";
import Report from "../src/models/reportSchema";

let t: TestApp;
before(async () => {
  t = await startTestApp();
});
after(async () => {
  await t.stop();
});

describe("change password", () => {
  let user: TestUser;
  let otherDeviceRefresh = "";
  let fresh: { accessToken: string; refreshToken: string };

  before(async () => {
    user = await t.registerUser("changer", "current-pass-1");
    otherDeviceRefresh = (await t.request("POST", "/login", {
      body: { userEmail: user.email, password: user.password },
    })).json.refreshToken;
  });

  const change = (currentPassword: string, newPassword: string) =>
    t.request("POST", "/account/change-password", {
      token: user.accessToken,
      body: { currentPassword, newPassword },
    });

  it("rejects a wrong current password with 400", async () => {
    assert.equal((await change("wrong-pass", "changed-pass-1")).status, 400);
  });

  it("rejects a weak new password with 400", async () => {
    assert.equal((await change("current-pass-1", "short")).status, 400);
  });

  it("succeeds and returns new tokens", async () => {
    const r = await change("current-pass-1", "changed-pass-1");
    assert.equal(r.json.success, true);
    assert.ok(r.json.accessToken);
    assert.ok(r.json.refreshToken);
    fresh = r.json;
  });

  it("logs out other sessions and keeps this one", async () => {
    let r = await t.request("POST", "/refresh", { body: { refreshToken: otherDeviceRefresh } });
    assert.equal(r.status, 401);
    r = await t.request("POST", "/refresh", { body: { refreshToken: fresh.refreshToken } });
    assert.equal(r.json.success, true);
  });

  it("the new password logs in", async () => {
    const r = await t.request("POST", "/login", {
      body: { userEmail: user.email, password: "changed-pass-1" },
    });
    assert.equal(r.json.success, true);
  });
});

describe("delete account", () => {
  let leaver: TestUser;
  let friend: TestUser;
  let bystander: TestUser;

  before(async () => {
    leaver = await t.registerUser("leaver");
    friend = await t.registerUser("friend");
    bystander = await t.registerUser("bystander");
    await t.request("POST", "/trips", {
      token: leaver.accessToken,
      body: { title: "Goa", destination: "Goa", startDate: "2026-12-01", endDate: "2026-12-05" },
    });
    await t.request("POST", "/account/recovery-codes", {
      token: leaver.accessToken,
      body: { password: leaver.password },
    });
    for (const u of [leaver, friend, bystander]) {
      await t.request("PUT", "/users/location", {
        token: u.accessToken,
        body: { lat: 15.5, lng: 73.8, isDiscoverable: true },
      });
    }
    const send = (from: TestUser, to: TestUser, text: string) =>
      t.request("POST", "/messages", { token: from.accessToken, body: { receiverId: to.id, text } });
    await send(leaver, friend, "hi from leaver");
    await send(friend, leaver, "hi back");
    await send(friend, bystander, "unrelated chat");
    const r = await t.request("GET", `/messages/${leaver.id}`, { token: friend.accessToken });
    assert.equal(r.json.data.length, 2);
    const fileReport = (by: TestUser, about: TestUser) =>
      t.request("POST", "/reports", {
        token: by.accessToken,
        body: { reportedUserId: about.id, reason: "spam" },
      });
    assert.equal((await fileReport(leaver, friend)).status, 201);
    assert.equal((await fileReport(friend, leaver)).status, 201);
    assert.equal((await fileReport(friend, bystander)).status, 201);
    const blocked = await t.request("POST", "/users/blocks", {
      token: bystander.accessToken,
      body: { userId: leaver.id },
    });
    assert.equal(blocked.status, 200);
  });

  const remove = (body: unknown, token?: string) => t.request("DELETE", "/account", { token, body });

  it("needs a token", async () => {
    assert.equal((await remove({ password: leaver.password })).status, 401);
  });

  it("needs the password", async () => {
    assert.equal((await remove({}, leaver.accessToken)).status, 400);
  });

  it("refuses a wrong password and deletes nothing", async () => {
    const r = await remove({ password: "wrong-pass" }, leaver.accessToken);
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "Incorrect password");
    const trips = await t.request("GET", "/trips", { token: leaver.accessToken });
    assert.equal(trips.json.data.length, 1);
    assert.equal(await t.models.Trip.countDocuments({ userId: leaver.id }), 1);
  });

  it("deletes the account with the right password", async () => {
    const r = await remove({ password: leaver.password }, leaver.accessToken);
    assert.equal(r.json.success, true);
  });

  it("leaves no usable session or login", async () => {
    // The access token is still a valid JWT, but there's no user behind it.
    assert.equal((await t.request("GET", "/trips", { token: leaver.accessToken })).status, 404);
    const refreshed = await t.request("POST", "/refresh", { body: { refreshToken: leaver.refreshToken } });
    assert.equal(refreshed.status, 401);
    const li = await t.request("POST", "/login", {
      body: { userEmail: leaver.email, password: leaver.password },
    });
    assert.equal(li.json.success, false);
  });
  it("removes the user's trips", async () => {
    assert.equal(await t.models.Trip.countDocuments({ userId: leaver.id }), 0);
  });

  it("removes both sides of the user's conversations and nothing else", async () => {
    let r = await t.request("GET", `/messages/${leaver.id}`, { token: friend.accessToken });
    assert.equal(r.json.data.length, 0);
    r = await t.request("GET", `/messages/${bystander.id}`, { token: friend.accessToken });
    assert.equal(r.json.data.length, 1);
  });

  it("keeps reports by and about the user for 90 days with a username snapshot", async () => {
    const ninetyDaysFromNow = Date.now() + 90 * 24 * 60 * 60 * 1000;
    const about = await Report.findOne({ reportedUserId: leaver.id }).lean();
    const by = await Report.findOne({ reporterId: leaver.id }).lean();
    for (const report of [about, by]) {
      assert.ok(report?.expiresAt);
      assert.ok(Math.abs(report.expiresAt.getTime() - ninetyDaysFromNow) < 60_000);
    }
    assert.equal(about!.reportedUsername, "leaver");
    assert.equal(by!.reporterUsername, "leaver");
    // A report between two people who still have accounts never expires.
    const unrelated = await Report.findOne({ reportedUserId: bystander.id }).lean();
    assert.ok(unrelated);
    assert.equal(unrelated.expiresAt, undefined);
    assert.equal(unrelated.reporterUsername, undefined);
  });

  it("has a TTL index on expiresAt", async () => {
    const index = (await Report.collection.indexes()).find((i) => i.key?.expiresAt === 1);
    assert.equal(index?.expireAfterSeconds, 0);
  });

  it("removes the user from other people's block lists", async () => {
    const stored = await t.models.User.findById(bystander.id).select("blockedUserIds");
    assert.deepEqual(stored!.blockedUserIds, []);
  });

  it("removes the user from Nearby", async () => {
    const r = await t.request("GET", "/travelers/nearby", { token: friend.accessToken });
    const names = r.json.data.map((x: { username: string }) => x.username);
    assert.ok(!names.includes("leaver"));
    assert.ok(names.includes("bystander"));
  });

  it("answers a message to the deleted user with 404", async () => {
    const r = await t.request("POST", "/messages", {
      token: friend.accessToken,
      body: { receiverId: leaver.id, text: "are you there?" },
    });
    assert.equal(r.status, 404);
  });

  it("frees the email for a new sign-up", async () => {
    const r = await t.request("POST", "/register", {
      body: { username: "leaver2", userEmail: leaver.email, password: "new-pass-123" },
    });
    assert.equal(r.json.success, true);
  });
});

describe("delete account when both people in a report delete", () => {
  it("keeps the earlier expiry and both usernames", async () => {
    const amy = await t.registerUser("amy");
    const ben = await t.registerUser("ben");
    const filed = await t.request("POST", "/reports", {
      token: amy.accessToken,
      body: { reportedUserId: ben.id, reason: "harassment" },
    });
    assert.equal(filed.status, 201);
    const remove = (user: TestUser) =>
      t.request("DELETE", "/account", { token: user.accessToken, body: { password: user.password } });
    assert.equal((await remove(amy)).json.success, true);
    // As if amy had deleted her account 80 days ago.
    const tenDaysFromNow = new Date(Date.now() + 10 * 24 * 60 * 60 * 1000);
    await Report.updateMany({ reporterId: amy.id }, { expiresAt: tenDaysFromNow });
    assert.equal((await remove(ben)).json.success, true);
    const report = await Report.findOne({ reporterId: amy.id }).lean();
    assert.equal(report?.expiresAt?.getTime(), tenDaysFromNow.getTime());
    assert.equal(report?.reporterUsername, "amy");
    assert.equal(report?.reportedUsername, "ben");
  });
});
describe("delete account with split requests", () => {
  async function setup(prefix: string) {
    const users: TestUser[] = [];
    for (const name of ["a", "b", "c"]) {
      const u = await t.registerUser(`${prefix}${name}`);
      await t.request("PUT", "/users/location", {
        token: u.accessToken,
        body: { lat: 15.5, lng: 73.8, isDiscoverable: true },
      });
      users.push(u);
    }
    const ask = (from: TestUser, to: TestUser) =>
      t.request("POST", "/split-requests", {
        token: from.accessToken,
        body: { payerId: to.id, amountMinor: 5000, currency: "INR", requesterUpiId: "xy@okbank" },
      });
    return { users, ask };
  }

  // a asked b and b asked a, so deleting a is the requester on one request and
  // the payer on the other.
  for (const side of ["requester and payer"] as const) {
    it(`removes the requests and their cards of a user who is ${side}`, async () => {
      const {
        users: [a, b, c],
        ask,
      } = await setup("splitleaver");
      for (const [from, to] of [[a!, b!], [b!, a!], [b!, c!]] as const) {
        const made = await ask(from, to);
        assert.equal(made.status, 201, JSON.stringify(made.json));
      }
      const leaver = a!;
      const r = await t.request("DELETE", "/account", {
        token: leaver.accessToken,
        body: { password: leaver.password },
      });
      assert.equal(r.json.success, true);
      assert.equal(
        await t.models.SplitRequest.countDocuments({ $or: [{ requesterId: a!.id }, { payerId: a!.id }] }),
        0
      );
      assert.equal(
        await t.models.Message.countDocuments({
          type: "split_request",
          $or: [{ senderId: a!.id }, { receiverId: a!.id }],
        }),
        0
      );
      // The unrelated pair is untouched.
      assert.equal(await t.models.SplitRequest.countDocuments({ requesterId: b!.id, payerId: c!.id }), 1);
      assert.equal(await t.models.Message.countDocuments({ type: "split_request", senderId: b!.id }), 1);
    });
  }
});
