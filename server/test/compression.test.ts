import { after, before, describe, it } from "node:test";
import assert from "node:assert/strict";
import { gunzipSync } from "node:zlib";
import { startTestApp, type TestApp, type TestUser } from "./helpers/app";

let t: TestApp;
let user: TestUser;

before(async () => {
  t = await startTestApp();
  user = await t.registerUser("zipper");
  for (let i = 0; i < 12; i++) {
    const r = await t.request("POST", "/trips", {
      token: user.accessToken,
      body: {
        title: `Trip number ${i}`,
        destination: "Goa",
        startDate: "2026-12-01T00:00:00.000Z",
        endDate: "2026-12-05T00:00:00.000Z",
      },
    });
    assert.equal(r.status, 201);
  }
});

after(async () => {
  await t.stop();
});

async function rawGet(path: string, headers: Record<string, string>) {
  return t.app.request(path, {
    headers: { authorization: `Bearer ${user.accessToken}`, "cf-connecting-ip": "10.9.9.9", ...headers },
  });
}

describe("response compression", () => {
  it("gzips a large response for a client that accepts it, with the same JSON", async () => {
    const plain = await rawGet("/trips", { "accept-encoding": "identity" });
    assert.equal(plain.headers.get("content-encoding"), null);
    const plainJson = JSON.parse(await plain.text());

    const zipped = await rawGet("/trips", { "accept-encoding": "gzip" });
    assert.equal(zipped.headers.get("content-encoding"), "gzip");
    const body = gunzipSync(Buffer.from(await zipped.arrayBuffer())).toString("utf8");
    assert.deepEqual(JSON.parse(body), plainJson);
    assert.equal(plainJson.data.length, 12);
  });

  it("sends no content-encoding when the client does not ask for one", async () => {
    const res = await rawGet("/trips", {});
    assert.equal(res.headers.get("content-encoding"), null);
    assert.equal(((await res.json()) as { success: boolean }).success, true);
  });
});
