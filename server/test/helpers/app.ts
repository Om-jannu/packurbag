import crypto from "crypto";
import mongoose from "mongoose";
import { MongoMemoryServer } from "mongodb-memory-server";
// The models don't read the environment, so importing them up front is safe.
// src/app is different: see startTestApp.
import User from "../../src/models/userSchema";
import RefreshToken from "../../src/models/refreshTokenSchema";
import Message from "../../src/models/messageSchema";
import Trip from "../../src/models/tripSchema";
import SplitRequest from "../../src/models/splitRequestSchema";
import type { createApp as CreateApp } from "../../src/app";

type App = ReturnType<typeof CreateApp>;

export interface TestResponse {
  status: number;
  // Tests read arbitrary response shapes, so the body is left untyped.
  json: any;
  headers: Headers;
}

export interface RequestOptions {
  /** Sent as JSON. */
  body?: unknown;
  /** Sent as-is, for malformed-JSON and oversized-body tests. */
  raw?: string;
  token?: string;
  /** Fixed cf-connecting-ip, for tests about the per-IP limits. */
  ip?: string;
  headers?: Record<string, string>;
}

export interface TestUser {
  id: string;
  email: string;
  password: string;
  accessToken: string;
  refreshToken: string;
}

export interface TestApp {
  app: App;
  request(method: string, path: string, options?: RequestOptions): Promise<TestResponse>;
  registerUser(name: string, password?: string): Promise<TestUser>;
  models: {
    User: typeof User;
    RefreshToken: typeof RefreshToken;
    Message: typeof Message;
    Trip: typeof Trip;
    SplitRequest: typeof SplitRequest;
  };
  stop(): Promise<void>;
}

let ipCounter = 0;
/** A different caller IP for every request, so the per-IP rate limits only
 * come into play when a test passes `ip` on purpose. */
function nextIp(): string {
  ipCounter++;
  return `10.${(ipCounter >> 16) & 255}.${(ipCounter >> 8) & 255}.${ipCounter & 255}`;
}

let userCounter = 0;

/** Starts the real Hono app against a throwaway database. Call it from a
 * `before` hook (test files compile to CommonJS, so there is no top-level
 * await) and call `stop()` from `after`. */
export async function startTestApp(opts: { env?: Record<string, string> } = {}): Promise<TestApp> {
  const sharedUrl = process.env.TEST_MONGO_URL;
  let memoryServer: MongoMemoryServer | null = null;
  let uri: string;
  if (sharedUrl) {
    uri = `${sharedUrl.replace(/\/+$/, "")}/pkb_test_${crypto.randomBytes(6).toString("hex")}`;
  } else {
    memoryServer = await MongoMemoryServer.create();
    uri = memoryServer.getUri("pkb_test");
  }

  // Must be set before src/app is imported: config/env.ts reads these at
  // import time, and dotenv never overrides a key that already exists, so
  // a developer's server/.env (which may point at production) is never used.
  Object.assign(process.env, {
    MONGO_URL: uri,
    JWT_SECRET: "test-jwt-secret",
    NODE_ENV: "test",
    OPEN_EXCHANGE_RATES_APP_ID: "",
    GROQ_API_KEY: "",
    WEATHER_API_KEY: "",
    DOTENV_CONFIG_QUIET: "true",
    ...opts.env,
  });

  // A require() here, not a top-level import, so it runs after the env is
  // set. (An import() would load the CommonJS module through the ESM
  // interop and wrap its exports.)
  const { createApp } = require("../../src/app") as { createApp: typeof CreateApp };

  await mongoose.connect(uri);
  // Builds the indexes (unique email, 2dsphere) before any test relies on
  // them; $geoNear fails without the 2dsphere index.
  await Promise.all(mongoose.modelNames().map((name) => mongoose.model(name).init()));

  const app = createApp();

  async function request(
    method: string,
    path: string,
    { body, raw, token, ip, headers = {} }: RequestOptions = {}
  ): Promise<TestResponse> {
    const res = await app.request(path, {
      method,
      headers: {
        "content-type": "application/json",
        "cf-connecting-ip": ip ?? nextIp(),
        ...(token ? { authorization: `Bearer ${token}` } : {}),
        ...headers,
      },
      body: raw !== undefined ? raw : body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await res.text();
    let json: unknown = null;
    try {
      json = text ? JSON.parse(text) : null;
    } catch {
      json = null;
    }
    return { status: res.status, json, headers: res.headers };
  }

  async function registerUser(name: string, password = "password123"): Promise<TestUser> {
    const email = `${name}-${++userCounter}@test.dev`;
    const registered = await request("POST", "/register", {
      body: { username: name, userEmail: email, password },
    });
    if (registered.status !== 200) {
      throw new Error(`register ${name} failed: ${registered.status} ${registered.json?.message}`);
    }
    const login = await request("POST", "/login", { body: { userEmail: email, password } });
    if (login.status !== 200) {
      throw new Error(`login ${name} failed: ${login.status} ${login.json?.message}`);
    }
    return {
      id: login.json.data._id,
      email,
      password,
      accessToken: login.json.accessToken,
      refreshToken: login.json.refreshToken,
    };
  }

  async function stop(): Promise<void> {
    if (sharedUrl) await mongoose.connection.dropDatabase();
    await mongoose.disconnect();
    if (memoryServer) await memoryServer.stop();
  }

  return { app, request, registerUser, models: { User, RefreshToken, Message, Trip, SplitRequest }, stop };
}
