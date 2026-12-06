import type { MetadataRoute } from "next";
import { SITE_URL } from "@/lib/links";

export default function sitemap(): MetadataRoute.Sitemap {
  return ["/", "/changelog", "/privacy"].map((path) => ({
    url: `${SITE_URL}${path}`,
  }));
}
