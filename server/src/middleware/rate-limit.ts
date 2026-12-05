import type { Context, MiddlewareHandler } from "hono";
import type { AppEnv } from "../types/hono";

/** In-memory sliding-window counter, keyed by any string. Resets on every
 * deploy/restart and doesn't share state across multiple instances — both
 * fine for this app's single-instance Render deployment. */
export class SlidingWindowCounter {
  private readonly hitsByKey = new Map<string, number[]>();

  constructor(private readonly options: { limit: number; windowMs: number }) {
    // Drop keys with no recent hits so the map doesn't grow forever with
    // one entry per IP/user/email ever seen. unref() keeps this timer from
    // holding the process open on shutdown.
    setInterval(() => this.prune(), options.windowMs).unref();
  }

  private recentHits(key: string, now: number): number[] {
    const windowStart = now - this.options.windowMs;
    return (this.hitsByKey.get(key) ?? []).filter((t) => t > windowStart);
  }

  /** Seconds until [key] may try again, or 0 if it's under the limit. */
  retryAfterSeconds(key: string): number {
    const now = Date.now();
    const recent = this.recentHits(key, now);
    if (recent.length < this.options.limit) return 0;
    return Math.max(1, Math.ceil((recent[0]! + this.options.windowMs - now) / 1000));
  }

  record(key: string): void {
    const now = Date.now();
    const recent = this.recentHits(key, now);
    recent.push(now);
    this.hitsByKey.set(key, recent);
  }

  reset(key: string): void {
    this.hitsByKey.delete(key);
  }

  private prune(): void {
    const now = Date.now();
    for (const key of this.hitsByKey.keys()) {
      const recent = this.recentHits(key, now);
      if (recent.length === 0) this.hitsByKey.delete(key);
      else this.hitsByKey.set(key, recent);
    }
  }
}

export function tooManyRequests(c: Context, retryAfterSeconds: number) {
  c.header("Retry-After", String(retryAfterSeconds));
  return c.json(
    { success: false, message: "Too many requests — please slow down and try again shortly." },
    429
  );
}

function slidingWindowLimit(
  keyOf: (c: Context<AppEnv>) => string,
  options: { limit: number; windowMs: number }
): MiddlewareHandler<AppEnv> {
  const counter = new SlidingWindowCounter(options);
  return async (c, next) => {
    const key = keyOf(c);
    const retryAfter = counter.retryAfterSeconds(key);
    if (retryAfter > 0) return tooManyRequests(c, retryAfter);
    counter.record(key);
    await next();
  };
}

/** Per-user sliding-window rate limiter. Exists to protect a shared,
 * externally-capped resource (e.g. Groq's free-tier quota) from being
 * exhausted by one heavy user or a script hitting the endpoint directly with
 * a valid token, which would otherwise lock out every other user too. */
export function rateLimit(options: { limit: number; windowMs: number }): MiddlewareHandler<AppEnv> {
  return slidingWindowLimit((c) => c.get("userId"), options);
}

/** Best guess at the caller's real IP. Render's edge is Cloudflare, which
 * sets CF-Connecting-IP itself and overwrites any value the client sent, so
 * that header is preferred. X-Forwarded-For is only a fallback: Render
 * appends to whatever the client supplied rather than replacing it, so its
 * first entry can be spoofed. Because this can't be fully trusted, login
 * also has a per-email limit that doesn't depend on the IP at all (see
 * auth.routes.ts). */
export function clientIp(c: Context): string {
  const cloudflareIp = c.req.header("cf-connecting-ip") ?? c.req.header("true-client-ip");
  if (cloudflareIp) return cloudflareIp.trim();
  const forwardedFor = c.req.header("x-forwarded-for");
  return forwardedFor?.split(",")[0]?.trim() || "unknown";
}

/** Per-IP sliding-window rate limiter, for routes hit *before* a token
 * exists (login/register) — protects against credential-stuffing and
 * registration-spam, where `rateLimit`'s per-user key isn't available yet. */
export function rateLimitByIp(options: { limit: number; windowMs: number }): MiddlewareHandler<AppEnv> {
  return slidingWindowLimit(clientIp, options);
}
