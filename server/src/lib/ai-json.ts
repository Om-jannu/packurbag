import type { Context } from "hono";
import { APIError, RateLimitError } from "openai";
import { groq, GROQ_MODEL } from "./groq";

/** Pulls the JSON object out of a model reply: strips Markdown code fences
 * and any prose around the braces. Returns null when nothing parses. */
export function extractJson(text: string): unknown {
  if (typeof text !== "string") return null;
  const unfenced = text.replace(/```(?:json)?/gi, "");
  const start = unfenced.indexOf("{");
  const end = unfenced.lastIndexOf("}");
  if (start === -1 || end <= start) return null;
  try {
    return JSON.parse(unfenced.slice(start, end + 1));
  } catch {
    return null;
  }
}

/** Asks Groq for a JSON object. Uses JSON mode and, if Groq rejects that
 * parameter for the model, asks again with the prompt alone. Returns the raw
 * reply text. Errors are left for [respondToGroqError]. */
export async function callGroqJson(opts: { system: string; user: string; maxTokens: number }): Promise<string> {
  if (!groq) throw new Error("Groq is not configured");
  const messages = [
    { role: "system" as const, content: opts.system },
    { role: "user" as const, content: opts.user },
  ];
  const base = { model: GROQ_MODEL, messages, temperature: 0.2, max_tokens: opts.maxTokens };
  let completion;
  try {
    completion = await groq.chat.completions.create({ ...base, response_format: { type: "json_object" } });
  } catch (error) {
    // Only a plain 400 means "this parameter is not accepted". Rate limits,
    // server errors and context-length errors are not retried here.
    if (error instanceof APIError && error.status === 400 && error.code !== "context_length_exceeded") {
      completion = await groq.chat.completions.create(base);
    } else {
      throw error;
    }
  }
  return completion.choices[0]?.message?.content ?? "";
}

/** Maps a Groq failure to the response the existing AI routes give. With
 * [quiet], only the status and code are logged: the error object can carry
 * request details, and these routes handle user-pasted text. */
export function respondToGroqError(
  c: Context,
  error: unknown,
  opts: { quiet: boolean; contextTooLongMessage: string; failureMessage: string }
) {
  const detail = (label: string) => {
    if (!opts.quiet) return console.error(label, error);
    const e = error as { status?: unknown; code?: unknown };
    console.error(label, `status=${String(e?.status)} code=${String(e?.code)}`);
  };
  if (error instanceof RateLimitError) {
    detail("Groq rate limit hit:");
    return c.json(
      { success: false, message: "The AI assistant is getting a lot of use right now — try again in a minute." },
      429
    );
  }
  if (error instanceof APIError && error.code === "context_length_exceeded") {
    detail("Groq context length exceeded:");
    return c.json({ success: false, message: opts.contextTooLongMessage }, 400);
  }
  detail("Error calling Groq:");
  return c.json({ success: false, message: opts.failureMessage }, 500);
}

const CONTROL_CHARS = /[\u0000-\u001f\u007f]/g;

function cleanText(value: unknown, max: number): string {
  if (typeof value !== "string") return "";
  return value.replace(CONTROL_CHARS, " ").replace(/\s+/g, " ").trim().slice(0, max);
}

export const PLAN_MAX_DAYS = 14;
export const PLAN_MAX_ITEMS_PER_DAY = 8;
export const BOOKING_MAX_ITEMS = 20;
export const BOOKING_KINDS = ["flight", "hotel", "train", "cab", "other"] as const;
export type BookingKind = (typeof BOOKING_KINDS)[number];

export interface PlanItem {
  text: string;
  location: string;
  priority: number;
}
export interface PlanDay {
  date: string;
  items: PlanItem[];
}

const DAY_MS = 24 * 60 * 60 * 1000;

function isoDay(date: Date): string {
  return date.toISOString().slice(0, 10);
}

/** Rebuilds the model's plan from scratch: only known keys, clamped lengths,
 * invalid days and items dropped. Day numbers become dates counted from
 * [startDate]. Returns null when no usable item is left. */
export function validatePlan(raw: unknown, startDate: Date, dayCount: number): PlanDay[] | null {
  const days = (raw as { days?: unknown } | null)?.days;
  if (!Array.isArray(days)) return null;
  const lastDay = Math.min(dayCount, PLAN_MAX_DAYS);
  const byDay = new Map<number, PlanItem[]>();
  for (const day of days.slice(0, PLAN_MAX_DAYS * 2)) {
    if (!day || typeof day !== "object") continue;
    const number = (day as { day?: unknown }).day;
    if (typeof number !== "number" || !Number.isInteger(number) || number < 1 || number > lastDay) continue;
    const rawItems = (day as { items?: unknown }).items;
    if (!Array.isArray(rawItems)) continue;
    const items = byDay.get(number) ?? [];
    for (const item of rawItems.slice(0, PLAN_MAX_ITEMS_PER_DAY * 2)) {
      if (items.length >= PLAN_MAX_ITEMS_PER_DAY) break;
      if (!item || typeof item !== "object") continue;
      const text = cleanText((item as { text?: unknown }).text, 200);
      if (!text) continue;
      const priority = (item as { priority?: unknown }).priority;
      items.push({
        text,
        location: cleanText((item as { location?: unknown }).location, 100),
        priority:
          typeof priority === "number" && Number.isInteger(priority) && priority >= 0 && priority <= 4 ? priority : 0,
      });
    }
    if (items.length > 0) byDay.set(number, items);
  }
  if (byDay.size === 0) return null;
  return [...byDay.keys()]
    .sort((a, b) => a - b)
    .map((number) => ({
      date: isoDay(new Date(startDate.getTime() + (number - 1) * DAY_MS)),
      items: byDay.get(number)!,
    }));
}

export interface BookingDraft {
  kind: BookingKind;
  text: string;
  date: string;
  location: string;
}

function validIsoDay(value: unknown): string | null {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return null;
  const date = new Date(`${value}T00:00:00Z`);
  if (Number.isNaN(date.getTime()) || isoDay(date) !== value) return null;
  if (date.getUTCFullYear() < 1900 || date.getUTCFullYear() > 2200) return null;
  return value;
}

/** Same idea as [validatePlan], for booking drafts. An empty list is a valid
 * answer (nothing found). Returns null when the reply is not shaped right. */
export function validateBookings(raw: unknown): BookingDraft[] | null {
  const items = (raw as { items?: unknown } | null)?.items;
  if (!Array.isArray(items)) return null;
  const out: BookingDraft[] = [];
  for (const item of items.slice(0, BOOKING_MAX_ITEMS * 3)) {
    if (out.length >= BOOKING_MAX_ITEMS) break;
    if (!item || typeof item !== "object") continue;
    const text = cleanText((item as { text?: unknown }).text, 200);
    const date = validIsoDay((item as { date?: unknown }).date);
    if (!text || !date) continue;
    const kind = (item as { kind?: unknown }).kind;
    out.push({
      kind: (BOOKING_KINDS as readonly unknown[]).includes(kind) ? (kind as BookingKind) : "other",
      text,
      date,
      location: cleanText((item as { location?: unknown }).location, 200),
    });
  }
  return out;
}
