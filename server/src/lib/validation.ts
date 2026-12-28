import type { Context } from "hono";
import mongoose from "mongoose";
import { REPORT_REASONS, type ReportReason } from "../models/reportSchema";

/** Thrown for bad client input. The app-level error handler turns it into a
 * 400 with [message], so routes can validate before their own try/catch
 * without that catch turning a bad request into a 500. */
export class ValidationError extends Error {}

/** Reads the JSON body and requires it to be an object (or, with
 * [allowArray], an array). Invalid JSON, `null` or a bare string/number would
 * otherwise crash destructuring in the route and surface as a 500. */
export async function readJson<T = Record<string, unknown>>(
  c: Context,
  { allowArray = false }: { allowArray?: boolean } = {}
): Promise<T> {
  let body: unknown;
  try {
    body = await c.req.json();
  } catch {
    throw new ValidationError("Request body must be valid JSON");
  }
  if (body === null || typeof body !== "object" || (Array.isArray(body) && !allowArray)) {
    throw new ValidationError("Request body must be a JSON object");
  }
  return body as T;
}

type Body = Record<string, unknown>;

function has(body: Body, key: string): boolean {
  return body[key] !== undefined;
}

export function requiredString(body: Body, key: string, label: string, max: number): string {
  const value = body[key];
  if (typeof value !== "string" || !value.trim()) {
    throw new ValidationError(`${label} is required`);
  }
  const trimmed = value.trim();
  if (trimmed.length > max) {
    throw new ValidationError(`${label} must be ${max} characters or fewer`);
  }
  return trimmed;
}

/** Missing or blank gives undefined (so the schema default applies). */
export function optionalString(body: Body, key: string, label: string, max: number): string | undefined {
  const value = body[key];
  if (value === undefined || value === null) return undefined;
  if (typeof value !== "string") throw new ValidationError(`${label} must be text`);
  const trimmed = value.trim();
  if (trimmed.length > max) {
    throw new ValidationError(`${label} must be ${max} characters or fewer`);
  }
  return trimmed || undefined;
}

// A date and time with no "Z" or "+05:30" on the end. Up to 6 fraction
// digits, because Dart's toIso8601String() adds microseconds.
const DATE_TIME_WITHOUT_OFFSET = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d{1,6})?)?$/;

export function requiredDate(body: Body, key: string, label: string): Date {
  const value = body[key];
  // The app (including v1.1.0) sends wall-clock dates without an offset.
  // JavaScript reads those in the server's own timezone. Render runs in UTC,
  // so they have always been stored as UTC; adding the "Z" here makes a
  // server in any timezone store the same value. Date-only strings are
  // already read as UTC.
  const text =
    typeof value === "string" && DATE_TIME_WITHOUT_OFFSET.test(value) ? `${value}Z` : value;
  const date = typeof text === "string" || typeof text === "number" ? new Date(text) : null;
  // The year range catches typos and junk like "0" or "99999-01-01".
  if (!date || Number.isNaN(date.getTime()) || date.getUTCFullYear() < 1900 || date.getUTCFullYear() > 2200) {
    throw new ValidationError(`${label} must be a valid date`);
  }
  return date;
}

export function requiredNumber(
  body: Body,
  key: string,
  label: string,
  { min, max, minExclusive = false }: { min: number; max: number; minExclusive?: boolean }
): number {
  const value = body[key];
  if (typeof value !== "number" || !Number.isFinite(value)) {
    throw new ValidationError(`${label} must be a number`);
  }
  if (minExclusive ? value <= min : value < min) {
    throw new ValidationError(`${label} must be ${minExclusive ? "more than" : "at least"} ${min}`);
  }
  if (value > max) throw new ValidationError(`${label} is too large`);
  return value;
}

export function requiredInteger(body: Body, key: string, label: string, min: number, max: number): number {
  const value = body[key];
  if (typeof value !== "number" || !Number.isInteger(value) || value < min || value > max) {
    throw new ValidationError(`${label} must be a whole number from ${min} to ${max}`);
  }
  return value;
}

export function requiredBoolean(body: Body, key: string, label: string): boolean {
  const value = body[key];
  if (typeof value !== "boolean") throw new ValidationError(`${label} must be true or false`);
  return value;
}

/** ISO 4217-style code: three letters, returned uppercase. */
export function currencyCode(body: Body, key: string): string {
  const value = body[key];
  if (typeof value !== "string" || !/^[A-Za-z]{3}$/.test(value.trim())) {
    throw new ValidationError("Currency must be a 3-letter code, like INR or USD");
  }
  return value.trim().toUpperCase();
}

/** Six hex digits with an optional leading #, stored without it. */
export function hexColor(body: Body, key: string): string {
  const value = body[key];
  if (typeof value !== "string" || !/^#?[0-9A-Fa-f]{6}$/.test(value.trim())) {
    throw new ValidationError("Cover color must be a hex color like FF6B4A");
  }
  return value.trim().replace("#", "").toUpperCase();
}

export function requiredObjectId(body: Body, key: string, label: string): string {
  const value = body[key];
  if (typeof value !== "string" || !mongoose.isValidObjectId(value)) {
    throw new ValidationError(`${label} is required`);
  }
  return value;
}

/** Runs [parse] only when [key] is present, for partial (PUT) updates. */
export function ifPresent<T>(body: Body, key: string, parse: () => T): T | undefined {
  return has(body, key) ? parse() : undefined;
}

// ---- Per-resource input rules -------------------------------------------

// Caps per trip and per user. Each trip is one MongoDB document (max 16 MB)
// holding its itinerary, packing list and expenses, so the per-trip caps
// keep it far below that; tripsPerUser caps how many trip documents one
// account can create.
export const LIMITS = {
  tripsPerUser: 100,
  itineraryPerTrip: 200,
  packingPerTrip: 300,
  expensesPerTrip: 500,
  packingItemsPerRequest: 100,
  itineraryItemsPerRequest: 50,
};

export interface TripInput {
  title?: string;
  destination?: string;
  startDate?: Date;
  endDate?: Date;
  coverColor?: string;
  budgetAmount?: number | null;
  budgetCurrency?: string;
}

/** [partial] = only validate fields that are present (for PUT). */
export function parseTrip(body: Body, partial: boolean): TripInput {
  const field = <T>(key: string, parse: () => T) => (partial ? ifPresent(body, key, parse) : parse());
  return {
    title: field("title", () => requiredString(body, "title", "Title", 100)),
    destination: field("destination", () => requiredString(body, "destination", "Destination", 100)),
    startDate: field("startDate", () => requiredDate(body, "startDate", "Start date")),
    endDate: field("endDate", () => requiredDate(body, "endDate", "End date")),
    coverColor: ifPresent(body, "coverColor", () => hexColor(body, "coverColor")),
    // null clears the budget.
    budgetAmount:
      body.budgetAmount === null
        ? null
        : ifPresent(body, "budgetAmount", () =>
            requiredNumber(body, "budgetAmount", "Budget", { min: 0, max: 1e12 })
          ),
    budgetCurrency: ifPresent(body, "budgetCurrency", () => currencyCode(body, "budgetCurrency")),
  };
}

export function checkTripDates(startDate: Date, endDate: Date): void {
  if (endDate.getTime() < startDate.getTime()) {
    throw new ValidationError("End date can't be before the start date");
  }
}

export interface ItineraryInput {
  text?: string;
  date?: Date;
  priority?: number;
  location?: string;
}

export function parseItineraryItem(body: Body, partial: boolean): ItineraryInput {
  const field = <T>(key: string, parse: () => T) => (partial ? ifPresent(body, key, parse) : parse());
  return {
    text: field("text", () => requiredString(body, "text", "Activity", 500)),
    date: field("date", () => requiredDate(body, "date", "Date")),
    // Matches the app's TodoPriority values (trivial 0 … critical 4).
    priority: ifPresent(body, "priority", () => requiredInteger(body, "priority", "Priority", 0, 4)),
    location: ifPresent(body, "location", () => optionalString(body, "location", "Location", 200) ?? ""),
  };
}

/** Validates one itinerary item that is an element of an array body. */
export function parseItineraryElement(raw: unknown): ItineraryInput {
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
    throw new ValidationError("Each itinerary item must be an object");
  }
  return parseItineraryItem(raw as Body, false);
}

export interface PackingInput {
  text?: string;
  category?: string;
}

export function parsePackingItem(body: unknown, partial: boolean): PackingInput {
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    throw new ValidationError("Each packing item must be an object");
  }
  const b = body as Body;
  return {
    text: partial
      ? ifPresent(b, "text", () => requiredString(b, "text", "Item", 200))
      : requiredString(b, "text", "Item", 200),
    category: optionalString(b, "category", "Category", 50),
  };
}

export interface ExpenseInput {
  title?: string;
  amount?: number;
  currency?: string;
  category?: string;
  date?: Date;
}

export function parseExpense(body: Body, partial: boolean): ExpenseInput {
  const field = <T>(key: string, parse: () => T) => (partial ? ifPresent(body, key, parse) : parse());
  return {
    title: field("title", () => requiredString(body, "title", "Title", 200)),
    amount: field("amount", () =>
      requiredNumber(body, "amount", "Amount", { min: 0, max: 1e12, minExclusive: true })
    ),
    currency: ifPresent(body, "currency", () => currencyCode(body, "currency")),
    category: optionalString(body, "category", "Category", 50),
    date: ifPresent(body, "date", () => requiredDate(body, "date", "Date")),
  };
}

export interface ReportInput {
  reportedUserId: string;
  reason: ReportReason;
  note: string;
}

export function parseReport(body: Body): ReportInput {
  const reportedUserId = requiredObjectId(body, "reportedUserId", "Reported traveler");
  const reason = body.reason;
  if (typeof reason !== "string" || !(REPORT_REASONS as readonly string[]).includes(reason)) {
    throw new ValidationError("Choose a reason for the report");
  }
  return {
    reportedUserId,
    reason: reason as ReportReason,
    note: optionalString(body, "note", "Note", 500) ?? "",
  };
}

/** Drops undefined keys so a partial update only touches fields it was given. */
export function definedOnly<T extends object>(input: T): Partial<T> {
  return Object.fromEntries(Object.entries(input).filter(([, v]) => v !== undefined)) as Partial<T>;
}
