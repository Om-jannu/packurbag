import { ImageResponse } from "next/og";
import { readFile } from "node:fs/promises";
import { join } from "node:path";

export const OG_SIZE = { width: 1200, height: 630 };
export const OG_ALT =
  "Packurbag: the free Android travel planner that keeps your documents on your phone";

/** Shared by opengraph-image and twitter-image. Built at build time, no external service. */
export async function renderOgImage() {
  const logo = await readFile(join(process.cwd(), "public", "packurbag-logo.png"));
  const fontDir = join(process.cwd(), "src", "assets", "fonts");
  const [bold, extraBold] = await Promise.all([
    readFile(join(fontDir, "PlusJakartaSans-Bold.ttf")),
    readFile(join(fontDir, "PlusJakartaSans-ExtraBold.ttf")),
  ]);
  const logoSrc = `data:image/png;base64,${logo.toString("base64")}`;
  const sticker = (bg: string, fg: string, text: string, rot: number) => (
    <div
      style={{
        display: "flex",
        background: bg,
        color: fg,
        border: `5px solid ${fg}`,
        borderRadius: 28,
        padding: "14px 28px",
        fontSize: 32,
        fontWeight: 800,
        whiteSpace: "nowrap",
        letterSpacing: 0.5,
        transform: `rotate(${rot}deg)`,
      }}
    >
      {text}
    </div>
  );
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          justifyContent: "space-between",
          fontFamily: "Plus Jakarta Sans",
          background: "#043a47",
          color: "#ffffff",
          padding: 72,
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 20 }}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={logoSrc} width={72} height={72} alt="" />
          <div style={{ fontSize: 44, fontWeight: 800 }}>Packurbag</div>
        </div>
        <div style={{ display: "flex", flexDirection: "column", fontSize: 80, fontWeight: 800, lineHeight: 1.08 }}>
          <div>Your trip documents</div>
          <div style={{ color: "#f9a624" }}>stay on your phone.</div>
        </div>
        <div style={{ display: "flex", gap: 24 }}>
          {sticker("#f9a624", "#043a47", "FREE, NO ADS", -3)}
          {sticker("#ffffff", "#075e72", "ENCRYPTED ON DEVICE", 2)}
          {sticker("#ef533a", "#ffffff", "FOR ANDROID", -2)}
        </div>
      </div>
    ),
    {
      ...OG_SIZE,
      fonts: [
        { name: "Plus Jakarta Sans", data: bold, weight: 700, style: "normal" },
        { name: "Plus Jakarta Sans", data: extraBold, weight: 800, style: "normal" },
      ],
    }
  );
}
