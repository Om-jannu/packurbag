import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const script = resolve(dirname(fileURLToPath(import.meta.url)), "release-notes.mjs");
const dir = mkdtempSync(join(tmpdir(), "release-notes-"));
let counter = 0;

function run(tag, extra = []) {
  const out = join(dir, `notes-${counter++}.md`);
  const stdout = execFileSync("node", [script, tag, "--out", out, ...extra], { encoding: "utf8" });
  return { body: readFileSync(out, "utf8"), stdout };
}

for (const v of ["1.5.0", "1.4.0", "1.3.0"]) {
  test(`real changelog, ${v}`, () => {
    const { body, stdout } = run(`v${v}`);
    const lines = body.split("\n");
    assert.equal(lines[0], `## Packurbag ${v}`);
    const highlights = lines.filter((l) => l.startsWith("- ") && !l.startsWith("- **"));
    assert.ok(highlights.length >= 3);
    assert.ok(body.includes("### Which file do I download?"));
    assert.ok(body.includes("Full changelog: https://packurbag.vercel.app/changelog"));
    assert.ok(!body.includes("`"));
    assert.ok(!stdout.includes("::warning::"));
  });
}

test("unescapes the quotes in the real 1.5.0 entry", () => {
  const { body } = run("v1.5.0");
  assert.ok(body.includes('"Everyone"'));
  assert.ok(!body.includes('\\"'));
});

test("missing version writes the fallback and does not fail", () => {
  const { body, stdout } = run("v9.9.9");
  assert.ok(body.startsWith("## Packurbag 9.9.9\n"));
  assert.ok(body.includes("See the changelog for what is new: https://packurbag.vercel.app/changelog"));
  assert.ok(body.includes("### Which file do I download?"));
  assert.ok(stdout.includes("::warning::"));
});

test("unreadable changelog file writes the fallback and does not fail", () => {
  const { body, stdout } = run("v1.5.0", ["--changelog", join(dir, "nope.tsx")]);
  assert.ok(body.includes("See the changelog for what is new"));
  assert.ok(stdout.includes("::warning::"));
});

test("fixture: escaped quotes, object form, markdown", () => {
  const BT = "`";
  const fixture = join(dir, "fixture.tsx");
  writeFileSync(
    fixture,
    String.raw`const ENTRIES = [
  {
    version: "2.0.0",
    date: "x",
    highlights: [
      "Say \"hi\" and it's fine, with a \\ backslash and \u00e9.",
      'Single \'quoted\' with ${BT}code${BT} and **bold**.',
      { text: "Object form with [a link](https://example.com).", href: "https://example.com", linkLabel: "text: no" },
      "Third, with a } brace and ] bracket.",
    ],
  },
  { version: "1.0.0", date: "y", highlights: ["old"] },
];`,
  );
  const { body } = run("v2.0.0", ["--changelog", fixture]);
  assert.ok(body.includes('- Say "hi" and it\'s fine, with a \\ backslash and é.'));
  assert.ok(body.includes("- Single 'quoted' with code and bold."));
  assert.ok(body.includes("- Object form with a link."));
  assert.ok(body.includes("- Third, with a } brace and ] bracket."));
  assert.ok(!body.includes("- old"));
  assert.ok(!body.includes("`"));
});
