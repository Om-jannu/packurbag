import mongoose, { Schema, Document, Types } from "mongoose";

// A request is deleted 90 days after it was settled (confirmed, cancelled or
// declined), or 90 days after it was created while it is still open. The
// routes move expiresAt when the status changes; MongoDB's TTL monitor then
// removes the document.
export const SPLIT_REQUEST_RETENTION_MS = 90 * 24 * 60 * 60 * 1000;

export const SPLIT_REQUEST_STATUSES = [
  "pending",
  "paid_claimed",
  "confirmed",
  "cancelled",
  "declined",
  "expired",
] as const;
export type SplitRequestStatus = (typeof SPLIT_REQUEST_STATUSES)[number];

export const SPLIT_REQUEST_ACTORS = ["requester", "payer", "system"] as const;
export type SplitRequestActor = (typeof SPLIT_REQUEST_ACTORS)[number];

export interface SplitRequestEvent {
  status: SplitRequestStatus;
  by: SplitRequestActor;
  at: Date;
}

export interface SplitRequestDocument extends Document {
  requesterId: Types.ObjectId;
  payerId: Types.ObjectId;
  conversationId: string;
  messageId?: Types.ObjectId;
  /** Amount in minor units (paise for INR). */
  amountMinor: number;
  currency: string;
  note: string;
  tripTitle: string;
  /** Only set when the requester chose to include it. Never copied into the
   * chat message, and only returned to the two people involved. */
  requesterUpiId?: string;
  clientRequestId?: string;
  status: SplitRequestStatus;
  events: SplitRequestEvent[];
  expiresAt: Date;
  createdAt: Date;
  updatedAt: Date;
}

const eventSchema = new Schema<SplitRequestEvent>(
  {
    status: { type: String, enum: SPLIT_REQUEST_STATUSES, required: true },
    by: { type: String, enum: SPLIT_REQUEST_ACTORS, required: true },
    at: { type: Date, required: true },
  },
  { _id: false }
);

const splitRequestSchema = new Schema<SplitRequestDocument>(
  {
    requesterId: { type: mongoose.Schema.Types.ObjectId, required: true },
    payerId: { type: mongoose.Schema.Types.ObjectId, required: true },
    conversationId: { type: String, required: true },
    messageId: { type: mongoose.Schema.Types.ObjectId },
    amountMinor: {
      type: Number,
      required: true,
      validate: { validator: Number.isInteger, message: "amountMinor must be a whole number" },
    },
    currency: { type: String, required: true, match: /^[A-Z]{3}$/ },
    note: { type: String, default: "", maxlength: 100 },
    tripTitle: { type: String, default: "", maxlength: 80 },
    requesterUpiId: { type: String, maxlength: 128 },
    clientRequestId: { type: String, maxlength: 64 },
    status: { type: String, enum: SPLIT_REQUEST_STATUSES, default: "pending" },
    // Append-only: the routes only ever $push to it.
    events: {
      type: [eventSchema],
      default: [],
      validate: { validator: (v: unknown[]) => v.length <= 10, message: "Too many events" },
    },
    expiresAt: { type: Date, required: true },
  },
  { timestamps: true }
);

splitRequestSchema.index({ payerId: 1, status: 1, updatedAt: -1 });
splitRequestSchema.index({ requesterId: 1, status: 1, updatedAt: -1 });
splitRequestSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });
// A retried create with the same clientRequestId never makes a second request.
splitRequestSchema.index(
  { requesterId: 1, clientRequestId: 1 },
  { unique: true, partialFilterExpression: { clientRequestId: { $type: "string" } } }
);

const SplitRequest = mongoose.model<SplitRequestDocument>("SplitRequest", splitRequestSchema);
export default SplitRequest;
