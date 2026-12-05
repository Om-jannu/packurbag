/**
 * One-off migration: rounds every stored location to 2 decimal places
 * (about 1.1 km), matching what PUT /users/location stores since the
 * location-privacy change. Locations saved before that change are exact.
 *
 * Safe to run more than once: already-rounded values don't change, and the
 * write is skipped for them.
 *
 *   Dry run (shows what would change, writes nothing):
 *     npm run migrate:coarsen-locations
 *   Apply:
 *     npm run migrate:coarsen-locations -- --apply
 *
 * Uses MONGO_URL from server/.env (or the environment), so make sure it
 * points at the database you mean to change.
 */
import mongoose from "mongoose";
import { connectDB, disconnectDB } from "../config/db";

const round2 = (value: number) => Math.round(value * 100) / 100;

async function main() {
  const apply = process.argv.includes("--apply");
  await connectDB();
  const users = mongoose.connection.collection("users");

  let total = 0;
  let needsChange = 0;
  const updates: { updateOne: { filter: object; update: object } }[] = [];

  const cursor = users.find(
    { "location.coordinates": { $exists: true } },
    { projection: { "location.coordinates": 1 } }
  );
  for await (const doc of cursor) {
    total++;
    const coordinates = doc.location?.coordinates;
    if (!Array.isArray(coordinates) || coordinates.length !== 2) continue;
    const [lng, lat] = coordinates as [number, number];
    const rounded = [round2(lng), round2(lat)];
    if (rounded[0] === lng && rounded[1] === lat) continue;
    needsChange++;
    updates.push({
      updateOne: {
        filter: { _id: doc._id },
        update: { $set: { "location.coordinates": rounded } },
      },
    });
  }

  console.log(`Users checked: ${total}. Locations needing rounding: ${needsChange}.`);
  if (!apply) {
    console.log("Dry run — nothing written. Re-run with --apply to update.");
  } else if (updates.length > 0) {
    const result = await users.bulkWrite(updates);
    console.log(`Updated ${result.modifiedCount} users.`);
  }
  await disconnectDB();
}

main().catch(async (error) => {
  console.error("Migration failed:", error);
  await disconnectDB().catch(() => {});
  process.exit(1);
});
