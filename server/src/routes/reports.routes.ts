import { Hono } from "hono";
import { parseReport, readJson, ValidationError } from "../lib/validation";
import { conversationIdFor } from "../lib/conversations";
import Message from "../models/messageSchema";
import Report from "../models/reportSchema";
import User from "../models/userSchema";
import { requireAuth } from "../middleware/auth";
import { rateLimit } from "../middleware/rate-limit";
import type { AppEnv } from "../types/hono";

export const reportsRoutes = new Hono<AppEnv>();
reportsRoutes.use("*", requireAuth);

// How many of the latest messages between the two travelers a report keeps.
const SNAPSHOT_SIZE = 20;

// Reports are reviewed by hand by the maintainer (`npm run reports`, or in
// Atlas). Nothing happens to the reported traveler automatically, so the
// daily cap only stops one account from flooding the review queue.
reportsRoutes.post("/", rateLimit({ limit: 10, windowMs: 24 * 60 * 60 * 1000 }), async (c) => {
  const reporterId = c.get("userId");
  const { reportedUserId, reason, note } = parseReport(await readJson(c));
  if (reportedUserId === reporterId) {
    throw new ValidationError("You can't report yourself");
  }
  try {
    // The access token outlives a deleted account by up to 15 minutes; a
    // report filed then would never be removed with the account.
    if (!(await User.exists({ _id: reporterId }))) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (!(await User.exists({ _id: reportedUserId }))) {
      return c.json({ success: false, message: "That traveler no longer exists" }, 404);
    }
    // A copy of the conversation, so the reviewer can see what happened
    // even if the messages are deleted later.
    const latestFirst = await Message.find({
      conversationId: conversationIdFor(reporterId, reportedUserId),
    })
      .sort({ createdAt: -1 })
      .limit(SNAPSHOT_SIZE)
      .select("senderId text createdAt")
      .lean();
    await Report.create({
      reporterId,
      reportedUserId,
      reason,
      note,
      messages: latestFirst.reverse().map((m) => ({
        senderId: m.senderId,
        text: m.text,
        createdAt: m.createdAt,
      })),
    });
    return c.json({ success: true, message: "Report sent. Thanks for letting us know." }, 201);
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error sending report" }, 500);
  }
});
