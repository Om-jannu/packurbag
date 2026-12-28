import { Hono } from "hono";
import { readJson, ValidationError } from "../lib/validation";
import { parseItineraryPayload } from "../lib/itinerary-share";
import { conversationIdFor } from "../lib/conversations";
import mongoose from "mongoose";
import Message from "../models/messageSchema";
import User from "../models/userSchema";
import { requireAuth } from "../middleware/auth";
import { rateLimit } from "../middleware/rate-limit";
import type { AppEnv } from "../types/hono";
import type { SendMessageBody } from "../types/requests";

export const messagesRoutes = new Hono<AppEnv>();
messagesRoutes.use("*", requireAuth);

const MAX_TEXT_LENGTH = 1000;
const DEFAULT_PAGE_SIZE = 100;
const MAX_PAGE_SIZE = 200;

// Returns the latest messages, oldest first. The chat screen polls this
// every few seconds, so it isn't rate limited; it is capped in size instead.
// Older history is available with ?before=<ISO date of the oldest message>.
// The 1.2 app polls with ?after=<ISO date of the newest message it has>, which
// returns only newer messages and is usually an empty list, so a quiet chat
// costs almost nothing. Without ?after the response is the same as before, so
// older app versions keep working. The {conversationId, createdAt} index
// serves both directions.
messagesRoutes.get("/:otherUserId", async (c) => {
  const otherUserId = c.req.param("otherUserId");
  if (!mongoose.isValidObjectId(otherUserId)) {
    return c.json({ success: false, message: "Invalid user id" }, 400);
  }
  const requestedLimit = Number(c.req.query("limit"));
  const limit =
    Number.isInteger(requestedLimit) && requestedLimit > 0
      ? Math.min(requestedLimit, MAX_PAGE_SIZE)
      : DEFAULT_PAGE_SIZE;
  const beforeParam = c.req.query("before");
  const before = beforeParam ? new Date(beforeParam) : null;
  if (before && Number.isNaN(before.getTime())) {
    return c.json({ success: false, message: "before must be an ISO date" }, 400);
  }
  const afterParam = c.req.query("after");
  const after = afterParam ? new Date(afterParam) : null;
  if (after && Number.isNaN(after.getTime())) {
    return c.json({ success: false, message: "after must be an ISO date" }, 400);
  }
  try {
    const conversationId = conversationIdFor(c.get("userId"), otherUserId);
    if (after) {
      // Oldest first from the cursor, so with a limit the app gets the next
      // messages in order and can poll again from the last one.
      const newer = await Message.find({
        conversationId,
        createdAt: { $gt: after, ...(before && { $lt: before }) },
      })
        .sort({ createdAt: 1 })
        .limit(limit);
      return c.json({ success: true, message: "Messages found", data: newer });
    }
    const filter = before
      ? { conversationId, createdAt: { $lt: before } }
      : { conversationId };
    const latestFirst = await Message.find(filter).sort({ createdAt: -1 }).limit(limit);
    return c.json({ success: true, message: "Messages found", data: latestFirst.reverse() });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error fetching messages" }, 500);
  }
});

// 60 messages per 10 minutes is plenty for a real conversation and stops one
// account from flooding another's inbox (or the database).
messagesRoutes.post("/", rateLimit({ limit: 60, windowMs: 10 * 60 * 1000 }), async (c) => {
  // senderId always comes from the authenticated token — never trust a
  // caller-supplied sender, or anyone could send messages as anyone else.
  const senderId = c.get("userId");
  const { receiverId, text, type, payload } = await readJson<Omit<SendMessageBody, "senderId">>(c);
  const trimmed = typeof text === "string" ? text.trim() : "";
  if (typeof receiverId !== "string" || !mongoose.isValidObjectId(receiverId) || !trimmed) {
    return c.json({ success: false, message: "receiverId and text are required" }, 400);
  }
  if (trimmed.length > MAX_TEXT_LENGTH) {
    return c.json(
      { success: false, message: `Messages must be ${MAX_TEXT_LENGTH} characters or fewer` },
      400
    );
  }
  if (receiverId === senderId) {
    return c.json({ success: false, message: "You can't message yourself" }, 400);
  }
  // Plain messages have no type or payload. An itinerary card carries a
  // validated payload next to its text, which is what older apps show.
  let itinerary: ReturnType<typeof parseItineraryPayload> | undefined;
  if (type === undefined || type === "text") {
    if (payload !== undefined) {
      throw new ValidationError("Text messages can't have a payload");
    }
  } else if (type === "itinerary") {
    itinerary = parseItineraryPayload(payload);
  } else {
    throw new ValidationError("Unknown message type");
  }
  try {
    const conversationId = conversationIdFor(senderId, receiverId);
    const [receiver, sender] = await Promise.all([
      User.findById(receiverId).select("isDiscoverable blockedUserIds"),
      User.findById(senderId).select("blockedUserIds"),
    ]);
    // The access token outlives a deleted account by up to 15 minutes; a
    // message sent then would never be removed with the account.
    if (!sender) {
      return c.json({ success: false, message: "User not found" }, 404);
    }
    if (!receiver) {
      return c.json({ success: false, message: "That traveler no longer exists" }, 404);
    }
    if (sender.blockedUserIds.some((id) => id.equals(receiverId))) {
      return c.json(
        { success: false, message: "You've blocked this traveler. Unblock them to send a message." },
        403
      );
    }
    // Same text as for a traveler who has opted out below, so a blocked
    // sender can't tell that they've been blocked.
    if (receiver.blockedUserIds.some((id) => id.equals(senderId))) {
      return c.json({ success: false, message: "This traveler isn't accepting new messages" }, 403);
    }
    // New conversations can only be started with someone who has opted in
    // to being discovered. Once they've replied, the conversation can carry
    // on even if they later turn discoverability off.
    if (!receiver.isDiscoverable) {
      // Messages expire after a year, so a reply older than that no longer
      // counts and the conversation can't be reopened from it.
      const theyReplied = await Message.exists({ conversationId, senderId: receiverId });
      if (!theyReplied) {
        return c.json(
          { success: false, message: "This traveler isn't accepting new messages" },
          403
        );
      }
    }
    const message = await Message.create({
      conversationId,
      senderId,
      receiverId,
      text: trimmed,
      ...(itinerary && { type: "itinerary", payload: itinerary }),
    });
    return c.json({ success: true, message: "Message sent", data: message }, 201);
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error sending message" }, 500);
  }
});
