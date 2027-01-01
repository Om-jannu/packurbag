import { Hono } from "hono";
import { readJson } from "../lib/validation";
import User from "../models/userSchema";
import Message from "../models/messageSchema";
import SplitRequest from "../models/splitRequestSchema";
import RefreshToken from "../models/refreshTokenSchema";
import Trip from "../models/tripSchema";
import Report, { REPORT_RETENTION_MS } from "../models/reportSchema";
import { requireAuth } from "../middleware/auth";
import { rateLimit } from "../middleware/rate-limit";
import { issueTokenPair, revokeAllSessions } from "../lib/sessions";
import { generateRecoveryCodes, passwordProblem, RECOVERY_CODE_COUNT } from "../lib/recovery-codes";
import type { AppEnv } from "../types/hono";
import type {
  ChangePasswordBody,
  DeleteAccountBody,
  GenerateRecoveryCodesBody,
} from "../types/requests";

export const accountRoutes = new Hono<AppEnv>();
accountRoutes.use("*", requireAuth);

// Both POST routes below check the current password. Limit guesses, in case
// someone has an unlocked phone or a stolen access token but not the password.
const passwordCheckLimit = rateLimit({ limit: 10, windowMs: 15 * 60 * 1000 });

accountRoutes.get("/recovery-codes", async (c) => {
  try {
    const user = await User.findById(c.get("userId")).select(
      "recoveryCodeHashes recoveryCodesGeneratedAt"
    );
    if (!user) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    return c.json({
      success: true,
      data: {
        remaining: user.recoveryCodeHashes.length,
        total: RECOVERY_CODE_COUNT,
        generatedAt: user.recoveryCodesGeneratedAt ?? null,
      },
    });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error loading recovery codes" }, 500);
  }
});

// Creates a new set of codes and invalidates any old ones. The plain codes
// are only ever returned here, once; the database keeps just their hashes.
// Requires the password so a stolen access token alone can't be turned into
// a permanent way back into the account.
accountRoutes.post("/recovery-codes", passwordCheckLimit, async (c) => {
  const { password } = await readJson<GenerateRecoveryCodesBody>(c);
  if (typeof password !== "string" || !password) {
    return c.json({ success: false, message: "Enter your password to continue" }, 400);
  }
  try {
    const user = await User.findById(c.get("userId"));
    if (!user) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (!(await user.comparePassword(password))) {
      return c.json({ success: false, message: "Incorrect password" }, 400);
    }
    const { codes, hashes } = generateRecoveryCodes();
    user.recoveryCodeHashes = hashes;
    user.recoveryCodesGeneratedAt = new Date();
    await user.save();
    return c.json({ success: true, data: { codes } });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error creating recovery codes" }, 500);
  }
});

// Changes the password and logs out every other device. This device gets a
// fresh session in the response so the user stays signed in here.
accountRoutes.post("/change-password", passwordCheckLimit, async (c) => {
  const { currentPassword, newPassword } = await readJson<ChangePasswordBody>(c);
  if (typeof currentPassword !== "string" || !currentPassword) {
    return c.json({ success: false, message: "Enter your current password" }, 400);
  }
  const problem = passwordProblem(newPassword);
  if (problem) {
    return c.json({ success: false, message: problem }, 400);
  }
  try {
    const user = await User.findById(c.get("userId"));
    if (!user) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (!(await user.comparePassword(currentPassword))) {
      return c.json({ success: false, message: "Current password is incorrect" }, 400);
    }
    user.password = newPassword as string; // hashed by the pre-save hook
    await user.save();
    await revokeAllSessions(user.id);
    const tokens = await issueTokenPair(user.id);
    return c.json({ success: true, message: "Password changed", ...tokens });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error changing password" }, 500);
  }
});

// Permanently deletes the account and everything stored with it: the user
// document (profile, location, recovery codes, block list), every trip
// document (with its itinerary, packing list and expenses), every refresh
// token, every message and split request the user sent or received, and the user's id in other
// people's block lists. Reports the user filed or that were filed about them
// are kept for 90 days with a copy of the username, then deleted
// automatically, so deleting an account can't erase a report before anyone
// has reviewed it. Requires the password, so an unlocked phone or a stolen access
// token alone can't wipe an account. App stores require in-app deletion.
accountRoutes.delete("/", passwordCheckLimit, async (c) => {
  const { password } = await readJson<DeleteAccountBody>(c);
  if (typeof password !== "string" || !password) {
    return c.json({ success: false, message: "Enter your password to delete your account" }, 400);
  }
  try {
    const user = await User.findById(c.get("userId"));
    if (!user) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (!(await user.comparePassword(password))) {
      return c.json({ success: false, message: "Incorrect password" }, 400);
    }
    const userId = user._id;
    // Messages, tokens and trips first: if a step fails partway, the user
    // still exists and can retry, rather than leaving data nobody can delete.
    // Removing messages from both sides means the other person's copy of
    // the conversation goes too. The only copies left are the messages saved
    // inside reports, which expire 90 days from now (below).
    await Message.deleteMany({ $or: [{ senderId: userId }, { receiverId: userId }] });
    // Split requests are removed from both sides too, like messages.
    await SplitRequest.deleteMany({ $or: [{ requesterId: userId }, { payerId: userId }] });
    await RefreshToken.deleteMany({ userId });
    await Trip.deleteMany({ userId });
    // $min keeps the earlier date when both people delete their accounts, so
    // a report is never kept longer than 90 days after either deletion.
    const reportsExpireAt = new Date(Date.now() + REPORT_RETENTION_MS);
    await Report.updateMany(
      { reportedUserId: userId },
      { $set: { reportedUsername: user.username }, $min: { expiresAt: reportsExpireAt } }
    );
    await Report.updateMany(
      { reporterId: userId },
      { $set: { reporterUsername: user.username }, $min: { expiresAt: reportsExpireAt } }
    );
    await User.updateMany({ blockedUserIds: userId }, { $pull: { blockedUserIds: userId } });
    await User.deleteOne({ _id: userId });
    return c.json({ success: true, message: "Your account has been deleted" });
  } catch (error) {
    console.error("Error deleting account:", error);
    return c.json({ success: false, message: "Couldn't delete your account. Please try again." }, 500);
  }
});
