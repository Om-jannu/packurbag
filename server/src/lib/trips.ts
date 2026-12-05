import type { Context } from "hono";
import { Types } from "mongoose";
import Trip from "../models/tripSchema";
import type { AppEnv } from "../types/hono";
export interface TripFilter {
  _id: Types.ObjectId;
  userId: Types.ObjectId;
}
/** Parses an id from the URL; null when it isn't a valid ObjectId, so the
 * route answers 404 like it does for an unknown id instead of a CastError 500. */
export function objectIdOrNull(value: string | undefined): Types.ObjectId | null {
  return value && Types.ObjectId.isValid(value) ? new Types.ObjectId(value) : null;
}
/** Matches the `:tripId` trip only if it belongs to the signed-in user. */
export function tripFilter(c: Context<AppEnv>): TripFilter | null {
  const tripId = objectIdOrNull(c.req.param("tripId"));
  return tripId ? { _id: tripId, userId: new Types.ObjectId(c.get("userId")) } : null;
}
export function tripNotFound(c: Context<AppEnv>) {
  return c.json({ success: false, message: "Trip not found" }, 404);
}
/** `{ text: "x" }` → `{ "itinerary.$.text": "x" }`, for updating the array
 * item matched by `"itinerary._id"` in the filter. */
export function positionalSet(field: string, changes: object): Record<string, unknown> {
  return Object.fromEntries(Object.entries(changes).map(([k, v]) => [`${field}.$.${k}`, v]));
}
/** After an item update matched nothing: tells "no such trip" apart from
 * "no such item in this trip", keeping the two 404 messages the app shows. */
export async function itemMissing(c: Context<AppEnv>, filter: TripFilter, label: string) {
  if (!(await Trip.exists(filter))) return tripNotFound(c);
  return c.json({ success: false, message: `${label} not found` }, 404);
}
