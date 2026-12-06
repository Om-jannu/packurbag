import { Download, Heart } from "lucide-react";
import { APK_URL, SPONSOR_URL } from "@/lib/links";

export default function Cta() {
  return (
    <section aria-labelledby="cta-title" className="bg-amber text-teal-dark">
      <div className="mx-auto max-w-6xl px-5 py-20 sm:px-6 md:py-28">
        <h2
          id="cta-title"
          className="max-w-[14ch] text-balance text-5xl font-extrabold leading-[1] tracking-[-0.03em] md:text-7xl"
        >
          Ready when you are.
        </h2>
        <div className="mt-10 flex flex-col items-start gap-4 sm:flex-row sm:items-center">
          <a
            href={APK_URL}
            className="inline-flex items-center gap-2.5 rounded-full bg-teal-dark px-8 py-4 text-base font-extrabold text-white shadow-[0_8px_20px_rgba(0,0,0,0.25)] transition hover:bg-teal"
          >
            <Download size={20} aria-hidden="true" />
            Download for Android
          </a>
          <a
            href="#install"
            className="px-2 py-2 text-sm font-bold underline underline-offset-4"
          >
            Install guide
          </a>
        </div>
        <p className="mt-8 flex max-w-[60ch] items-start gap-2 text-sm leading-relaxed">
          <Heart size={16} className="mt-0.5 shrink-0" aria-hidden="true" />
          <span>
            There is no iOS version. Shipping one needs a paid Apple developer
            account, and{" "}
            <a
              href={SPONSOR_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="font-bold underline underline-offset-4"
            >
              sponsoring the project
            </a>{" "}
            helps make that possible.
          </span>
        </p>
      </div>
    </section>
  );
}
