import mongoose, { Types } from "mongoose";
/**
 * Copies a user's trips from the old embedded `users.trips` array into the
 * `trips` collection, keeping every trip and item _id (the app keys its
 * on-device documents by trip id and receipt photos by expense id), then
 * removes the array from the user.
 *
 * Works on the raw collections because the User schema no longer knows
 * `trips`. Safe to call any number of times and from several places at once:
 * each copy is a `$setOnInsert` upsert, so a trip that was already copied
 * (and maybe edited since) is never overwritten.
 */
export async function moveEmbeddedTrips(
  userId: Types.ObjectId
): Promise<{ moved: number; alreadyMoved: number }> {
  const users = mongoose.connection.collection("users");
  const trips = mongoose.connection.collection("trips");
  const user = await users.findOne(
    { _id: userId, "trips.0": { $exists: true } },
    { projection: { trips: 1 } }
  );
  const list: ({ _id: Types.ObjectId } & Record<string, unknown>)[] = Array.isArray(user?.trips)
    ? user.trips
    : [];
  if (list.length === 0) return { moved: 0, alreadyMoved: 0 };
  const result = await trips.bulkWrite(
    list.map(({ _id, ...fields }) => ({
      updateOne: {
        filter: { _id },
        update: { $setOnInsert: { ...fields, userId } },
        upsert: true,
      },
    })),
    { ordered: false }
  );
  const moved = result.upsertedCount;
  // Only remove the array if it still has the trips just copied. While
  // Render swaps instances during a deploy, the old server may still push a
  // new trip into it; then the size differs, the unset is skipped, and the
  // next call copies that trip too.
  await users.updateOne({ _id: userId, trips: { $size: list.length } }, { $unset: { trips: "" } });
  return { moved, alreadyMoved: list.length - moved };
}
