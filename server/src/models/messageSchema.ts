import mongoose, { Schema, Document, Types } from "mongoose";

// Messages are deleted automatically one year after they were sent. That keeps
// the database under the free Atlas M0 cap of 512 MB and is what the privacy
// page promises. Messages copied into a report are separate copies and follow
// the report's own retention instead.
export const MESSAGE_RETENTION_SECONDS = 365 * 24 * 60 * 60;

export interface MessageDocument extends Document {
  conversationId: string;
  senderId: Types.ObjectId;
  receiverId: Types.ObjectId;
  text: string;
  // Absent on messages sent before 1.4.0; those are plain text.
  type?: "text" | "itinerary" | "split_request";
  payload?: unknown;
  createdAt: Date;
  // Only set on split request cards: they are removed with their request,
  // 90 days after it is settled, instead of after a year.
  expiresAt?: Date;
}

const messageSchema = new Schema<MessageDocument>({
  conversationId: {
    type: String,
    required: true,
    index: true,
  },
  senderId: {
    type: mongoose.Schema.Types.ObjectId,
    required: true,
  },
  receiverId: {
    type: mongoose.Schema.Types.ObjectId,
    required: true,
  },
  text: {
    type: String,
    required: true,
  },
  // Only set for structured messages. Plain messages store neither field, so
  // they look exactly like they always did.
  type: {
    type: String,
    enum: ["text", "itinerary", "split_request"],
  },
  payload: {
    type: Schema.Types.Mixed,
  },
  createdAt: {
    type: Date,
    default: Date.now,
  },
  expiresAt: {
    type: Date,
  },
});

// Serves "latest N messages in a conversation" without an in-memory sort.
messageSchema.index({ conversationId: 1, createdAt: -1 });

// MongoDB removes each message once it is MESSAGE_RETENTION_SECONDS old.
messageSchema.index({ createdAt: 1 }, { expireAfterSeconds: MESSAGE_RETENTION_SECONDS });

// Split request cards also carry expiresAt. Messages without the field are
// never removed by this index.
messageSchema.index({ expiresAt: 1 }, { expireAfterSeconds: 0 });

const Message = mongoose.model<MessageDocument>("Message", messageSchema);
export default Message;
