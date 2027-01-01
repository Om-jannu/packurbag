import { Hono } from "hono";
import mongoose from "mongoose";
import { readJson, ValidationError } from "../lib/validation";
import { checkCanContact } from "../lib/contact-rules";
import { conversationIdFor } from "../lib/conversations";
import {
  MAX_OPEN_PER_PAIR,
  MAX_OPEN_RECEIVED_PER_USER,
  MAX_OPEN_SENT_PER_USER,
  TRANSITIONS,
  effectiveStatus,
  fallbackText,
  isObjectIdString,
  parseCreateSplitRequest,
  parseTransitionAction,
  serializeSplitRequest,
  statusFilter,
} from "../lib/split-request";
import Message from "../models/messageSchema";
import SplitRequest, {
  SPLIT_REQUEST_RETENTION_MS,
  type SplitRequestDocument,
} from "../models/splitRequestSchema";
import User from "../models/userSchema";
import { requireAuth } from "../middleware/auth";
import { rateLimit } from "../middleware/rate-limit";
import type { AppEnv } from "../types/hono";

export const splitRequestsRoutes = new Hono<AppEnv>();
splitRequestsRoutes.use("*", requireAuth);

const DEFAULT_PAGE_SIZE = 50;
const MAX_PAGE_SIZE = 100;
const NOT_ACCEPTING = "This traveler isn't accepting new messages";

// One counter for both read routes, so the limit is per user, not per route.
const readLimit = rateLimit({ limit: 30, windowMs: 60 * 1000 });

async function namesFor(docs: SplitRequestDocument[]): Promise<Map<string, string>> {
  const ids = new Set<string>();
  for (const d of docs) {
    ids.add(String(d.requesterId));
    ids.add(String(d.payerId));
  }
  const users = await User.find({ _id: { $in: [...ids] } }).select("username");
  return new Map(users.map((u) => [String(u._id), u.username]));
}

const openNow = (now: Date): mongoose.QueryFilter<SplitRequestDocument> => ({ status: { $in: ["pending", "paid_claimed"] }, expiresAt: { $gt: now } });

// Creates the request and its chat card in one call. The card is a normal
// message with type "split_request"; POST /messages refuses that type so
// nobody can forge one. The requester's UPI id stays on the request only.
splitRequestsRoutes.post("/", rateLimit({ limit: 20, windowMs: 10 * 60 * 1000 }), async (c) => {
  const requesterId = c.get("userId");
  const input = parseCreateSplitRequest(await readJson(c), requesterId);
  try {
    const contact = await checkCanContact(requesterId, input.payerId);
    if (!contact.ok) {
      return c.json({ success: false, message: contact.message }, contact.status);
    }
    const now = new Date();

    if (input.clientRequestId) {
      const existing = await SplitRequest.findOne({ requesterId, clientRequestId: input.clientRequestId });
      if (existing) {
        const [names, message] = await Promise.all([
          namesFor([existing]),
          existing.messageId ? Message.findById(existing.messageId) : null,
        ]);
        return c.json({
          success: true,
          message: "Request already sent",
          data: { request: serializeSplitRequest(existing, names, now), message },
        });
      }
    }

    const [openWithPair, openSent, openReceived] = await Promise.all([
      SplitRequest.countDocuments({ requesterId, payerId: input.payerId, ...openNow(now) }),
      SplitRequest.countDocuments({ requesterId, ...openNow(now) }),
      SplitRequest.countDocuments({ payerId: input.payerId, ...openNow(now) }),
    ]);
    if (openWithPair >= MAX_OPEN_PER_PAIR) {
      return c.json(
        { success: false, message: `You already have ${MAX_OPEN_PER_PAIR} open requests with this traveler.` },
        409
      );
    }
    if (openSent >= MAX_OPEN_SENT_PER_USER) {
      return c.json(
        { success: false, message: `You already have ${MAX_OPEN_SENT_PER_USER} open requests. Wait for some to be settled or cancel them.` },
        409
      );
    }
    // Non-revealing, like a traveler who isn't accepting messages.
    if (openReceived >= MAX_OPEN_RECEIVED_PER_USER) {
      return c.json({ success: false, message: NOT_ACCEPTING }, 403);
    }

    const requester = await User.findById(requesterId).select("username");
    const expiresAt = new Date(now.getTime() + SPLIT_REQUEST_RETENTION_MS);
    const conversationId = conversationIdFor(requesterId, input.payerId);
    let request: SplitRequestDocument;
    try {
      request = await SplitRequest.create({
        requesterId,
        payerId: input.payerId,
        conversationId,
        amountMinor: input.amountMinor,
        currency: input.currency,
        note: input.note,
        tripTitle: input.tripTitle,
        ...(input.requesterUpiId && { requesterUpiId: input.requesterUpiId }),
        ...(input.clientRequestId && { clientRequestId: input.clientRequestId }),
        status: "pending",
        events: [{ status: "pending", by: "requester", at: now }],
        expiresAt,
      });
    } catch (error) {
      // A parallel retry with the same clientRequestId won the insert.
      if ((error as { code?: number }).code === 11000 && input.clientRequestId) {
        const existing = await SplitRequest.findOne({ requesterId, clientRequestId: input.clientRequestId });
        if (existing) {
          const [names, message] = await Promise.all([
            namesFor([existing]),
            existing.messageId ? Message.findById(existing.messageId) : null,
          ]);
          return c.json({
            success: true,
            message: "Request already sent",
            data: { request: serializeSplitRequest(existing, names, now), message },
          });
        }
      }
      throw error;
    }

    let message;
    try {
      message = await Message.create({
        conversationId,
        senderId: requesterId,
        receiverId: input.payerId,
        text: fallbackText(requester?.username ?? "Someone", input.amountMinor, input.currency, input.note),
        type: "split_request",
        payload: {
          v: 1,
          requestId: String(request._id),
          amountMinor: input.amountMinor,
          currency: input.currency,
          ...(input.note && { note: input.note }),
          ...(input.tripTitle && { tripTitle: input.tripTitle }),
        },
        expiresAt,
      });
      request.messageId = message._id as mongoose.Types.ObjectId;
      await request.save();
    } catch (error) {
      await SplitRequest.deleteOne({ _id: request._id });
      if (message) await Message.deleteOne({ _id: message._id });
      throw error;
    }

    const names = await namesFor([request]);
    return c.json(
      {
        success: true,
        message: "Request sent",
        data: { request: serializeSplitRequest(request, names, now), message },
      },
      201
    );
  } catch {
    // Not logged with details: the request holds user content.
    console.error("Error creating split request");
    return c.json({ success: false, message: "Error sending the request" }, 500);
  }
});

splitRequestsRoutes.post("/:id/transition", rateLimit({ limit: 60, windowMs: 10 * 60 * 1000 }), async (c) => {
  const userId = c.get("userId");
  const id = c.req.param("id");
  if (!mongoose.isValidObjectId(id)) throw new ValidationError("Invalid request id");
  const action = parseTransitionAction(await readJson(c));
  const rule = TRANSITIONS[action];
  try {
    const doc = await SplitRequest.findById(id);
    if (!doc || (!doc.requesterId.equals(userId) && !doc.payerId.equals(userId))) {
      return c.json({ success: false, message: "Request not found" }, 404);
    }
    const role = doc.requesterId.equals(userId) ? "requester" : "payer";
    const otherId = role === "requester" ? doc.payerId : doc.requesterId;

    // Same rules as chat: once either side has blocked the other, nothing
    // moves. The text doesn't say who blocked whom.
    const [me, other] = await Promise.all([
      User.findById(userId).select("blockedUserIds"),
      User.findById(otherId).select("blockedUserIds"),
    ]);
    const blocked =
      !me ||
      !other ||
      me.blockedUserIds.some((b) => b.equals(otherId)) ||
      other.blockedUserIds.some((b) => b.equals(userId));
    if (blocked) {
      return c.json({ success: false, message: "This request can't be changed right now." }, 403);
    }

    if (role !== rule.actor) {
      const who = rule.actor === "requester" ? "the person who asked" : "the person asked";
      return c.json({ success: false, message: `Only ${who} can do that.` }, 403);
    }

    const now = new Date();
    const names = await namesFor([doc]);
    // Repeating the action that produced the current status is a safe retry.
    if (effectiveStatus(doc, now) === rule.to) {
      return c.json({ success: true, message: "Request updated", data: serializeSplitRequest(doc, names, now) });
    }

    const settled = rule.to === "confirmed" || rule.to === "cancelled" || rule.to === "declined";
    const expiresAt = new Date(now.getTime() + SPLIT_REQUEST_RETENTION_MS);
    const updated = await SplitRequest.findOneAndUpdate(
      { _id: doc._id, status: { $in: [...rule.from] }, expiresAt: { $gt: now } },
      {
        $set: { status: rule.to, ...(settled && { expiresAt }) },
        $push: { events: { status: rule.to, by: role, at: now } },
      },
      { returnDocument: "after" }
    );
    if (!updated) {
      return c.json({ success: false, message: "This request has already changed." }, 409);
    }
    if (settled && updated.messageId) {
      await Message.updateOne({ _id: updated.messageId }, { $set: { expiresAt } });
    }
    return c.json({ success: true, message: "Request updated", data: serializeSplitRequest(updated, names, now) });
  } catch {
    console.error("Error changing split request");
    return c.json({ success: false, message: "Error updating the request" }, 500);
  }
});

splitRequestsRoutes.get("/", readLimit, async (c) => {
  const userId = c.get("userId");
  const now = new Date();
  const box = c.req.query("box");
  if (box !== undefined && box !== "sent" && box !== "received") {
    throw new ValidationError("box must be sent or received");
  }
  const withUser = c.req.query("withUser");
  if (withUser !== undefined && !isObjectIdString(withUser)) throw new ValidationError("Invalid withUser");
  const updatedAfterParam = c.req.query("updatedAfter");
  const updatedAfter = updatedAfterParam ? new Date(updatedAfterParam) : null;
  if (updatedAfter && Number.isNaN(updatedAfter.getTime())) {
    throw new ValidationError("updatedAfter must be an ISO date");
  }
  const statusParam = c.req.query("status");
  const requestedLimit = Number(c.req.query("limit"));
  const limit =
    Number.isInteger(requestedLimit) && requestedLimit > 0
      ? Math.min(requestedLimit, MAX_PAGE_SIZE)
      : DEFAULT_PAGE_SIZE;

  const clauses: Record<string, unknown>[] = [];
  if (box === "sent") clauses.push({ requesterId: userId, ...(withUser && { payerId: withUser }) });
  else if (box === "received") clauses.push({ payerId: userId, ...(withUser && { requesterId: withUser }) });
  else if (withUser) {
    clauses.push({
      $or: [
        { requesterId: userId, payerId: withUser },
        { requesterId: withUser, payerId: userId },
      ],
    });
  } else {
    clauses.push({ $or: [{ requesterId: userId }, { payerId: userId }] });
  }
  if (statusParam) clauses.push(statusFilter(statusParam, now));
  if (updatedAfter) clauses.push({ updatedAt: { $gte: updatedAfter } });

  try {
    const docs = await SplitRequest.find({ $and: clauses }).sort({ updatedAt: -1 }).limit(limit);
    const names = await namesFor(docs);
    return c.json({
      success: true,
      message: "Requests found",
      data: docs.map((d) => serializeSplitRequest(d, names, now)),
    });
  } catch {
    console.error("Error fetching split requests");
    return c.json({ success: false, message: "Error fetching requests" }, 500);
  }
});

splitRequestsRoutes.get("/:id", readLimit, async (c) => {
  const userId = c.get("userId");
  const id = c.req.param("id");
  if (!mongoose.isValidObjectId(id)) throw new ValidationError("Invalid request id");
  try {
    const doc = await SplitRequest.findById(id);
    if (!doc || (!doc.requesterId.equals(userId) && !doc.payerId.equals(userId))) {
      return c.json({ success: false, message: "Request not found" }, 404);
    }
    const names = await namesFor([doc]);
    return c.json({ success: true, message: "Request found", data: serializeSplitRequest(doc, names, new Date()) });
  } catch {
    console.error("Error fetching split request");
    return c.json({ success: false, message: "Error fetching request" }, 500);
  }
});
