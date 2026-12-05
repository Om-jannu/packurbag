import type { MiddlewareHandler } from "hono";
import mongoose, { Types } from "mongoose";
import { moveEmbeddedTrips } from "../lib/move-trips";
import type { AppEnv } from "../types/hono";
/** Runs after requireAuth on every /trips route. It keeps the 404 for a
 * deleted account, and moves the user's old embedded trips into the trips
 * collection on their first trip request, so nobody sees an empty trip list
 * between deploying this server and running `npm run migrate:move-trips`.
 *
 * All four trip routers are mounted on /trips and Hono runs each router's
 * `use("*")` for every /trips path, so the `tripsPrepared` flag keeps this
 * to one query per request. */
export const prepareTrips: MiddlewareHandler<AppEnv> = async (c, next) => {
  if (c.get("tripsPrepared")) return next();
  const userId = c.get("userId");
  // Reads only the trip ids, never the password hash or the trips themselves.
  const user = Types.ObjectId.isValid(userId)
    ? await mongoose.connection
        .collection("users")
        .findOne({ _id: new Types.ObjectId(userId) }, { projection: { _id: 1, "trips._id": 1 } })
    : null;
  if (!user) {
    return c.json({ success: false, message: "User not found" }, 404);
  }
  if (Array.isArray(user.trips) && user.trips.length > 0) {
    await moveEmbeddedTrips(user._id);
  }
  c.set("tripsPrepared", true);
  await next();
};
