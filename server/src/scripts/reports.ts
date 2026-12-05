/**
 * Review tool for traveler reports sent from the chat screen. Reports are
 * only ever handled by hand: this lists them, and nothing happens to the
 * reported traveler unless you act on it yourself.
 *
 *   List open reports, oldest first (read-only):
 *     npm run reports
 *   Mark one as resolved once you've dealt with it:
 *     npm run reports -- --resolve <report id>
 *
 * Read-only unless --resolve is given. Uses MONGO_URL from server/.env (or
 * the environment), so make sure it points at the database you mean.
 */
import mongoose from "mongoose";
import { connectDB, disconnectDB } from "../config/db";

interface UserInfo {
  username: string;
  userEmail: string;
}

async function resolve(id: string | undefined) {
  if (!id || !mongoose.isValidObjectId(id)) {
    throw new Error(`"${id ?? ""}" is not a valid report id`);
  }
  const reports = mongoose.connection.collection("reports");
  const result = await reports.updateOne(
    { _id: new mongoose.Types.ObjectId(id) },
    { $set: { status: "resolved", resolvedAt: new Date() } }
  );
  if (result.matchedCount === 0) {
    throw new Error(`No report with id ${id}`);
  }
  console.log(`Report ${id} marked as resolved.`);
}

async function list() {
  const reports = mongoose.connection.collection("reports");
  const open = await reports.find({ status: "open" }).sort({ createdAt: 1 }).toArray();

  const userIds = new Set<string>();
  for (const report of open) {
    userIds.add(String(report.reporterId));
    userIds.add(String(report.reportedUserId));
    for (const m of report.messages ?? []) userIds.add(String(m.senderId));
  }
  const users = await mongoose.connection
    .collection("users")
    .find(
      { _id: { $in: [...userIds].map((id) => new mongoose.Types.ObjectId(id)) } },
      { projection: { username: 1, userEmail: 1 } }
    )
    .toArray();
  const byId = new Map<string, UserInfo>(
    users.map((u) => [String(u._id), { username: u.username, userEmail: u.userEmail }])
  );
  // A deleted account's username is only kept as the snapshot copied into
  // the report when the account was deleted.
  const deleted = (snapshot: unknown) => (snapshot ? `(deleted: ${snapshot})` : "(deleted)");
  const describe = (id: unknown, snapshot: unknown) => {
    const user = byId.get(String(id));
    return user ? `${user.username} <${user.userEmail}>` : deleted(snapshot);
  };

  const openCounts = new Map<string, number>();
  for (const report of open) {
    const key = String(report.reportedUserId);
    openCounts.set(key, (openCounts.get(key) ?? 0) + 1);
  }

  for (const report of open) {
    console.log("------------------------------------------------------------");
    console.log(`Report   ${report._id}`);
    console.log(`Date     ${new Date(report.createdAt).toISOString()}`);
    console.log(`Reason   ${report.reason}`);
    console.log(`Reporter ${describe(report.reporterId, report.reporterUsername)}`);
    console.log(
      `Reported ${describe(report.reportedUserId, report.reportedUsername)} ` +
        `(${openCounts.get(String(report.reportedUserId))} open report(s) about them)`
    );
    console.log(`Note     ${report.note ? report.note : "(none)"}`);
    if (report.expiresAt) {
      console.log(`Deletes  ${new Date(report.expiresAt).toISOString()} (account deleted)`);
    }
    const messages = report.messages ?? [];
    console.log(`Messages (${messages.length}, oldest first):`);
    for (const m of messages) {
      const snapshot =
        String(m.senderId) === String(report.reporterId)
          ? report.reporterUsername
          : String(m.senderId) === String(report.reportedUserId)
            ? report.reportedUsername
            : undefined;
      const name = byId.get(String(m.senderId))?.username ?? deleted(snapshot);
      console.log(`  [${new Date(m.createdAt).toISOString()}] ${name}: ${m.text}`);
    }
  }
  console.log(`${open.length} open report(s).`);
}

async function main() {
  const resolveAt = process.argv.indexOf("--resolve");
  await connectDB();
  if (resolveAt !== -1) {
    await resolve(process.argv[resolveAt + 1]);
  } else {
    await list();
  }
  await disconnectDB();
}

main().catch(async (error) => {
  console.error(error instanceof Error ? error.message : error);
  await disconnectDB().catch(() => {});
  process.exit(1);
});
