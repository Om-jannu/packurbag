import type { Metadata, Viewport } from "next";
import { Plus_Jakarta_Sans } from "next/font/google";
import { SITE_URL } from "@/lib/links";
import "./globals.css";

const plusJakarta = Plus_Jakarta_Sans({
  variable: "--font-plus-jakarta",
  subsets: ["latin"],
});

const description =
  "A free Android travel planner with no ads. Documents are encrypted on your phone and never uploaded. Trips stay viewable offline. Itineraries, packing lists, budgets, splitting costs with friends, SOS and opt-in nearby travelers.";

export const metadata: Metadata = {
  metadataBase: new URL(SITE_URL),
  title: {
    default: "Packurbag: free travel planner for Android",
    template: "%s | Packurbag",
  },
  description,
  applicationName: "Packurbag",
  openGraph: {
    type: "website",
    siteName: "Packurbag",
    url: "/",
    title: "Packurbag: free travel planner for Android",
    description,
  },
  twitter: {
    card: "summary_large_image",
    title: "Packurbag: free travel planner for Android",
    description,
  },
  appleWebApp: {
    title: "packurbag",
  },
};

export const viewport: Viewport = {
  themeColor: "#043a47",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" className={`${plusJakarta.variable} antialiased`}>
      <body className="min-h-screen bg-paper font-sans text-ink">{children}</body>
    </html>
  );
}
