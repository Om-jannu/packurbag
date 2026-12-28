import { Hono } from "hono";
import { Types } from "mongoose";
import Trip from "../models/tripSchema";
import { requireAuth } from "../middleware/auth";
import { prepareTrips } from "../middleware/trips";
import { tripFilter, tripNotFound } from "../lib/trips";
import type { AppEnv } from "../types/hono";
import {
  checkTripDates,
  definedOnly,
  LIMITS,
  parseTrip,
  readJson,
  ValidationError,
} from "../lib/validation";
export const tripsRoutes = new Hono<AppEnv>();
tripsRoutes.use("*", requireAuth, prepareTrips);
// Fetch trips
tripsRoutes.get("/", async (c) => {
  try {
    // Sorted by _id so trips come back in the order they were created, as
    // they did from the old embedded array. userId is left out so the JSON
    // matches what the app always got.
    const trips = await Trip.find({ userId: new Types.ObjectId(c.get("userId")) })
      .select("-userId")
      .sort({ _id: 1 })
      .lean();
    return c.json({ success: true, message: "Trips found", data: trips });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error fetching trips" }, 500);
  }
});
// Add trip
tripsRoutes.post("/", async (c) => {
  // Validated before the try block: a ValidationError becomes a 400 in the
  // app's error handler instead of being caught below as a 500.
  const input = parseTrip(await readJson(c), false);
  checkTripDates(input.startDate!, input.endDate!);
  try {
    const userId = new Types.ObjectId(c.get("userId"));
    // Two creates at the same moment can both pass this count and go one
    // over the cap. That's harmless; the cap only stops runaway growth.
    if ((await Trip.countDocuments({ userId })) >= LIMITS.tripsPerUser) {
      return c.json(
        { success: false, message: `You can have up to ${LIMITS.tripsPerUser} trips. Delete an old one first.` },
        400
      );
    }
    const created = await Trip.create({ ...definedOnly(input), userId });
    // data is additive: apps that only read success/message are unaffected.
    return c.json(
      { success: true, message: "Trip added successfully", data: { _id: created._id } },
      201
    );
  } catch (error) {
    console.error("Error adding trip:", error);
    return c.json({ success: false, message: "Error adding trip" }, 500);
  }
});
// Edit trip
tripsRoutes.put("/:tripId", async (c) => {
  // Only known, validated fields are applied. Object.assign(trip, body)
  // would also let through fields such as itinerary/packingItems/expenses
  // and silently wipe those arrays.
  const changes = definedOnly(parseTrip(await readJson(c), true));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const trip = await Trip.findOne(filter).select("startDate endDate").lean();
    if (!trip) return tripNotFound(c);
    checkTripDates(changes.startDate ?? trip.startDate, changes.endDate ?? trip.endDate);
    if (Object.keys(changes).length > 0) {
      await Trip.updateOne(filter, { $set: changes });
    }
    return c.json({ success: true, message: "Trip updated successfully" });
  } catch (error) {
    // Bad dates (checked above against the stored trip) are a 400, not a 500.
    if (error instanceof ValidationError) throw error;
    console.error(error);
    return c.json({ success: false, message: "Error updating trip" }, 500);
  }
});
// Delete trip
tripsRoutes.delete("/:tripId", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const { deletedCount } = await Trip.deleteOne(filter);
    if (deletedCount === 0) return tripNotFound(c);
    return c.json({ success: true, message: "Trip deleted successfully" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error deleting trip" }, 500);
  }
});
