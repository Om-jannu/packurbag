// Builds release-notes.md for a GitHub Release from the website changelog.
//
// Usage: node .github/scripts/release-notes.mjs <tag> [--changelog <file>] [--out <file>]
//
// Reads the ENTRIES array in web/src/app/changelog/page.tsx, finds the entry
// whose version equals the tag without its leading "v", and writes its
// highlights as a bullet list. If the entry is missing or the file cannot be
// parsed it writes a fallback body and prints a warning annotation. It never
// exits non-zero because of a parsing problem: a release must not fail over
// its notes.
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const CHANGELOG_URL = "https://packurbag.vercel.app/changelog";
const DOWNLOAD_SECTION = `### Which file do I download?
- **packurbag.apk**: almost every Android phone from the last ~8 years (64-bit ARM). Start with this one.
- **packurbag-armeabi-v7a.apk**: older 32-bit phones where packurbag.apk won't install.
- **packurbag-x86_64.apk**: Chromebooks and x86_64 emulators.
- **packurbag.aab**: for app stores; phones can't install it directly.`;

const SIMPLE_ESCAPES = { n: "\n", t: "\t", r: "\r", b: "\b", f: "\f", v: "\v", 0: "\0" };

function isQuote(c) {
  return c === '"' || c === "'" || c === "`";
}

// Reads one JS string literal starting at src[start] (a quote character).
// Returns the unescaped value and the index just after the closing quote.
function readString(src, start) {
  const quote = src[start];
  let out = "";
  let i = start + 1;
  while (i < src.length) {
    const c = src[i];
    if (c === quote) return { value: out, end: i + 1 };
    if (c === "\\") {
      const n = src[i + 1];
      if (n === "u" && src[i + 2] === "{") {
        const close = src.indexOf("}", i);
        out += String.fromCodePoint(parseInt(src.slice(i + 3, close), 16));
        i = close + 1;
      } else if (n === "u") {
        out += String.fromCharCode(parseInt(src.slice(i + 2, i + 6), 16));
        i += 6;
      } else if (n === "x") {
        out += String.fromCharCode(parseInt(src.slice(i + 2, i + 4), 16));
        i += 4;
      } else if (n === "\n") {
        i += 2; // line continuation
      } else {
        out += n in SIMPLE_ESCAPES ? SIMPLE_ESCAPES[n] : n;
        i += 2;
      }
    } else {
      out += c;
      i += 1;
    }
  }
  throw new Error("unterminated string literal");
}

// Skips whitespace and comments.
function skipSpace(src, i) {
  for (;;) {
    while (i < src.length && /\s/.test(src[i])) i += 1;
    if (src.startsWith("//", i)) {
      while (i < src.length && src[i] !== "\n") i += 1;
    } else if (src.startsWith("/*", i)) {
      const end = src.indexOf("*/", i + 2);
      if (end < 0) throw new Error("unterminated comment");
      i = end + 2;
    } else {
      return i;
    }
  }
}

// Reads the highlights array whose "[" is at src[start]. Elements are plain
// strings or objects with a text field.
function readHighlights(src, start) {
  const items = [];
  let i = skipSpace(src, start + 1);
  while (src[i] !== "]") {
    if (i >= src.length) throw new Error("unterminated highlights array");
    if (isQuote(src[i])) {
      const s = readString(src, i);
      items.push(s.value);
      i = s.end;
    } else if (src[i] === "{") {
      i += 1;
      let text = null;
      let depth = 1;
      while (depth > 0) {
        if (i >= src.length) throw new Error("unterminated object");
        const c = src[i];
        if (isQuote(c)) {
          i = readString(src, i).end;
        } else if (c === "{") {
          depth += 1;
          i += 1;
        } else if (c === "}") {
          depth -= 1;
          i += 1;
        } else if (depth === 1 && src.startsWith("text", i) && !/[\w$]/.test(src[i - 1])) {
          let j = skipSpace(src, i + 4);
          if (src[j] === ":") {
            j = skipSpace(src, j + 1);
            if (isQuote(src[j])) {
              const s = readString(src, j);
              text = s.value;
              i = s.end;
              continue;
            }
          }
          i += 4;
        } else {
          i += 1;
        }
      }
      if (text === null) throw new Error("highlight object without a text field");
      items.push(text);
    } else {
      throw new Error(`unexpected character ${JSON.stringify(src[i])} in highlights`);
    }
    i = skipSpace(src, i);
    if (src[i] === ",") i = skipSpace(src, i + 1);
  }
  return items;
}

// Returns the highlight strings of the entry for `version`, or null.
export function findHighlights(source, version) {
  const entries = source.indexOf("ENTRIES");
  if (entries < 0) throw new Error("ENTRIES array not found");
  const re = /version\s*:\s*(["'])([^"']*)\1/g;
  re.lastIndex = entries;
  let m;
  while ((m = re.exec(source))) {
    if (m[2] !== version) continue;
    const h = /highlights\s*:\s*\[/g;
    h.lastIndex = m.index;
    const found = h.exec(source);
    if (!found) throw new Error("highlights not found for " + version);
    return readHighlights(source, found.index + found[0].length - 1);
  }
  return null;
}

// Makes a highlight readable as plain text (the in-app update sheet does not render markdown).
export function toPlainText(s) {
  return s
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1")
    .replace(/`+/g, "")
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/\s+/g, " ")
    .trim();
}

export function buildNotes(version, highlights) {
  const heading = `## Packurbag ${version}`;
  if (!highlights || highlights.length === 0) {
    return `${heading}\nSee the changelog for what is new: ${CHANGELOG_URL}\n\n${DOWNLOAD_SECTION}\n`;
  }
  const bullets = highlights.map((h) => `- ${toPlainText(h)}`).join("\n");
  return `${heading}\n${bullets}\n\n${DOWNLOAD_SECTION}\n\nFull changelog: ${CHANGELOG_URL}\n`;
}

function main(argv) {
  const root = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
  let tag = "";
  let changelog = resolve(root, "web/src/app/changelog/page.tsx");
  let out = "release-notes.md";
  for (let i = 0; i < argv.length; i += 1) {
    if (argv[i] === "--changelog") changelog = resolve(argv[++i]);
    else if (argv[i] === "--out") out = argv[++i];
    else tag = argv[i];
  }
  const version = tag.replace(/^v/, "");
  let highlights = null;
  try {
    highlights = findHighlights(readFileSync(changelog, "utf8"), version);
    if (!highlights || highlights.length === 0) {
      console.log(`::warning::No changelog entry found for ${version}; using the fallback release notes.`);
      highlights = null;
    }
  } catch (e) {
    console.log(`::warning::Could not read the changelog (${e.message}); using the fallback release notes.`);
  }
  writeFileSync(out, buildNotes(version, highlights));
  console.log(`Wrote ${out} for ${version}.`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2));
}
