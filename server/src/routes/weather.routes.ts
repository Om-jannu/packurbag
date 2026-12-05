import { Hono } from "hono";
import { env } from "../config/env";
import { requireAuth } from "../middleware/auth";
import type { AppEnv } from "../types/hono";
import type { OpenWeatherResponse } from "../types/requests";

export const weatherRoutes = new Hono<AppEnv>();
weatherRoutes.use("*", requireAuth);

const UPSTREAM_TIMEOUT_MS = 10_000;
const MAX_CITY_LENGTH = 100;

function parseCoordinate(raw: string | undefined, limit: number): number | null {
  if (raw === undefined || raw.trim() === "") return null;
  const value = Number(raw);
  return Number.isFinite(value) && Math.abs(value) <= limit ? value : null;
}

// Proxies OpenWeatherMap so the API key never ships in the client app.
weatherRoutes.get("/", async (c) => {
  if (!env.weatherApiKey) {
    return c.json({ success: false, message: "Weather is not configured on this server" }, 503);
  }
  const city = c.req.query("city")?.trim();
  const lat = parseCoordinate(c.req.query("lat"), 90);
  const lng = parseCoordinate(c.req.query("lng"), 180);

  const params = new URLSearchParams({ units: "metric", appid: env.weatherApiKey });
  if (city) {
    if (city.length > MAX_CITY_LENGTH) {
      return c.json({ success: false, message: "city name is too long" }, 400);
    }
    params.set("q", city);
  } else if (lat !== null && lng !== null) {
    params.set("lat", String(lat));
    params.set("lon", String(lng));
  } else {
    return c.json({ success: false, message: "Valid lat/lng or a city is required" }, 400);
  }

  try {
    const response = await fetch(`https://api.openweathermap.org/data/2.5/weather?${params}`, {
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
    const data = (await response.json()) as OpenWeatherResponse;
    if (!response.ok) {
      console.error("OpenWeatherMap returned an error:", response.status, data.message);
      // Never pass OpenWeatherMap's status through: its 401 means "our API
      // key is bad", but the app reads any 401 as "your login expired" and
      // would try to refresh tokens on every weather request.
      if (response.status === 404) {
        return c.json({ success: false, message: "Couldn't find weather for that place" }, 404);
      }
      if (response.status === 429) {
        return c.json(
          { success: false, message: "Weather is busy right now — try again in a minute." },
          503
        );
      }
      return c.json({ success: false, message: "Weather request failed" }, 502);
    }
    return c.json({
      success: true,
      data: {
        tempCelsius: data.main?.temp,
        feelsLikeCelsius: data.main?.feels_like,
        condition: data.weather?.[0]?.main,
        description: data.weather?.[0]?.description,
        icon: data.weather?.[0]?.icon,
        cityName: data.name,
      },
    });
  } catch (error) {
    console.error("Error fetching weather:", error);
    return c.json({ success: false, message: "Failed to fetch weather" }, 502);
  }
});
