import { Hono } from "hono";
import { readMinAppVersion } from "../lib/app-config";
import { rateLimitByIp } from "../middleware/rate-limit";

export const appConfigRoutes = new Hono();

// Public: the app asks this on launch, before anyone is signed in. Apps from
// 1.2.0 to 1.4.0 never call it.
appConfigRoutes.use("*", rateLimitByIp({ limit: 60, windowMs: 10 * 60 * 1000 }));

appConfigRoutes.get("/", (c) => {
  c.header("Cache-Control", "public, max-age=300");
  return c.json({ success: true, data: { minAppVersion: readMinAppVersion() } });
});
