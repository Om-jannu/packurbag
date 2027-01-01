import Message from "../models/messageSchema";
import User from "../models/userSchema";
import { conversationIdFor } from "./conversations";

export type ContactCheck = { ok: true } | { ok: false; status: 403 | 404; message: string };

/**
 * Whether [senderId] may start or continue a conversation with [receiverId].
 * Shared by chat messages and split requests so both follow the same block
 * and discoverability rules, with the same (non-revealing) texts.
 */
export async function checkCanContact(senderId: string, receiverId: string): Promise<ContactCheck> {
  const conversationId = conversationIdFor(senderId, receiverId);
  const [receiver, sender] = await Promise.all([
    User.findById(receiverId).select("isDiscoverable blockedUserIds"),
    User.findById(senderId).select("blockedUserIds"),
  ]);
  // The access token outlives a deleted account by up to 15 minutes; a
  // message sent then would never be removed with the account.
  if (!sender) return { ok: false, status: 404, message: "User not found" };
  if (!receiver) return { ok: false, status: 404, message: "That traveler no longer exists" };
  if (sender.blockedUserIds.some((id) => id.equals(receiverId))) {
    return {
      ok: false,
      status: 403,
      message: "You've blocked this traveler. Unblock them to send a message.",
    };
  }
  // Same text as for a traveler who has opted out below, so a blocked
  // sender can't tell that they've been blocked.
  if (receiver.blockedUserIds.some((id) => id.equals(senderId))) {
    return { ok: false, status: 403, message: "This traveler isn't accepting new messages" };
  }
  // New conversations can only be started with someone who has opted in
  // to being discovered. Once they've replied, the conversation can carry
  // on even if they later turn discoverability off.
  if (!receiver.isDiscoverable) {
    // Messages expire after a year, so a reply older than that no longer
    // counts and the conversation can't be reopened from it.
    const theyReplied = await Message.exists({ conversationId, senderId: receiverId });
    if (!theyReplied) {
      return { ok: false, status: 403, message: "This traveler isn't accepting new messages" };
    }
  }
  return { ok: true };
}
