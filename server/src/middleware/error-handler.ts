import type { ErrorHandler } from "hono";
import { HTTPException } from "hono/http-exception";
import { isProduction } from "../config/env";
import { ValidationError } from "../lib/validation";

export const errorHandler: ErrorHandler = (err, c) => {
  // Bad input from the client: a 400 with a message the app can show.
  if (err instanceof ValidationError) {
    return c.json({ success: false, message: err.message }, 400);
  }
  // Raw `await c.req.json()` calls throw this on malformed JSON.
  if (err instanceof SyntaxError) {
    return c.json({ success: false, message: "Request body must be valid JSON" }, 400);
  }
  if (err instanceof HTTPException) {
    return c.json({ success: false, message: err.message || "Request failed" }, err.status);
  }
  console.error(`Unhandled error on ${c.req.method} ${c.req.path}:`, err);
  return c.json(
    {
      success: false,
      message: isProduction ? "Internal server error" : err.message,
    },
    500
  );
};
