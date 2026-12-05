import { Hono } from "hono";
import Trip from "../models/tripSchema";
import { requireAuth } from "../middleware/auth";
import { prepareTrips } from "../middleware/trips";
import { itemMissing, objectIdOrNull, positionalSet, tripFilter, tripNotFound } from "../lib/trips";
import type { AppEnv } from "../types/hono";
import {
  definedOnly,
  LIMITS,
  parseItineraryItem,
  readJson,
  requiredBoolean,
} from "../lib/validation";
export const itineraryRoutes = new Hono<AppEnv>();
itineraryRoutes.use("*", requireAuth, prepareTrips);
// Request bodies are validated before each try block, so bad input becomes
// a 400 from the app's error handler rather than being caught as a 500.
// Every write is one atomic update on the trip document, so two edits at the
// same time (say, two activities added from two phones) can't overwrite
// each other.
const LABEL = "Itinerary item";
itineraryRoutes.get("/:tripId/itinerary", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const trip = await Trip.findOne(filter).select("itinerary").lean();
    if (!trip) return tripNotFound(c);
    return c.json({ success: true, message: "Itinerary found", data: trip.itinerary });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error fetching itinerary" }, 500);
  }
});
itineraryRoutes.post("/:tripId/itinerary", async (c) => {
  const input = definedOnly(parseItineraryItem(await readJson(c), false));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    // Only matches while the trip has fewer than the limit (no item at the
    // last allowed index yet), so the check and the push can't race.
    const { matchedCount } = await Trip.updateOne(
      { ...filter, [`itinerary.${LIMITS.itineraryPerTrip - 1}`]: { $exists: false } },
      { $push: { itinerary: { ...input, dateOfCreation: new Date() } } }
    );
    if (matchedCount === 0) {
      if (!(await Trip.exists(filter))) return tripNotFound(c);
      return c.json(
        { success: false, message: `A trip can have up to ${LIMITS.itineraryPerTrip} activities` },
        400
      );
    }
    return c.json({ success: true, message: "Itinerary item added" }, 201);
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error adding itinerary item" }, 500);
  }
});
itineraryRoutes.put("/:tripId/itinerary/:itemId", async (c) => {
  // Only text/date/priority/location can change here; `completed` has its
  // own route and dateOfCreation never changes.
  const changes = definedOnly(parseItineraryItem(await readJson(c), true));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const itemId = objectIdOrNull(c.req.param("itemId"));
    if (!itemId) return itemMissing(c, filter, LABEL);
    const itemFilter = { ...filter, "itinerary._id": itemId };
    const found =
      Object.keys(changes).length > 0
        ? (await Trip.updateOne(itemFilter, { $set: positionalSet("itinerary", changes) })).matchedCount > 0
        : Boolean(await Trip.exists(itemFilter));
    if (!found) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Itinerary item updated" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error updating itinerary item" }, 500);
  }
});
itineraryRoutes.delete("/:tripId/itinerary/:itemId", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const itemId = objectIdOrNull(c.req.param("itemId"));
    if (!itemId) return itemMissing(c, filter, LABEL);
    const { matchedCount } = await Trip.updateOne(
      { ...filter, "itinerary._id": itemId },
      { $pull: { itinerary: { _id: itemId } } }
    );
    if (matchedCount === 0) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Itinerary item deleted" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error deleting itinerary item" }, 500);
  }
});
itineraryRoutes.put("/:tripId/itinerary/:itemId/completedStatus", async (c) => {
  const completed = requiredBoolean(await readJson(c), "completed", "completed");
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const itemId = objectIdOrNull(c.req.param("itemId"));
    if (!itemId) return itemMissing(c, filter, LABEL);
    const { matchedCount } = await Trip.updateOne(
      { ...filter, "itinerary._id": itemId },
      { $set: { "itinerary.$.completed": completed } }
    );
    if (matchedCount === 0) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Itinerary item completion status updated" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error updating completion status" }, 500);
  }
});
