import { serve } from "@hono/node-server";
import { createApp } from "./app";
import { connectDB, disconnectDB } from "./config/db";
import { env } from "./config/env";

async function main() {
  // The database connects before the port opens, on purpose. Opening the
  // port first wouldn't make a cold start faster: every request the app
  // sends at launch apart from /ping needs MongoDB, and Render's proxy
  // already holds the waking request until the port is open. It would also
  // add a failure mode: Mongoose gives up on queued queries after 10 s, so a
  // slow Atlas connection would turn a slow first request into a 500.
  await connectDB();

  const app = createApp();

  const server = serve({ fetch: app.fetch, port: env.port }, (info) => {
    console.log(`Server is running on http://localhost:${info.port}`);
  });

  const shutdown = async (signal: string) => {
    console.log(`${signal} received, shutting down gracefully`);
    server.close(async () => {
      await disconnectDB();
      process.exit(0);
    });
  };

  process.on("SIGINT", () => void shutdown("SIGINT"));
  process.on("SIGTERM", () => void shutdown("SIGTERM"));
}

main().catch((error) => {
  console.error("Failed to start server:", error);
  process.exit(1);
});
