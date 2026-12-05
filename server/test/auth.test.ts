import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import bcrypt from "bcrypt";
import { DUMMY_PASSWORD_HASH } from "../src/lib/password-timing";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
before(async () => {
  t = await startTestApp();
});
after(async () => {
  await t.stop();
});

const register = (body: unknown, ip?: string) => t.request("POST", "/register", { body, ip });
const login = (body: unknown, opts: { ip?: string; headers?: Record<string, string> } = {}) =>
  t.request("POST", "/login", { body, ...opts });

describe("register validation", () => {
  it("rejects an empty or 51-character username", async () => {
    for (const username of ["", "x".repeat(51)]) {
      const r = await register({ username, userEmail: "u1@test.dev", password: "password123" });
      assert.equal(r.status, 400);
      assert.match(r.json.message, /Username/);
    }
  });

  it("rejects a bad email", async () => {
    const r = await register({ username: "u", userEmail: "not-an-email", password: "password123" });
    assert.equal(r.status, 400);
    assert.match(r.json.message, /valid email/);
  });

  it("rejects a 7-character password", async () => {
    const r = await register({ username: "u", userEmail: "u2@test.dev", password: "1234567" });
    assert.equal(r.status, 400);
    assert.match(r.json.message, /at least 8/);
  });

  it("rejects a password over 72 bytes", async () => {
    // 40 characters but 80 bytes: the limit is in bytes.
    const r = await register({ username: "u", userEmail: "u3@test.dev", password: "é".repeat(40) });
    assert.equal(r.status, 400);
    assert.match(r.json.message, /too long/);
  });

  it("allows 5 sign-ups per IP and refuses the 6th with 429", async () => {
    const ip = "172.16.0.1";
    for (let i = 0; i < 5; i++) {
      const r = await register({ username: "ip", userEmail: `ip-${i}@test.dev`, password: "password123" }, ip);
      assert.equal(r.status, 200);
    }
    const r = await register({ username: "ip", userEmail: "ip-5@test.dev", password: "password123" }, ip);
    assert.equal(r.status, 429);
  });
});

describe("email case", () => {
  it("stores the email lowercase and logs in with any case", async () => {
    const r = await register({ username: "Maya", userEmail: "  Maya.Case@Mail.COM ", password: "password123" });
    assert.equal(r.json.success, true);
    const li = await login({ userEmail: "MAYA.case@mail.com", password: "password123" });
    assert.equal(li.json.success, true);
    assert.equal(li.json.data.userEmail, "maya.case@mail.com");
  });

  it("refuses the same email in another case with 409", async () => {
    const r = await register({ username: "Maya2", userEmail: "maya.CASE@mail.com", password: "password123" });
    assert.equal(r.status, 409);
    assert.match(r.json.message, /already exists/);
  });
});

describe("login", () => {
  it("rejects an operator object as the email with 400", async () => {
    const r = await login({ userEmail: { $ne: null }, password: "password123" });
    assert.equal(r.status, 400);
  });

  it("answers a wrong password with 400, not 401", async () => {
    const user = await t.registerUser("wrongpw");
    const r = await login({ userEmail: user.email, password: "not-the-password" });
    assert.equal(r.status, 400);
    assert.equal(r.json.success, false);
    assert.equal(r.json.message, "Incorrect Password or Email");
  });

  it("answers an unknown email the same way", async () => {
    const r = await login({ userEmail: "nobody@test.dev", password: "password123" });
    assert.equal(r.status, 400);
    assert.equal(r.json.message, "Incorrect Password or Email");
  });

  it("compares unknown emails against a cost-12 hash that matches nothing", async () => {
    // Cost 12 keeps the unknown-email timing equal to a real user's check.
    assert.equal(bcrypt.getRounds(DUMMY_PASSWORD_HASH), 12);
    assert.equal(await bcrypt.compare("x", DUMMY_PASSWORD_HASH), false);
  });

  it("doesn't return the password or recovery code hashes", async () => {
    const user = await t.registerUser("noleak");
    const r = await login({ userEmail: user.email, password: user.password });
    assert.equal(r.json.success, true);
    assert.ok(r.json.data);
    assert.ok(!("password" in r.json.data));
    assert.ok(!("recoveryCodeHashes" in r.json.data));
    assert.ok(r.json.accessToken);
    assert.ok(r.json.refreshToken);
  });

  it("locks an email after 10 failures from 10 IPs, in any case, from a new IP", async () => {
    const victim = await t.registerUser("victim");
    for (let i = 0; i < 10; i++) {
      const r = await login({ userEmail: victim.email, password: "wrong" });
      assert.equal(r.status, 400);
    }
    const r = await login({ userEmail: victim.email.toUpperCase(), password: "wrong" });
    assert.equal(r.status, 429);
    assert.ok(r.headers.get("retry-after"));
  });

  it("limits one cf-connecting-ip even when x-forwarded-for rotates", async () => {
    const ip = "172.16.0.2";
    for (let i = 0; i < 10; i++) {
      const r = await login(
        { userEmail: `nobody${i}@x.dev`, password: "x" },
        { ip, headers: { "x-forwarded-for": `1.2.3.${i}` } }
      );
      assert.equal(r.status, 400);
    }
    const r = await login(
      { userEmail: "nobody-final@x.dev", password: "x" },
      { ip, headers: { "x-forwarded-for": "9.9.9.9" } }
    );
    assert.equal(r.status, 429);
  });
});
