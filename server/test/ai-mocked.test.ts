import { after, before, describe, it, mock } from "node:test";
import assert from "node:assert/strict";
import OpenAI from "openai";
import { startTestApp, type TestApp } from "./helpers/app";

let t: TestApp;
let token = "";
let create: ReturnType<typeof mock.method>;
const trip = { destination: "Goa", startDate: "2026-03-10", endDate: "2026-03-11", budget: 500, budgetCurrency: "usd", interests: ["Food"] };
const MARKER = "SECRET-MARKER-9f3a";

function reply(content: string) {
  return { choices: [{ message: { content } }] };
}

before(async () => {
  t = await startTestApp({ env: { GROQ_API_KEY: "test-key-not-real" } });
  token = (await t.registerUser("mockai")).accessToken;
  // The real client object, with the network call replaced: nothing here
  // reaches Groq.
  const { groq } = require("../src/lib/groq") as { groq: OpenAI };
  create = mock.method(groq.chat.completions, "create", async () => reply("{}"));
});
after(async () => {
  mock.restoreAll();
  await t.stop();
});

function answer(fn: (args: any) => unknown) {
  create.mock.mockImplementation(async (args: any) => fn(args));
}

describe("POST /ai/plan-trip with a mocked Groq", () => {
  it("returns a validated plan and sends only the trip details", async () => {
    answer(() =>
      reply('```json\n{"days":[{"day":1,"items":[{"text":"Beach","location":"Baga","priority":2,"evil":1}]},{"day":2,"items":[{"text":"Fort"}]}]}\n```')
    );
    const r = await t.request("POST", "/ai/plan-trip", { token, body: trip });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.data, {
      days: [
        { date: "2026-03-10", items: [{ text: "Beach", location: "Baga", priority: 2 }] },
        { date: "2026-03-11", items: [{ text: "Fort", location: "", priority: 0 }] },
      ],
    });
    const args = create.mock.calls.at(-1)!.arguments[0] as any;
    assert.equal(args.max_tokens, 2500);
    assert.equal(args.messages[0].role, "system");
    assert.ok(!args.messages[0].content.includes("Goa"), "inputs stay out of the system prompt");
    assert.ok(args.messages[1].content.includes('"destination":"Goa"'));
    assert.ok(args.messages[1].content.includes('"budgetCurrency":"USD"'));
  });

  it("answers 502 when the model returns garbage", async () => {
    answer(() => reply("I cannot do that"));
    const r = await t.request("POST", "/ai/plan-trip", { token, body: trip });
    assert.equal(r.status, 502);
    assert.equal(r.json.message, "Couldn't draft a plan, try again");
  });

  it("retries without JSON mode when Groq rejects the parameter", async () => {
    const seen: unknown[] = [];
    answer((args) => {
      seen.push(args.response_format);
      if (args.response_format) throw new OpenAI.APIError(400, { message: "bad param" }, "bad param", new Headers());
      return reply('{"days":[{"day":1,"items":[{"text":"Walk"}]}]}');
    });
    const r = await t.request("POST", "/ai/plan-trip", { token, body: trip });
    assert.equal(r.status, 200);
    assert.deepEqual(seen, [{ type: "json_object" }, undefined]);
  });

  it("maps a Groq rate limit to 429", async () => {
    answer(() => {
      throw new OpenAI.RateLimitError(429, { message: "slow" }, "slow", new Headers());
    });
    const r = await t.request("POST", "/ai/plan-trip", { token, body: trip });
    assert.equal(r.status, 429);
  });
});

describe("POST /ai/parse-booking with a mocked Groq", () => {
  it("returns validated drafts", async () => {
    answer(() =>
      reply('{"items":[{"kind":"flight","text":"14:30 Flight AI 101 DEL to BOM","date":"2026-03-10","location":"DEL"},{"kind":"x","text":"no date"}]}')
    );
    const r = await t.request("POST", "/ai/parse-booking", { token, body: { text: "Your flight QZ 777" } });
    assert.equal(r.status, 200);
    assert.deepEqual(r.json.data.items, [
      { kind: "flight", text: "14:30 Flight AI 101 DEL to BOM", date: "2026-03-10", location: "DEL" },
    ]);
    const args = create.mock.calls.at(-1)!.arguments[0] as any;
    assert.ok(!args.messages[0].content.includes("QZ 777"), "pasted text stays out of the system prompt");
  });

  it("answers 502 for a malformed reply", async () => {
    answer(() => reply("nothing"));
    const r = await t.request("POST", "/ai/parse-booking", { token, body: { text: "hello" } });
    assert.equal(r.status, 502);
  });

  it("never logs the pasted text, on success or on failure", async () => {
    const logged: string[] = [];
    const capture = (...parts: unknown[]) => {
      logged.push(parts.map((p) => (typeof p === "string" ? p : JSON.stringify(p) + String((p as Error)?.message))).join(" "));
    };
    const spies = (["log", "error", "warn", "info"] as const).map((m) => mock.method(console, m, capture));
    try {
      answer(() => reply('{"items":[]}'));
      await t.request("POST", "/ai/parse-booking", { token, body: { text: `booking ${MARKER}` } });
      answer(() => {
        // An SDK error that echoes the prompt back, the worst case.
        throw new OpenAI.APIError(500, { message: `echo ${MARKER}` }, `echo ${MARKER}`, new Headers());
      });
      const r = await t.request("POST", "/ai/parse-booking", { token, body: { text: `booking ${MARKER}` } });
      assert.equal(r.status, 500);
      assert.ok(!JSON.stringify(r.json).includes(MARKER));
    } finally {
      spies.forEach((s) => s.mock.restore());
    }
    assert.ok(logged.some((line) => line.includes("Groq")), "the failure is still logged");
    assert.ok(!logged.some((line) => line.includes(MARKER)), "the pasted text never reaches the logs");
  });
});
