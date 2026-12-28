import {
  optionalString,
  requiredDate,
  requiredInteger,
  requiredString,
  ValidationError,
} from "./validation";

/** Largest serialized payload stored on a message. */
export const MAX_PAYLOAD_BYTES = 40 * 1024;
export const MAX_SHARED_ITEMS = 100;

export interface ItineraryPayload {
  v: 1;
  title: string;
  destination: string;
  startDate: string;
  endDate: string;
  items: { text: string; date: string; location?: string; priority?: number }[];
}

type Body = Record<string, unknown>;

function isObject(value: unknown): value is Body {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

// Dates are stored as calendar days (YYYY-MM-DD). The app keeps itinerary
// dates at UTC midnight, so the UTC date is the day the traveler meant.
function day(body: Body, key: string, label: string): string {
  return requiredDate(body, key, label).toISOString().slice(0, 10);
}

/**
 * Validates an itinerary card payload and rebuilds it from known fields only,
 * so nothing else the client sent is ever stored.
 */
export function parseItineraryPayload(raw: unknown): ItineraryPayload {
  if (!isObject(raw)) throw new ValidationError("Itinerary payload must be an object");
  if (raw.v !== 1) throw new ValidationError("Unsupported itinerary version");
  const rawItems = raw.items;
  if (!Array.isArray(rawItems) || rawItems.length < 1 || rawItems.length > MAX_SHARED_ITEMS) {
    throw new ValidationError(`An itinerary needs 1 to ${MAX_SHARED_ITEMS} activities`);
  }
  const startDate = day(raw, "startDate", "Start date");
  const endDate = day(raw, "endDate", "End date");
  if (endDate < startDate) throw new ValidationError("End date can't be before the start date");
  const items = rawItems.map((item) => {
    if (!isObject(item)) throw new ValidationError("Each activity must be an object");
    const location = optionalString(item, "location", "Location", 200);
    const out: ItineraryPayload["items"][number] = {
      text: requiredString(item, "text", "Activity", 500),
      date: day(item, "date", "Date"),
    };
    if (location) out.location = location;
    if (item.priority !== undefined) {
      out.priority = requiredInteger(item, "priority", "Priority", 0, 4);
    }
    return out;
  });
  const payload: ItineraryPayload = {
    v: 1,
    title: requiredString(raw, "title", "Title", 100),
    destination: requiredString(raw, "destination", "Destination", 100),
    startDate,
    endDate,
    items,
  };
  if (Buffer.byteLength(JSON.stringify(payload), "utf8") > MAX_PAYLOAD_BYTES) {
    throw new ValidationError("Itinerary is too large to share");
  }
  return payload;
}
