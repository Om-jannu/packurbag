import { Hono } from "hono";
import { readJson, ValidationError } from "../lib/validation";
import { parseItineraryPayload } from "../lib/itinerary-share";
import { conversationIdFor } from "../lib/conversations";
import mongoose from "mongoose";
import Message from "../models/messageSchema";
import { checkCanContact } from "../lib/contact-rules";
import { requireAuth } from "../middleware/auth";
import { rateLimit } from "../middleware/rate-limit";
import type { AppEnv } from "../types/hono";
import type { SendMessageBody } from "../types/requests";

export const messagesRoutes = new Hono<AppEnv>();
messagesRoutes.use("*", requireAuth);

const MAX_TEXT_LENGTH = 1000;
const DEFAULT_PAGE_SIZE = 100;
const MAX_PAGE_SIZE = 200;

// Returns the latest messages, oldest first. The chat screen polls this every
// 4 to 60 seconds (at most about 15 a minute), so the limit is 30 per minute
// per user; responses are also capped in size.
// Older history is available with ?before=<ISO date of the oldest message>.
// The 1.2 app polls with ?after=<ISO date of the newest message it has>, which
// returns only newer messages and is usually an empty list, so a quiet chat
// costs almost nothing. Without ?after the response is the same as before, so
// older app versions keep working. The {conversationId, createdAt} index
// serves both directions.
messagesRoutes.get("/:otherUserId", rateLimit({ limit: 30, windowMs: 60 * 1000 }), async (c) => {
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
    const contact = await checkCanContact(senderId, receiverId);
    if (!contact.ok) {
      return c.json({ success: false, message: contact.message }, contact.status);
    }
    const conversationId = conversationIdFor(senderId, receiverId);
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
