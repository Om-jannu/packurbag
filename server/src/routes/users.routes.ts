import { Hono } from "hono";
import mongoose from "mongoose";
import { readJson, requiredObjectId, ValidationError } from "../lib/validation";
import User from "../models/userSchema";
import { requireAuth } from "../middleware/auth";
import { rateLimit } from "../middleware/rate-limit";
import type { AppEnv } from "../types/hono";
import type { LocationBody } from "../types/requests";

export const usersRoutes = new Hono<AppEnv>();
usersRoutes.use("*", requireAuth);

// The app updates location when discoverability is toggled and when the
// Nearby screen opens. This cap stops a script from moving its own position
// around rapidly to probe where other travelers are.
usersRoutes.use("/location", rateLimit({ limit: 30, windowMs: 60 * 60 * 1000 }));

/** Two decimal places is a grid of roughly 1.1 km. Only this coarse position
 * is ever stored, so neither the database nor /travelers/nearby distances can
 * reveal anyone's exact location. */
function coarsen(value: number): number {
  return Math.round(value * 100) / 100;
}

function isCoordinate(value: unknown, limit: number): value is number {
  return typeof value === "number" && Number.isFinite(value) && Math.abs(value) <= limit;
}

usersRoutes.put("/location", async (c) => {
  const { lat, lng, isDiscoverable } = await readJson<LocationBody>(c);
  const hasCoordinates = lat !== undefined || lng !== undefined;
  if (hasCoordinates && !(isCoordinate(lat, 90) && isCoordinate(lng, 180))) {
    return c.json(
      { success: false, message: "lat must be between -90 and 90 and lng between -180 and 180" },
      400
    );
  }
  if (isDiscoverable !== undefined && typeof isDiscoverable !== "boolean") {
    return c.json({ success: false, message: "isDiscoverable must be true or false" }, 400);
  }
  try {
    const user = await User.findById(c.get("userId"));
    if (!user) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (hasCoordinates) {
      user.location = { type: "Point", coordinates: [coarsen(lng as number), coarsen(lat as number)] };
      user.locationUpdatedAt = new Date();
    }
    if (isDiscoverable !== undefined) {
      user.isDiscoverable = isDiscoverable;
      if (!isDiscoverable) {
        // Opting out also forgets the last shared location.
        user.location = { type: "Point", coordinates: [0, 0] };
        user.locationUpdatedAt = undefined;
      }
    }
    await user.save();
    return c.json({ success: true, message: "Location updated" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error updating location" }, 500);
  }
});

// ---- Blocked travelers --------------------------------------------------
// Blocking hides both people from each other in /travelers/nearby and stops
// the blocked traveler from messaging (see messages.routes.ts). The list is
// stored on the User document, so it's capped.
const MAX_BLOCKS = 500;

usersRoutes.get("/blocks", async (c) => {
  try {
    const me = await User.findById(c.get("userId")).select("blockedUserIds");
    if (!me) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    const users = await User.find({ _id: { $in: me.blockedUserIds } }).select("username");
    const names = new Map(users.map((u) => [u.id as string, u.username]));
    // Keeps the order they were blocked in. Accounts deleted since then
    // simply drop out.
    const data = me.blockedUserIds
      .map((id) => id.toString())
      .filter((id) => names.has(id))
      .map((id) => ({ userId: id, username: names.get(id) }));
    return c.json({ success: true, message: "Blocked travelers found", data });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error loading blocked travelers" }, 500);
  }
});

usersRoutes.post("/blocks", async (c) => {
  const body = await readJson(c);
  const userId = requiredObjectId(body, "userId", "Traveler");
  const myId = c.get("userId");
  if (userId === myId) {
    throw new ValidationError("You can't block yourself");
  }
  try {
    if (!(await User.exists({ _id: userId }))) {
      return c.json({ success: false, message: "That traveler no longer exists" }, 404);
    }
    const me = await User.findById(myId).select("blockedUserIds");
    if (!me) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (me.blockedUserIds.some((id) => id.equals(userId))) {
      return c.json({ success: true, message: "Traveler blocked" });
    }
    // The size check is part of the filter, so two blocks sent at once
    // can't push the list past the cap.
    const result = await User.updateOne(
      { _id: myId, [`blockedUserIds.${MAX_BLOCKS - 1}`]: { $exists: false } },
      { $addToSet: { blockedUserIds: userId } }
    );
    if (result.matchedCount === 0) {
      return c.json(
        { success: false, message: `You can block up to ${MAX_BLOCKS} travelers` },
        400
      );
    }
    return c.json({ success: true, message: "Traveler blocked" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error blocking traveler" }, 500);
  }
});

usersRoutes.delete("/blocks/:userId", async (c) => {
  const userId = c.req.param("userId");
  if (!mongoose.isValidObjectId(userId)) {
    return c.json({ success: false, message: "Invalid user id" }, 400);
  }
  try {
    // Unblocking someone who isn't blocked is fine: the result is the same.
    await User.updateOne({ _id: c.get("userId") }, { $pull: { blockedUserIds: userId } });
    return c.json({ success: true, message: "Traveler unblocked" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error unblocking traveler" }, 500);
  }
});
