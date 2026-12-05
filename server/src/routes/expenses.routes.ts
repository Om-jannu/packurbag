import { Hono } from "hono";
import { Types } from "mongoose";
import Trip from "../models/tripSchema";
import { requireAuth } from "../middleware/auth";
import { prepareTrips } from "../middleware/trips";
import { itemMissing, objectIdOrNull, positionalSet, tripFilter, tripNotFound } from "../lib/trips";
import type { AppEnv } from "../types/hono";
import { definedOnly, LIMITS, parseExpense, readJson } from "../lib/validation";
export const expensesRoutes = new Hono<AppEnv>();
expensesRoutes.use("*", requireAuth, prepareTrips);
// Request bodies are validated before each try block, so bad input becomes
// a 400 from the app's error handler rather than being caught as a 500.
// Every write is one atomic update on the trip document, so two edits at the
// same time can't overwrite each other.
const LABEL = "Expense";
expensesRoutes.get("/:tripId/expenses", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const trip = await Trip.findOne(filter).select("expenses").lean();
    if (!trip) return tripNotFound(c);
    return c.json({ success: true, message: "Expenses found", data: trip.expenses });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error fetching expenses" }, 500);
  }
});
expensesRoutes.post("/:tripId/expenses", async (c) => {
  const input = definedOnly(parseExpense(await readJson(c), false));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    // The id is made here so the new expense can be read back below; the
    // app keys receipt photos by it.
    const _id = new Types.ObjectId();
    // Only matches while the trip is under the limit, so the check and the
    // push can't race.
    const { matchedCount } = await Trip.updateOne(
      { ...filter, [`expenses.${LIMITS.expensesPerTrip - 1}`]: { $exists: false } },
      { $push: { expenses: { ...input, _id } } }
    );
    if (matchedCount === 0) {
      if (!(await Trip.exists(filter))) return tripNotFound(c);
      return c.json(
        { success: false, message: `A trip can have up to ${LIMITS.expensesPerTrip} expenses` },
        400
      );
    }
    const trip = await Trip.findOne(filter, { expenses: { $elemMatch: { _id } } }).lean();
    const created = trip?.expenses[0];
    return c.json({ success: true, message: "Expense added", data: created }, 201);
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error adding expense" }, 500);
  }
});
expensesRoutes.put("/:tripId/expenses/:expenseId", async (c) => {
  // Only known, validated fields are applied.
  const changes = definedOnly(parseExpense(await readJson(c), true));
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const expenseId = objectIdOrNull(c.req.param("expenseId"));
    if (!expenseId) return itemMissing(c, filter, LABEL);
    const itemFilter = { ...filter, "expenses._id": expenseId };
    const found =
      Object.keys(changes).length > 0
        ? (await Trip.updateOne(itemFilter, { $set: positionalSet("expenses", changes) })).matchedCount > 0
        : Boolean(await Trip.exists(itemFilter));
    if (!found) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Expense updated" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error updating expense" }, 500);
  }
});
expensesRoutes.delete("/:tripId/expenses/:expenseId", async (c) => {
  const filter = tripFilter(c);
  if (!filter) return tripNotFound(c);
  try {
    const expenseId = objectIdOrNull(c.req.param("expenseId"));
    if (!expenseId) return itemMissing(c, filter, LABEL);
    const { matchedCount } = await Trip.updateOne(
      { ...filter, "expenses._id": expenseId },
      { $pull: { expenses: { _id: expenseId } } }
    );
    if (matchedCount === 0) return itemMissing(c, filter, LABEL);
    return c.json({ success: true, message: "Expense deleted" });
  } catch (error) {
    console.error(error);
    return c.json({ success: false, message: "Error deleting expense" }, 500);
  }
});
