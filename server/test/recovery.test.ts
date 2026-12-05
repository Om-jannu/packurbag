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

const CODE_FORMAT = /^[2-9A-HJKMNP-TV-Z]{5}-[2-9A-HJKMNP-TV-Z]{5}$/;
const reset = (userEmail: unknown, recoveryCode: unknown, newPassword: unknown) =>
  t.request("POST", "/reset-password", { body: { userEmail, recoveryCode, newPassword } });
const login = (userEmail: string, password: string) =>
  t.request("POST", "/login", { body: { userEmail, password } });

// The steps run in order and share one account, like a user going through
// setup, a reset and a regeneration.
describe("recovery codes", () => {
  let user: TestUser;
  let codes: string[] = [];
  let wrongCodeMessage = "";

  before(async () => {
    user = await t.registerUser("rc", "original-pass");
  });

  it("reports no codes before setup", async () => {
    const r = await t.request("GET", "/account/recovery-codes", { token: user.accessToken });
    assert.equal(r.json.data.remaining, 0);
    assert.equal(r.json.data.generatedAt, null);
  });

  it("needs the right password and a token to generate codes", async () => {
    let r = await t.request("POST", "/account/recovery-codes", {
      token: user.accessToken,
      body: { password: "wrong-password" },
    });
    assert.equal(r.status, 400);
    r = await t.request("POST", "/account/recovery-codes", { body: { password: "original-pass" } });
    assert.equal(r.status, 401);
  });

  it("generates 8 unique codes formatted XXXXX-XXXXX", async () => {
    const r = await t.request("POST", "/account/recovery-codes", {
      token: user.accessToken,
      body: { password: "original-pass" },
    });
    codes = r.json.data.codes;
    assert.equal(codes.length, 8);
    for (const code of codes) assert.match(code, CODE_FORMAT);
    assert.equal(new Set(codes).size, 8);
    const status = await t.request("GET", "/account/recovery-codes", { token: user.accessToken });
    assert.equal(status.json.data.remaining, 8);
  });

  it("gives an unknown email the same message as a wrong code", async () => {
    const wrong = await reset(user.email, "AAAAA-AAAAA", "new-pass-123");
    assert.equal(wrong.status, 400);
    wrongCodeMessage = wrong.json.message;
    const unknown = await reset("nobody@test.dev", codes[0], "new-pass-123");
    assert.equal(unknown.status, 400);
    assert.equal(unknown.json.message, wrongCodeMessage);
  });

  it("rejects an operator object as the code", async () => {
    const r = await reset(user.email, { $ne: null }, "new-pass-123");
    assert.equal(r.status, 400);
  });

  it("rejects a weak new password before the code is spent", async () => {
    const r = await reset(user.email, codes[0], "short");
    assert.equal(r.status, 400);
    assert.match(r.json.message, /at least 8/);
  });

  it("accepts a lowercase, space-separated code and logs out old sessions", async () => {
    const sloppy = codes[0]!.toLowerCase().replace("-", " ");
    const r = await reset(user.email, sloppy, "new-pass-123");
    assert.equal(r.json.success, true);
    assert.equal(r.json.recoveryCodesRemaining, 7);
    const refreshed = await t.request("POST", "/refresh", { body: { refreshToken: user.refreshToken } });
    assert.equal(refreshed.status, 401);
  });

  it("switches the password", async () => {
    assert.equal((await login(user.email, "original-pass")).json.success, false);
    assert.equal((await login(user.email, "new-pass-123")).json.success, true);
  });

  it("uses each code once", async () => {
    const r = await reset(user.email, codes[0], "another-pass");
    assert.equal(r.status, 400);
  });

  it("lets concurrent uses of one code succeed exactly once", async () => {
    const results = await Promise.all(
      [1, 2, 3].map(() => reset(user.email, codes[1], "race-pass-123"))
    );
    assert.equal(results.filter((r) => r.json.success).length, 1);
  });

  it("invalidates old codes when new ones are generated", async () => {
    const li = await login(user.email, "race-pass-123");
    const r = await t.request("POST", "/account/recovery-codes", {
      token: li.json.accessToken,
      body: { password: "race-pass-123" },
    });
    const newCodes: string[] = r.json.data.codes;
    assert.equal((await reset(user.email, codes[2], "zzzzzzzz1")).status, 400);
    const ok = await reset(user.email, newCodes[0], "final-pass-1");
    assert.equal(ok.json.success, true);
    assert.equal(ok.json.recoveryCodesRemaining, 7);
  });

  it("answers the 6th wrong code for one email with 429", async () => {
    const victim = await t.registerUser("victim");
    const statuses: number[] = [];
    for (let i = 0; i < 6; i++) {
      statuses.push((await reset(victim.email, `BADBA-DBA${i}2`, "hacked-pass")).status);
    }
    assert.deepEqual(statuses, [400, 400, 400, 400, 400, 429]);
  });
});
