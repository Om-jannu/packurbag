import { Hono } from "hono";
import { env } from "../config/env";
import { requireAuth } from "../middleware/auth";
import type { AppEnv } from "../types/hono";

export const currencyRoutes = new Hono<AppEnv>();
currencyRoutes.use("*", requireAuth);

// Proxies Open Exchange Rates so the API key never ships in the client app.
const OPEN_EXCHANGE_RATES_BASE = "https://openexchangerates.org/api";
const UPSTREAM_TIMEOUT_MS = 10_000;

// The free Open Exchange Rates plan allows ~1,000 requests a month and only
// updates rates hourly, so every user shares one cached copy. One rates
// fetch per hour plus one currency-list fetch per day stays under the quota
// (~750/month) no matter how many people use the converter.
const RATES_TTL_MS = 60 * 60 * 1000;
const CURRENCIES_TTL_MS = 24 * 60 * 60 * 1000;

class UpstreamError extends Error {}

interface CacheEntry {
  data: unknown;
  fetchedAt: number;
}

/** Caches one upstream JSON document in memory. [label] is used in logs
 * instead of [path], which contains the API key. Concurrent requests during
 * a refresh share the same in-flight fetch, and if the upstream fails, the
 * last good copy is served rather than an error. */
function cachedUpstream(label: string, path: string, ttlMs: number) {
  let cache: CacheEntry | null = null;
  let inFlight: Promise<unknown> | null = null;

  async function fetchFresh(): Promise<unknown> {
    const response = await fetch(`${OPEN_EXCHANGE_RATES_BASE}/${path}`, {
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
    const data = await response.json();
    // fetch() only rejects on network-level failures — an upstream 4xx/5xx
    // (Open Exchange Rates returns {error:true, ...} on auth/quota failures)
    // still resolves here and must not be cached or passed through as a 200.
    if (!response.ok) {
      console.error(`Open Exchange Rates returned an error for ${label}:`, data);
      throw new UpstreamError(`Upstream responded ${response.status}`);
    }
    cache = { data, fetchedAt: Date.now() };
    return data;
  }

  return async function get(): Promise<unknown> {
    if (cache && Date.now() - cache.fetchedAt < ttlMs) return cache.data;
    inFlight ??= fetchFresh().finally(() => {
      inFlight = null;
    });
    try {
      return await inFlight;
    } catch (error) {
      if (cache) {
        console.error(`Serving stale ${label} after upstream failure:`, error);
        return cache.data;
      }
      throw error;
    }
  };
}

const appIdParam = () => `app_id=${encodeURIComponent(env.openExchangeRatesAppId ?? "")}`;
const getRates = cachedUpstream("rates", `latest.json?base=USD&${appIdParam()}`, RATES_TTL_MS);
const getCurrencies = cachedUpstream("currencies", `currencies.json?${appIdParam()}`, CURRENCIES_TTL_MS);

currencyRoutes.get("/rates", async (c) => {
  if (!env.openExchangeRatesAppId) {
    return c.json(
      { success: false, message: "Currency conversion is not configured on this server" },
      503
    );
  }
  try {
    return c.json(await getRates());
  } catch (error) {
    console.error("Error fetching exchange rates:", error);
    return c.json(
      { success: false, message: "Failed to fetch exchange rates" },
      error instanceof UpstreamError ? 502 : 500
    );
  }
});

currencyRoutes.get("/currencies", async (c) => {
  if (!env.openExchangeRatesAppId) {
    return c.json(
      { success: false, message: "Currency conversion is not configured on this server" },
      503
    );
  }
  try {
    return c.json(await getCurrencies());
  } catch (error) {
    console.error("Error fetching currencies:", error);
    return c.json(
      { success: false, message: "Failed to fetch currencies" },
      error instanceof UpstreamError ? 502 : 500
    );
  }
});
