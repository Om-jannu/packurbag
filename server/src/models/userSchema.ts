import mongoose, { Schema, Document, Types } from "mongoose";
import bcrypt from "bcrypt";

export interface UserDocument extends Document {
  username: string;
  userEmail: string;
  password: string;
  location: {
    type: "Point";
    coordinates: [number, number];
  };
  locationUpdatedAt?: Date;
  isDiscoverable: boolean;
  /** SHA-256 hashes of the unused recovery codes. A code's hash is removed
   * when it's used, so the array length is the number of codes left. */
  recoveryCodeHashes: string[];
  recoveryCodesGeneratedAt?: Date;
  /** Travelers this user has blocked. Neither side sees the other in
   * Nearby, and the blocked traveler can't send this user messages. */
  blockedUserIds: Types.ObjectId[];
  comparePassword(candidatePassword: string): Promise<boolean>;
}

const userSchema = new Schema<UserDocument>({
  username: {
    type: String,
    required: true,
  },
  userEmail: {
    type: String,
    required: true,
    unique: true,
  },
  password: {
    type: String,
    required: true,
    minlength: 8,
  },
  // Trips live in their own collection now (models/tripSchema.ts). Older
  // user documents may still have an embedded `trips` array until
  // lib/move-trips.ts copies it over and removes it.
  location: {
    type: {
      type: String,
      enum: ["Point"],
      default: "Point",
    },
    coordinates: {
      type: [Number],
      default: [0, 0],
    },
  },
  locationUpdatedAt: {
    type: Date,
  },
  isDiscoverable: {
    type: Boolean,
    default: false,
  },
  recoveryCodeHashes: {
    type: [String],
    default: [],
  },
  recoveryCodesGeneratedAt: {
    type: Date,
  },
  blockedUserIds: {
    type: [Schema.Types.ObjectId],
    default: [],
  },
});

userSchema.index({ location: "2dsphere" });
// Lets account deletion find the deleted user in everyone else's block list
// without scanning every user.
userSchema.index({ blockedUserIds: 1 });

const SALT_ROUNDS = 12;

userSchema.pre("save", async function () {
  if (!this.isModified("password")) return;
  this.password = await bcrypt.hash(this.password, SALT_ROUNDS);
});

userSchema.methods.comparePassword = function (
  this: UserDocument,
  candidatePassword: string
) {
  return bcrypt.compare(candidatePassword, this.password);
};

const User = mongoose.model<UserDocument>("User", userSchema);
export default User;
