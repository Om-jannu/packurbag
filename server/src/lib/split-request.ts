import mongoose from "mongoose";
import {
  SPLIT_REQUEST_STATUSES,
  type SplitRequestActor,
  type SplitRequestDocument,
  type SplitRequestStatus,
} from "../models/splitRequestSchema";
import { currencyCode, requiredInteger, requiredObjectId, ValidationError } from "./validation";

export const MAX_AMOUNT_MINOR = 100_000_000; // 1,000,000.00
export const MAX_NOTE_LENGTH = 100;
export const MAX_TRIP_TITLE_LENGTH = 80;
export const MAX_OPEN_PER_PAIR = 5;
export const MAX_OPEN_SENT_PER_USER = 30;
export const MAX_OPEN_RECEIVED_PER_USER = 50;

const UPI_ID_PATTERN = /^[A-Za-z0-9._-]{2,64}@[A-Za-z][A-Za-z0-9.]{1,63}$/;
const CLIENT_REQUEST_ID_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;

export const OPEN_STATUSES: readonly SplitRequestStatus[] = ["pending", "paid_claimed"];
export const CLOSED_STATUSES: readonly SplitRequestStatus[] = [
  "confirmed",
  "cancelled",
  "declined",
  "expired",
];

type Body = Record<string, unknown>;

export interface CreateSplitRequestInput {
  payerId: string;
  amountMinor: number;
  currency: string;
  note: string;
  tripTitle: string;
  requesterUpiId?: string;
  clientRequestId?: string;
}

/** Plain text only: control characters become spaces and whitespace is
 * collapsed. The app never renders these as links. */
function cleanText(body: Body, key: string, label: string, max: number): string {
  const value = body[key];
  if (value === undefined || value === null) return "";
  if (typeof value !== "string") throw new ValidationError(`${label} must be text`);
  // Bound the work before cleaning; the body limit is 256 KB anyway.
  if (value.length > max * 10) throw new ValidationError(`${label} must be ${max} characters or fewer`);
  const cleaned = value
    // eslint-disable-next-line no-control-regex
    .replace(/[\u0000-\u001F\u007F-\u009F\u2028\u2029]/g, " ")
    // Invisible and right-to-left override characters can make text look like
    // something it isn't.
    .replace(/[\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF]/g, "")
    .replace(/\s+/g, " ")
    .trim();
  if (cleaned.length > max) throw new ValidationError(`${label} must be ${max} characters or fewer`);
  return cleaned;
}

/** Rebuilds the request from known fields only; anything else is dropped. */
export function parseCreateSplitRequest(body: Body, callerId: string): CreateSplitRequestInput {
  const payerId = requiredObjectId(body, "payerId", "Traveler");
  if (payerId === callerId) throw new ValidationError("You can't send a request to yourself");
  const amountMinor = requiredInteger(body, "amountMinor", "Amount", 1, MAX_AMOUNT_MINOR);
  const currency = currencyCode(body, "currency");
  const note = cleanText(body, "note", "Note", MAX_NOTE_LENGTH);
  const tripTitle = cleanText(body, "tripTitle", "Trip title", MAX_TRIP_TITLE_LENGTH);

  let requesterUpiId: string | undefined;
  const upi = body.requesterUpiId;
  if (upi !== undefined && upi !== null) {
    if (typeof upi !== "string" || !UPI_ID_PATTERN.test(upi.trim())) {
      throw new ValidationError("UPI ID must look like name@bank");
    }
    if (currency !== "INR") {
      throw new ValidationError("A UPI ID can only be included for INR requests");
    }
    requesterUpiId = upi.trim();
  }

  let clientRequestId: string | undefined;
  const client = body.clientRequestId;
  if (client !== undefined && client !== null) {
    if (typeof client !== "string" || !CLIENT_REQUEST_ID_PATTERN.test(client)) {
      throw new ValidationError("Invalid request id");
    }
    clientRequestId = client;
  }
  return {
    payerId,
    amountMinor,
    currency,
    note,
    tripTitle,
    ...(requesterUpiId && { requesterUpiId }),
    ...(clientRequestId && { clientRequestId }),
  };
}

export type TransitionAction = "paid" | "decline" | "cancel" | "confirm";

export interface TransitionRule {
  /** Who may do it. */
  actor: Exclude<SplitRequestActor, "system">;
  from: readonly SplitRequestStatus[];
  to: SplitRequestStatus;
}

/** Who may move a request where. Everything not listed is refused. Only the
 * requester (the payee) can confirm that the money arrived. */
export const TRANSITIONS: Record<TransitionAction, TransitionRule> = {
  paid: { actor: "payer", from: ["pending"], to: "paid_claimed" },
  decline: { actor: "payer", from: ["pending"], to: "declined" },
  cancel: { actor: "requester", from: ["pending", "paid_claimed"], to: "cancelled" },
  confirm: { actor: "requester", from: ["paid_claimed"], to: "confirmed" },
};

export function parseTransitionAction(body: Body): TransitionAction {
  const action = body.action;
  if (typeof action !== "string" || !Object.prototype.hasOwnProperty.call(TRANSITIONS, action)) {
    throw new ValidationError("action must be paid, decline, cancel or confirm");
  }
  return action as TransitionAction;
}

export function isOpenStatus(status: SplitRequestStatus): boolean {
  return OPEN_STATUSES.includes(status);
}

/** An open request past its expiry reads as expired until MongoDB's TTL
 * monitor removes it. */
export function effectiveStatus(
  doc: Pick<SplitRequestDocument, "status" | "expiresAt">,
  now: Date
): SplitRequestStatus {
  if (isOpenStatus(doc.status) && doc.expiresAt.getTime() <= now.getTime()) return "expired";
  return doc.status;
}

export function formatAmount(amountMinor: number): string {
  return (amountMinor / 100).toLocaleString("en-US", {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  });
}

/** What apps without split request cards show in the chat. */
export function fallbackText(
  requesterName: string,
  amountMinor: number,
  currency: string,
  note: string
): string {
  const name = requesterName.slice(0, 50);
  const about = note ? ` (${note})` : "";
  return `${name} asked you for ${currency} ${formatAmount(amountMinor)}${about}. Open Packurbag 1.6.0 to pay or decline.`;
}

export interface SerializedSplitRequest {
  id: string;
  requesterId: string;
  payerId: string;
  requesterName: string;
  payerName: string;
  amountMinor: number;
  currency: string;
  note: string;
  tripTitle: string;
  requesterUpiId?: string;
  status: SplitRequestStatus;
  events: { status: SplitRequestStatus; by: SplitRequestActor; at: string }[];
  createdAt: string;
  updatedAt: string;
  expiresAt: string;
}

/** Only the two people in the request ever get it, so the UPI id (when the
 * requester included one) is returned as is. */
export function serializeSplitRequest(
  doc: SplitRequestDocument,
  names: Map<string, string>,
  now: Date
): SerializedSplitRequest {
  const requesterId = String(doc.requesterId);
  const payerId = String(doc.payerId);
  return {
    id: String(doc._id),
    requesterId,
    payerId,
    requesterName: names.get(requesterId) ?? "Traveler",
    payerName: names.get(payerId) ?? "Traveler",
    amountMinor: doc.amountMinor,
    currency: doc.currency,
    note: doc.note ?? "",
    tripTitle: doc.tripTitle ?? "",
    ...(doc.requesterUpiId && { requesterUpiId: doc.requesterUpiId }),
    status: effectiveStatus(doc, now),
    events: (doc.events ?? []).map((e) => ({ status: e.status, by: e.by, at: e.at.toISOString() })),
    createdAt: doc.createdAt.toISOString(),
    updatedAt: doc.updatedAt.toISOString(),
    expiresAt: doc.expiresAt.toISOString(),
  };
}

/** The Mongo filter for a `status` query value: `open`, `closed` or a comma
 * list of statuses. Lazily expired requests count as `expired`. */
export function statusFilter(raw: string, now: Date): Record<string, unknown> {
  const parts = raw
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
  if (parts.length === 0 || parts.length > SPLIT_REQUEST_STATUSES.length + 2) {
    throw new ValidationError("Invalid status filter");
  }
  const wanted = new Set<SplitRequestStatus>();
  for (const part of parts) {
    if (part === "open") OPEN_STATUSES.forEach((s) => wanted.add(s));
    else if (part === "closed") CLOSED_STATUSES.forEach((s) => wanted.add(s));
    else if ((SPLIT_REQUEST_STATUSES as readonly string[]).includes(part)) {
      wanted.add(part as SplitRequestStatus);
    } else throw new ValidationError("Invalid status filter");
  }
  const clauses: Record<string, unknown>[] = [];
  const liveOpen = [...wanted].filter(isOpenStatus);
  if (liveOpen.length) clauses.push({ status: { $in: liveOpen }, expiresAt: { $gt: now } });
  const settled = [...wanted].filter((s) => !isOpenStatus(s));
  if (settled.length) clauses.push({ status: { $in: settled } });
  if (wanted.has("expired")) {
    clauses.push({ status: { $in: [...OPEN_STATUSES] }, expiresAt: { $lte: now } });
  }
  return { $or: clauses };
}

export function isObjectIdString(value: unknown): value is string {
  return typeof value === "string" && mongoose.isValidObjectId(value);
}
