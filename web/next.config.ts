import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  async redirects() {
    return [
      { source: "/terms", destination: "/privacy", permanent: true },
      { source: "/status", destination: "/", permanent: true },
      { source: "/screens", destination: "/#screens", permanent: true },
    ];
  },
};

export default nextConfig;
