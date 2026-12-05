import { API_BASE_URL } from "@/lib/api";

// Same-origin proxy for the backend's /health check. The frontend polls
// this route instead of calling the backend directly from the browser —
// a cross-origin fetch to a *-onrender.com domain named "/health" is
// exactly the shape ad-blockers/privacy shields (Brave Shields, uBlock,
// etc.) heuristically block as a tracking beacon, which made the status
// badge read "offline" for real visitors even when the backend was up.
// Proxying through our own origin sidesteps that entirely.
export async function GET() {
  if (!API_BASE_URL) {
    return Response.json(
      { success: false, status: "degraded", reason: "NEXT_PUBLIC_API_URL not configured" },
      { status: 503 }
    );
  }

  try {
    // A cold start on Render's free plan takes up to about 60 s; give up
    // after 65 s so a request can never hang.
    const res = await fetch(`${API_BASE_URL}/health`, {
      cache: "no-store",
      signal: AbortSignal.timeout(65_000),
    });
    const data = await res.json();
    return Response.json(data, { status: res.status });
  } catch {
    return Response.json({ success: false, status: "degraded" }, { status: 503 });
  }
}
