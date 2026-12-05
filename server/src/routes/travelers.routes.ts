import { Hono } from "hono";
import User from "../models/userSchema";
import { requireAuth } from "../middleware/auth";
import type { AppEnv } from "../types/hono";

export const travelersRoutes = new Hono<AppEnv>();
travelersRoutes.use("*", requireAuth);

const DEFAULT_RADIUS_KM = 50;
const MAX_RADIUS_KM = 200;
const MAX_RESULTS = 50;
// A location older than this is probably not where the traveler is now.
// The app refreshes it whenever the Nearby screen is opened.
const LOCATION_MAX_AGE_MS = 7 * 24 * 60 * 60 * 1000;

travelersRoutes.get("/nearby", async (c) => {
  const requestedRadius = Number(c.req.query("radiusKm"));
  const radiusKm =
    Number.isFinite(requestedRadius) && requestedRadius > 0
      ? Math.min(requestedRadius, MAX_RADIUS_KM)
      : DEFAULT_RADIUS_KM;
  try {
    const me = await User.findById(c.get("userId"));
    if (!me) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (!me.isDiscoverable) {
      return c.json({
        success: false,
        message: "Turn on discoverability to see nearby travelers",
      });
    }
    if (!me.locationUpdatedAt) {
      return c.json({
        success: false,
        message: "Share your location to see nearby travelers",
      });
    }
    const results = await User.aggregate([
      {
        $geoNear: {
          near: { type: "Point", coordinates: me.location.coordinates },
          distanceField: "distanceMeters",
          spherical: true,
          maxDistance: radiusKm * 1000,
          query: {
            isDiscoverable: true,
            // A block hides both people from each other: nobody I blocked,
            // and nobody who blocked me.
            _id: { $nin: [me._id, ...me.blockedUserIds] },
            blockedUserIds: { $ne: me._id },
            // Also excludes accounts that never shared a location, which
            // otherwise sit at the default [0, 0].
            locationUpdatedAt: { $gte: new Date(Date.now() - LOCATION_MAX_AGE_MS) },
          },
        },
      },
      { $limit: MAX_RESULTS },
      { $project: { username: 1, distanceMeters: 1 } },
    ]);
    return c.json({
      success: true,
      message: "Nearby travelers found",
      data: results.map((r) => ({
        userId: r._id,
        username: r.username,
        // Whole kilometres, minimum 1. Stored positions are already coarse
        // (see users.routes.ts); rounding here as well means repeated
        // queries from different spots can't narrow anyone down further
        // than about a kilometre.
        distanceKm: Math.max(1, Math.round(r.distanceMeters / 1000)),
      })),
    });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error finding nearby travelers" }, 500);
  }
});
