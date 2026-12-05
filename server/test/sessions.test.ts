import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
before(async () => {
  t = await startTestApp();
});
after(async () => {
  await t.stop();
});

const refresh = (refreshToken: unknown) => t.request("POST", "/refresh", { body: { refreshToken } });

const loginAgain = async (user: { email: string; password: string }): Promise<string> =>
  (await t.request("POST", "/login", { body: { userEmail: user.email, password: user.password } })).json
    .refreshToken;

// Moves the user's rotated tokens past the 2-minute grace window. By user id
// rather than token hash: importing src/lib/tokens here would load
// config/env before the helper has set the test env.
const ageRotatedTokens = (userId: string) =>
  t.models.RefreshToken.updateMany(
    { userId, replacedByHash: { $ne: null } },
    { revokedAt: new Date(Date.now() - 3 * 60_000) }
  );

describe("refresh tokens", () => {
  it("rotates: returns a new pair, and the old token then gives 401", async () => {
    const user = await t.registerUser("rotate");
    const r = await refresh(user.refreshToken);
    assert.equal(r.status, 200);
    assert.equal(r.json.success, true);
    assert.ok(r.json.accessToken);
    assert.ok(r.json.refreshToken);
    assert.notEqual(r.json.refreshToken, user.refreshToken);
    await ageRotatedTokens(user.id);
    const again = await refresh(user.refreshToken);
    assert.equal(again.status, 401);
  });

  it("reusing a rotated token also revokes the token it was rotated into", async () => {
    const user = await t.registerUser("reuse");
    const otherDevice = await loginAgain(user);
    const t1 = user.refreshToken;
    const t2 = (await refresh(t1)).json.refreshToken;
    await ageRotatedTokens(user.id);
    assert.equal((await refresh(t1)).status, 401);
    assert.equal((await refresh(t2)).status, 401);
    // Theft ends every session, not just this chain.
    assert.equal((await refresh(otherDevice)).status, 401);
  });

  it("a reuse within the grace window, before the new token was used, gets a fresh pair", async () => {
    const user = await t.registerUser("grace");
    const otherDevice = await loginAgain(user);
    const t1 = user.refreshToken;
    const t2 = (await refresh(t1)).json.refreshToken; // the response the app never got
    const r = await refresh(t1);
    assert.equal(r.status, 200);
    assert.equal(r.json.success, true);
    assert.ok(r.json.accessToken);
    const t3 = r.json.refreshToken;
    assert.notEqual(t3, t2);
    const next = await refresh(t3);
    assert.equal(next.status, 200);
    // Still signed in later on, here and on the other device.
    await ageRotatedTokens(user.id);
    assert.equal((await refresh(next.json.refreshToken)).status, 200);
    assert.equal((await refresh(otherDevice)).status, 200);
  });
  it("a stolen token replayed within the window is caught when the real device uses its new token", async () => {
    const user = await t.registerUser("graceReplay");
    const otherDevice = await loginAgain(user);
    const t1 = user.refreshToken;
    const t2 = (await refresh(t1)).json.refreshToken; // the real device stores this
    const stolen = await refresh(t1); // an attacker replays a copy of t1
    assert.equal(stolen.status, 200);
    const t4 = (await refresh(stolen.json.refreshToken)).json.refreshToken;
    // The real device refreshes again once its access token expires.
    await ageRotatedTokens(user.id);
    assert.equal((await refresh(t2)).status, 401);
    // Theft ends every session, the attacker's included.
    assert.equal((await refresh(t4)).status, 401);
    assert.equal((await refresh(otherDevice)).status, 401);
  });

  it("a reuse within the window after the new token was used is treated as theft", async () => {
    const user = await t.registerUser("graceTheft");
    const t1 = user.refreshToken;
    const t2 = (await refresh(t1)).json.refreshToken;
    const t3 = (await refresh(t2)).json.refreshToken;
    assert.equal((await refresh(t1)).status, 401);
    assert.equal((await refresh(t3)).status, 401);
  });

  it("logout revokes only that session", async () => {
    const user = await t.registerUser("logout");
    const deviceB = (await t.request("POST", "/login", {
      body: { userEmail: user.email, password: user.password },
    })).json.refreshToken;
    const out = await t.request("POST", "/logout", { body: { refreshToken: user.refreshToken } });
    assert.equal(out.json.success, true);
    assert.equal((await refresh(user.refreshToken)).status, 401);
    const r = await refresh(deviceB);
    assert.equal(r.status, 200);
    assert.equal(r.json.success, true);
  });

  it("rejects a missing or non-string token with 400", async () => {
    assert.equal((await t.request("POST", "/refresh", { body: {} })).status, 400);
    assert.equal((await refresh({})).status, 400);
  });

  it("rejects an expired token with 401", async () => {
    const user = await t.registerUser("expired");
    // By user id rather than token hash: importing src/lib/tokens here
    // would load config/env before the helper has set the test env.
    await t.models.RefreshToken.updateMany(
      { userId: user.id },
      { expiresAt: new Date(Date.now() - 60_000) }
    );
    assert.equal((await refresh(user.refreshToken)).status, 401);
  });
});

describe("protected routes", () => {
  it("give 401 without a Bearer token", async () => {
    assert.equal((await t.request("GET", "/trips")).status, 401);
    const r = await t.request("GET", "/trips", { headers: { authorization: "Token abc" } });
    assert.equal(r.status, 401);
  });

  it("give 401 with an invalid token", async () => {
    const r = await t.request("GET", "/trips", { token: "not-a-jwt" });
    assert.equal(r.status, 401);
  });
});
