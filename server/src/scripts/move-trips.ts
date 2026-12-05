/**
 * One-off migration: moves trips that are still embedded in user documents
 * into the `trips` collection (one document per trip), keeping every trip,
 * itinerary, packing and expense _id, then removes the old array.
 *
 * The server also does this for a user on their next trip request, so this
 * is a cleanup for users who haven't opened the app since. Run it any time
 * after deploying the server that has the trips collection. It is safe to
 * run while the server is up: a trip that was already copied (and maybe
 * edited since) is never overwritten. A rerun changes nothing.
 *
 *   Dry run (shows what would change, writes nothing):
 *     npm run migrate:move-trips
 *   Apply:
 *     npm run migrate:move-trips -- --apply
 *
 * Uses MONGO_URL from server/.env (or the environment), so make sure it
 * points at the database you mean to change.
 */
import mongoose, { Types } from "mongoose";
import { connectDB, disconnectDB } from "../config/db";
import { moveEmbeddedTrips } from "../lib/move-trips";
async function main() {
  const apply = process.argv.includes("--apply");
  await connectDB();
  const users = mongoose.connection.collection("users");
  const trips = mongoose.connection.collection("trips");
  let userCount = 0;
  let tripCount = 0;
  let alreadyCopied = 0;
  let moved = 0;
  let alreadyMoved = 0;
  const cursor = users.find(
    { "trips.0": { $exists: true } },
    { projection: { _id: 1, "trips._id": 1 } }
  );
  for await (const doc of cursor) {
    userCount++;
    const ids = (doc.trips as { _id: Types.ObjectId }[]).map((trip) => trip._id);
    tripCount += ids.length;
    alreadyCopied += await trips.countDocuments({ _id: { $in: ids } });
    if (apply) {
      const result = await moveEmbeddedTrips(doc._id);
      moved += result.moved;
      alreadyMoved += result.alreadyMoved;
    }
  }
  console.log(
    `Users with embedded trips: ${userCount}. Trips: ${tripCount} (${alreadyCopied} already copied to the trips collection).`
  );
  if (!apply) {
    console.log("Dry run — nothing written. Re-run with --apply to update.");
  } else {
    const left = await users.countDocuments({ "trips.0": { $exists: true } });
    console.log(`Copied ${moved} trips (${alreadyMoved} were already there).`);
    // Only if a trip was added to a user's old array while this ran
    // (an old server instance during a deploy); a rerun picks it up.
    if (left > 0) console.log(`Users still with embedded trips: ${left}. Run --apply again.`);
  }
  await disconnectDB();
}
main().catch(async (error) => {
  console.error("Migration failed:", error);
  await disconnectDB().catch(() => {});
  process.exit(1);
});
