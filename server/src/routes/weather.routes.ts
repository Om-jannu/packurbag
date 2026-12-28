import { Hono } from "hono";
import { env } from "../config/env";
import { requireAuth } from "../middleware/auth";
import type { AppEnv } from "../types/hono";
import type { OpenWeatherForecastResponse, OpenWeatherResponse } from "../types/requests";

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

interface ForecastDay {
  date: string;
  minC: number;
  maxC: number;
  rainChance: number;
  rainMm: number;
  condition: string;
}

const MAX_FORECAST_DAYS = 5;

// Reduces OpenWeatherMap's 3-hourly list to one summary per calendar day in
// the city's own timezone, so "Tuesday" means Tuesday there.
export function summarizeForecast(data: OpenWeatherForecastResponse): ForecastDay[] {
  const offsetSeconds = data.city?.timezone ?? 0;
  const byDate = new Map<
    string,
    { min: number; max: number; pop: number; rain: number; conditions: Map<string, number> }
  >();
  for (const step of data.list ?? []) {
    if (typeof step.dt !== "number") continue;
    const date = new Date((step.dt + offsetSeconds) * 1000).toISOString().slice(0, 10);
    const temp = step.main?.temp;
    const low = step.main?.temp_min ?? temp;
    const high = step.main?.temp_max ?? temp;
    if (typeof low !== "number" || typeof high !== "number") continue;
    let day = byDate.get(date);
    if (!day) {
      day = { min: low, max: high, pop: 0, rain: 0, conditions: new Map() };
      byDate.set(date, day);
    }
    day.min = Math.min(day.min, low);
    day.max = Math.max(day.max, high);
    day.pop = Math.max(day.pop, Math.min(Math.max(step.pop ?? 0, 0), 1));
    day.rain += step.rain?.["3h"] ?? 0;
    const main = step.weather?.[0]?.main;
    if (main) day.conditions.set(main, (day.conditions.get(main) ?? 0) + 1);
  }
  return [...byDate.entries()]
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
    .slice(0, MAX_FORECAST_DAYS)
    .map(([date, day]) => {
      let condition = "";
      let best = 0;
      for (const [name, count] of day.conditions) {
        if (count > best) {
          best = count;
          condition = name;
        }
      }
      return {
        date,
        minC: Math.round(day.min * 10) / 10,
        maxC: Math.round(day.max * 10) / 10,
        rainChance: Math.round(day.pop * 100) / 100,
        rainMm: Math.round(day.rain * 10) / 10,
        condition,
      };
    });
}

// Daily summaries for the next few days, for packing suggestions.
weatherRoutes.get("/forecast", async (c) => {
  if (!env.weatherApiKey) {
    return c.json({ success: false, message: "Weather is not configured on this server" }, 503);
  }
  const city = c.req.query("city")?.trim();
  if (!city) {
    return c.json({ success: false, message: "A city is required" }, 400);
  }
  if (city.length > MAX_CITY_LENGTH) {
    return c.json({ success: false, message: "city name is too long" }, 400);
  }
  const params = new URLSearchParams({ units: "metric", appid: env.weatherApiKey, q: city });
  try {
    const response = await fetch(`https://api.openweathermap.org/data/2.5/forecast?${params}`, {
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });
    const data = (await response.json()) as OpenWeatherForecastResponse;
    if (!response.ok) {
      console.error("OpenWeatherMap forecast returned an error:", response.status, data.message);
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
      data: { cityName: data.city?.name ?? city, days: summarizeForecast(data) },
    });
  } catch (error) {
    console.error("Error fetching forecast:", error);
    return c.json({ success: false, message: "Failed to fetch weather" }, 502);
  }
});
