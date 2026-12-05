import mongoose, { Schema, Types } from "mongoose";
export interface ItineraryItem {
  text: string;
  date: Date;
  completed: boolean;
  priority: number;
  location: string;
  dateOfCreation?: Date;
}
export interface PackingItem {
  text: string;
  category: string;
  packed: boolean;
}
export interface Expense {
  title: string;
  amount: number;
  currency: string;
  category: string;
  date: Date;
}
export interface TripDocument {
  userId: Types.ObjectId;
  title: string;
  destination: string;
  startDate: Date;
  endDate: Date;
  coverColor: string;
  budgetAmount?: number | null;
  budgetCurrency: string;
  itinerary: Types.DocumentArray<ItineraryItem>;
  packingItems: Types.DocumentArray<PackingItem>;
  expenses: Types.DocumentArray<Expense>;
}
// Plain-object specs (not sub-Schemas), as they were inside the User schema,
// so every item still gets its own _id and the same defaults.
const itineraryItemSchema = {
  text: {
    type: String,
    required: true,
  },
  date: {
    type: Date,
    required: true,
  },
  completed: {
    type: Boolean,
    default: false,
  },
  priority: {
    type: Number,
    default: 0,
  },
  location: {
    type: String,
    default: "",
  },
  dateOfCreation: {
    type: Date,
  },
};
const packingItemSchema = {
  text: {
    type: String,
    required: true,
  },
  category: {
    type: String,
    default: "General",
  },
  packed: {
    type: Boolean,
    default: false,
  },
};
const expenseSchema = {
  title: {
    type: String,
    required: true,
  },
  amount: {
    type: Number,
    required: true,
  },
  currency: {
    type: String,
    default: "INR",
  },
  category: {
    type: String,
    default: "Other",
  },
  date: {
    type: Date,
    default: Date.now,
  },
};
// One document per trip. Trips used to be embedded in the user document;
// lib/move-trips.ts copies those old ones over, keeping their _ids.
const tripSchema = new Schema<TripDocument>(
  {
    userId: {
      type: Schema.Types.ObjectId,
      required: true,
      index: true,
    },
    title: {
      type: String,
      required: true,
    },
    destination: {
      type: String,
      required: true,
    },
    startDate: {
      type: Date,
      required: true,
    },
    endDate: {
      type: Date,
      required: true,
    },
    coverColor: {
      type: String,
      default: "FF6B4A",
    },
    budgetAmount: {
      type: Number,
    },
    budgetCurrency: {
      type: String,
      default: "INR",
    },
    itinerary: {
      type: [itineraryItemSchema],
      default: [],
    },
    packingItems: {
      type: [packingItemSchema],
      default: [],
    },
    expenses: {
      type: [expenseSchema],
      default: [],
    },
  },
  // Every write to a trip is a single atomic update ($push, $pull,
  // positional $set), never a load-then-save(), so there is no save() for a
  // version key to protect. Leaving it out also keeps the trip JSON the app
  // gets the same as before.
  { versionKey: false }
);
const Trip = mongoose.model<TripDocument>("Trip", tripSchema);
export default Trip;
