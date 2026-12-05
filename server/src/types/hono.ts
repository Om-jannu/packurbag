/** Shared Hono generics so every router agrees on what `c.get("userId")` means. */
export type AppEnv = {
  Variables: {
    userId: string;
    /** Set by middleware/trips.ts once this request's user has been checked
     * and any old embedded trips moved, so the other trip routers skip it. */
    tripsPrepared?: boolean;
  };
};
