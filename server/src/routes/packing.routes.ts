import { Hono } from "hono";
import Trip from "../models/tripSchema";
import { requireAuth } from "../middleware/auth";
import { prepareTrips } from "../middleware/trips";
import { itemMissing, objectIdOrNull, positionalSet, tripFilter, tripNotFound } from "../lib/trips";
import type { AppEnv } from "../types/hono";
import {
  definedOnly,
  LIMITS,
  parsePackingItem,
  readJson,
  requiredBoolean,
  ValidationError,
} from "../lib/validation";
export const packingRoutes = new Hono<AppEnv>();
packingRoutes.use("*", requireAuth, prepareTrips);
// Request bodies are validated before each try block, so bad input becomes
// a 400 from the app's error handler rather than being caught as a 500.
// Every write is one atomic update on the trip document, so ticking items
// off quickly (or from two phones) can't overwrite another change.
const LABEL = "Packing item";
packingRoutes.get("/:tripId/packing", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const trip = await Trip.findOne(filter).select("packingItems").lean();
    if (!trip) return tripNotFound(c);
    return c.json({ success: true, message: "Packing items found", data: trip.packingItems });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error fetching packing items" }, 500);
  }
});
// Accepts one item or an array of items (packing list templates add several).
packingRoutes.post("/:tripId/packing", async (c) => {
  const body = await readJson<unknown>(c, { allowArray: true });
  const rawItems = Array.isArray(body) ? body : [body];
  if (rawItems.length === 0) {
    throw new ValidationError("Add at least one packing item");
  }
  if (rawItems.length > LIMITS.packingItemsPerRequest) {
    throw new ValidationError(`Add at most ${LIMITS.packingItemsPerRequest} items at once`);
  }
  const items = rawItems.map((raw) => definedOnly(parsePackingItem(raw, false)));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    // Only matches while the whole batch still fits under the limit (no
    // item yet at index limit - batch size), so the check and the push
    // can't race.
    const { matchedCount } = await Trip.updateOne(
      { ...filter, [`packingItems.${LIMITS.packingPerTrip - items.length}`]: { $exists: false } },
      { $push: { packingItems: { $each: items } } }
    );
    if (matchedCount === 0) {
      if (!(await Trip.exists(filter))) return tripNotFound(c);
      return c.json(
        { success: false, message: `A packing list can have up to ${LIMITS.packingPerTrip} items` },
        400
      );
    }
    return c.json({ success: true, message: "Packing item(s) added" }, 201);
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error adding packing item" }, 500);
  }
});
packingRoutes.put("/:tripId/packing/:itemId", async (c) => {
  // Only text/category change here; `packed` has its own route.
  const changes = definedOnly(parsePackingItem(await readJson(c), true));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const itemId = objectIdOrNull(c.req.param("itemId"));
    if (!itemId) return itemMissing(c, filter, LABEL);
    const itemFilter = { ...filter, "packingItems._id": itemId };
    const found =
      Object.keys(changes).length > 0
        ? (await Trip.updateOne(itemFilter, { $set: positionalSet("packingItems", changes) })).matchedCount > 0
        : Boolean(await Trip.exists(itemFilter));
    if (!found) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Packing item updated" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error updating packing item" }, 500);
  }
});
packingRoutes.delete("/:tripId/packing/:itemId", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const itemId = objectIdOrNull(c.req.param("itemId"));
    if (!itemId) return itemMissing(c, filter, LABEL);
    const { matchedCount } = await Trip.updateOne(
      { ...filter, "packingItems._id": itemId },
      { $pull: { packingItems: { _id: itemId } } }
    );
    if (matchedCount === 0) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Packing item deleted" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error deleting packing item" }, 500);
  }
});
packingRoutes.put("/:tripId/packing/:itemId/packedStatus", async (c) => {
  const packed = requiredBoolean(await readJson(c), "packed", "packed");
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const itemId = objectIdOrNull(c.req.param("itemId"));
    if (!itemId) return itemMissing(c, filter, LABEL);
    const { matchedCount } = await Trip.updateOne(
      { ...filter, "packingItems._id": itemId },
      { $set: { "packingItems.$.packed": packed } }
    );
    if (matchedCount === 0) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Packing item status updated" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error updating packing item status" }, 500);
  }
});
