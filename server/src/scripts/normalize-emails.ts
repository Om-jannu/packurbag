/**
 * One-off migration: lowercases and trims every stored email, matching how
 * /register stores new accounts. Login already finds old mixed-case emails
 * with a slower case-insensitive lookup; this makes the fast one work.
 *
 * Two accounts whose emails differ only by case (e.g. "Maya@x.com" and
 * "maya@x.com") can't both be lowercased because emails are unique. Those
 * are listed and left unchanged, for you to sort out by hand.
 *
 * Safe to run more than once.
 *
 *   Dry run (shows what would change, writes nothing):
 *     npm run migrate:normalize-emails
 *   Apply:
 *     npm run migrate:normalize-emails -- --apply
 *
 * Uses MONGO_URL from server/.env (or the environment), so make sure it
 * points at the database you mean to change.
 */
import mongoose from "mongoose";
import { connectDB, disconnectDB } from "../config/db";

async function main() {
  const apply = process.argv.includes("--apply");
  await connectDB();
  const users = mongoose.connection.collection("users");

  const all = await users.find({}, { projection: { userEmail: 1 } }).toArray();
  const byNormalized = new Map<string, { _id: unknown; userEmail: string }[]>();
  for (const doc of all) {
    if (typeof doc.userEmail !== "string") continue;
    const key = doc.userEmail.trim().toLowerCase();
    byNormalized.set(key, [...(byNormalized.get(key) ?? []), { _id: doc._id, userEmail: doc.userEmail }]);
  }

  const updates: { updateOne: { filter: object; update: object } }[] = [];
  const conflicts: string[][] = [];
  for (const [normalized, docs] of byNormalized) {
    if (docs.length > 1) {
      conflicts.push(docs.map((d) => d.userEmail));
      continue;
    }
    const [doc] = docs;
    if (doc!.userEmail !== normalized) {
      updates.push({
        updateOne: { filter: { _id: doc!._id }, update: { $set: { userEmail: normalized } } },
      });
    }
  }

  console.log(`Users checked: ${all.length}. Emails to lowercase: ${updates.length}.`);
  if (conflicts.length > 0) {
    console.log(`Accounts sharing an email apart from case (left unchanged): ${conflicts.length}`);
    for (const group of conflicts) console.log(`  ${group.join("  |  ")}`);
  }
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
