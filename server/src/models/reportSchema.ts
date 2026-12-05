import mongoose, { Schema, Types } from "mongoose";

export const REPORT_REASONS = ["spam", "harassment", "inappropriate", "scam", "other"] as const;
export type ReportReason = (typeof REPORT_REASONS)[number];

// How long a report is kept after the reporter or the reported traveler
// deletes their account.
export const REPORT_RETENTION_MS = 90 * 24 * 60 * 60 * 1000;

export interface ReportedMessage {
  senderId: Types.ObjectId;
  text: string;
  createdAt: Date;
}

/** A traveler's report about another traveler from the chat screen. Reports
 * are reviewed by hand (`npm run reports`, or in Atlas); nothing happens to
 * the reported user automatically. When either person deletes their account,
 * the report keeps a copy of their username and is deleted automatically 90
 * days later, so deleting an account can't erase a report before review. */
export interface ReportDocument {
  _id: Types.ObjectId;
  reporterId: Types.ObjectId;
  reportedUserId: Types.ObjectId;
  reason: ReportReason;
  note: string;
  /** The last messages between the two when the report was sent, oldest
   * first, so a reviewer can see what happened even if they're deleted. */
  messages: ReportedMessage[];
  status: "open" | "resolved";
  createdAt: Date;
  resolvedAt?: Date;
  /** Usernames copied in when that person deletes their account. */
  reporterUsername?: string;
  reportedUsername?: string;
  /** Set when either person deletes their account; unset otherwise. */
  expiresAt?: Date;
}

const reportSchema = new Schema<ReportDocument>({
  reporterId: {
    type: Schema.Types.ObjectId,
    required: true,
    index: true,
  },
  reportedUserId: {
    type: Schema.Types.ObjectId,
    required: true,
    index: true,
  },
  reason: {
    type: String,
    enum: REPORT_REASONS,
    required: true,
  },
  note: {
    type: String,
    default: "",
  },
  messages: {
    type: [
      new Schema<ReportedMessage>(
        {
          senderId: Schema.Types.ObjectId,
          text: String,
          createdAt: Date,
        },
        { _id: false }
      ),
    ],
    default: [],
  },
  status: {
    type: String,
    enum: ["open", "resolved"],
    default: "open",
  },
  createdAt: {
    type: Date,
    default: Date.now,
  },
  resolvedAt: {
    type: Date,
  },
  reporterUsername: {
    type: String,
  },
  reportedUsername: {
    type: String,
  },
  // No default on purpose: $min sets a missing field, but a null default
  // sorts below every date, so $min would never replace it.
  expiresAt: {
    type: Date,
  },
});

// Serves the review script's "open reports, oldest first".
reportSchema.index({ status: 1, createdAt: 1 });

// MongoDB deletes a report once expiresAt has passed. Reports without
// expiresAt (both people still have accounts) are never touched.
reportSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

const Report = mongoose.model<ReportDocument>("Report", reportSchema);

export default Report;
