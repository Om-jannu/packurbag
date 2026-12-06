import Image from "next/image";
import Link from "next/link";
import { APK_URL } from "@/lib/links";

const links = [
  { href: "/#privacy-offline", label: "Private & offline" },
  { href: "/#screens", label: "Screens" },
  { href: "/#install", label: "Install" },
];

export default function SiteHeader({ tone = "dark" }: { tone?: "dark" | "light" }) {
  const dark = tone === "dark";
  return (
    <header
      className={dark ? "text-white" : "border-b border-teal/15 bg-white text-teal-dark"}
    >
      <div className="mx-auto flex max-w-6xl items-center justify-between gap-4 px-5 py-4 sm:px-6">
        <Link href="/" className="flex items-center gap-2.5 font-extrabold" aria-label="Packurbag home">
          <Image src="/packurbag-logo.png" alt="" width={34} height={34} priority />
          <span className="text-lg tracking-tight">Packurbag</span>
        </Link>
        <nav aria-label="Main" className="flex items-center gap-1 sm:gap-2">
          {links.map((l) => (
            <Link
              key={l.href}
              href={l.href}
              className={`hidden rounded-full px-3 py-2 text-sm font-semibold md:inline-block ${
                dark ? "text-mist hover:text-white" : "text-ink-soft hover:text-teal-dark"
              }`}
            >
              {l.label}
            </Link>
          ))}
          <a
            href={APK_URL}
            className={`rounded-full px-4 py-2 text-sm font-bold transition hover:brightness-105 ${
              dark ? "bg-amber text-teal-dark" : "bg-teal text-white"
            }`}
          >
            Download APK
          </a>
        </nav>
      </div>
    </header>
  );
}
