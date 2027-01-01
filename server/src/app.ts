import { Hono } from "hono";
import { bodyLimit } from "hono/body-limit";
import { compress } from "hono/compress";
import { cors } from "hono/cors";
import { logger } from "hono/logger";
import { errorHandler } from "./middleware/error-handler";
import { withoutQueryString } from "./lib/log";
import { healthRoutes } from "./routes/health.routes";
import { authRoutes } from "./routes/auth.routes";
import { tripsRoutes } from "./routes/trips.routes";
import { itineraryRoutes } from "./routes/itinerary.routes";
import { packingRoutes } from "./routes/packing.routes";
import { expensesRoutes } from "./routes/expenses.routes";
import { currencyRoutes } from "./routes/currency.routes";
import { weatherRoutes } from "./routes/weather.routes";
import { usersRoutes } from "./routes/users.routes";
import { travelersRoutes } from "./routes/travelers.routes";
import { messagesRoutes } from "./routes/messages.routes";
import { aiRoutes } from "./routes/ai.routes";
import { translateRoutes } from "./routes/translate.routes";
import { accountRoutes } from "./routes/account.routes";
import { reportsRoutes } from "./routes/reports.routes";
import { splitRequestsRoutes } from "./routes/split-requests.routes";
import { appConfigRoutes } from "./routes/app-config.routes";

export function createApp() {
  const app = new Hono();

  app.use("*", logger((message, ...rest) => console.log(withoutQueryString(message), ...rest)));
  // The primary client is a native mobile app, which has no fixed origin to
  // allowlist (and doesn't send/enforce CORS the way a browser does) — auth
  // is handled entirely by the Bearer token, not by origin, so there's
  // nothing meaningful an origin restriction would protect here.
  app.use("*", cors({ origin: "*" }));
  // gzip for clients that ask for it (the app's HTTP stack does, and decodes
  // it transparently). GET /trips returns every trip with its itinerary,
  // packing list and expenses in one JSON body, so this is the largest saving
  // on mobile data. Clients that don't send Accept-Encoding get the same
  // bytes as before.
  app.use("*", compress());
  // The largest real request is an AI chat (a 4,000-character message plus
  // up to 20 history entries), well under this. Anything bigger is refused
  // before it's read into memory.
  app.use(
    "*",
    bodyLimit({
      maxSize: 256 * 1024,
      onError: (c) => c.json({ success: false, message: "Request is too large" }, 413),
    })
  );

  app.get("/", async (c) => {
    return c.json({ success: true, message: "server running" });
  });

  // Hit by an external cron/uptime service to stop Render's free tier from
  // spinning the instance down after 15 minutes of inactivity. Deliberately
  // does no DB check (unlike /health) so a Mongo hiccup never turns a
  // keep-alive ping into a failed request.
  app.get("/ping", (c) => c.json({ success: true, pong: true }));

  app.route("/health", healthRoutes);
  app.route("/", authRoutes);
  app.route("/trips", tripsRoutes);
  app.route("/trips", itineraryRoutes);
  app.route("/trips", packingRoutes);
  app.route("/trips", expensesRoutes);
  app.route("/currency", currencyRoutes);
  app.route("/weather", weatherRoutes);
  app.route("/users", usersRoutes);
  app.route("/travelers", travelersRoutes);
  app.route("/messages", messagesRoutes);
  app.route("/ai", aiRoutes);
  app.route("/translate", translateRoutes);
  app.route("/account", accountRoutes);
  app.route("/reports", reportsRoutes);
  app.route("/split-requests", splitRequestsRoutes);
  app.route("/app-config", appConfigRoutes);

  app.onError(errorHandler);

  return app;
}
