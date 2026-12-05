"use client";

import { useCallback, useEffect, useState } from "react";
import type { HealthResponse } from "./api";

export type HealthState =
  | { state: "checking" }
  | { state: "online"; data: HealthResponse; latencyMs: number; checkedAt: Date }
  | { state: "offline"; checkedAt: Date };

const POLL_MS = 30000;

export function useBackendHealth() {
  const [health, setHealth] = useState<HealthState>({ state: "checking" });

  const check = useCallback(async () => {
    const started = performance.now();
    try {
      const res = await fetch("/api/health", { cache: "no-store" });
      const latencyMs = Math.round(performance.now() - started);
      if (!res.ok) {
        setHealth({ state: "offline", checkedAt: new Date() });
        return;
      }
      const data = (await res.json()) as HealthResponse;
      setHealth({ state: "online", data, latencyMs, checkedAt: new Date() });
    } catch {
      setHealth({ state: "offline", checkedAt: new Date() });
    }
  }, []);

  useEffect(() => {
    // Run the first check from a timer callback rather than the effect body,
    // which the react-hooks/set-state-in-effect lint rule disallows.
    const first = setTimeout(check, 0);
    // A hidden tab shouldn't keep waking the free Render instance, so skip
    // polls while it's hidden and check once as soon as it's visible again.
    const id = setInterval(() => {
      if (!document.hidden) check();
    }, POLL_MS);
    const onVisibilityChange = () => {
      if (!document.hidden) check();
    };
    document.addEventListener("visibilitychange", onVisibilityChange);
    return () => {
      clearTimeout(first);
      clearInterval(id);
      document.removeEventListener("visibilitychange", onVisibilityChange);
    };
  }, [check]);

  return { health, refresh: check };
}
