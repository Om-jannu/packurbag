import { Download } from "lucide-react";
import PhoneFrame from "./PhoneFrame";
import HeroFlowMock from "./mocks/HeroFlowMock";
import SiteHeader from "./SiteHeader";
import Sticker from "./Sticker";
import { APK_URL } from "@/lib/links";

/** The case: a drenched teal field with the three promises stuck onto the phone. */
export default function Hero() {
  return (
    <div className="overflow-hidden bg-teal-dark text-white">
      <SiteHeader tone="dark" />
      <section
        aria-labelledby="hero-title"
        className="mx-auto grid max-w-6xl items-center gap-12 px-5 pb-20 pt-10 sm:px-6 md:grid-cols-[1.1fr_0.9fr] md:gap-8 md:pb-28 md:pt-16"
      >
        <div>
          <h1
            id="hero-title"
            className="max-w-[16ch] text-balance text-[2.6rem] font-extrabold leading-[1.02] tracking-[-0.03em] sm:text-6xl lg:text-7xl"
          >
            The travel planner that keeps your papers{" "}
            <span className="text-amber">on your phone.</span>
          </h1>
          <p className="mt-6 max-w-[48ch] text-lg leading-relaxed text-mist">
            Free, with no ads. Passport, visa and ticket details are encrypted on
            the device and never uploaded. Trips stay viewable offline, and you
            can split trip costs with friends without setting anything up first.
          </p>
          <div className="mt-9 flex flex-col items-start gap-3 sm:flex-row sm:items-center sm:gap-5">
            <a
              href={APK_URL}
              className="inline-flex items-center justify-center gap-2.5 rounded-full bg-amber px-8 py-4 text-base font-extrabold text-teal-dark shadow-[0_8px_20px_rgba(0,0,0,0.3)] transition hover:brightness-105"
            >
              <Download size={20} aria-hidden="true" />
              Download for Android
            </a>
            <a
              href="#install"
              className="rounded-full px-2 py-2 text-sm font-semibold text-mist underline decoration-mist/50 underline-offset-4 hover:text-white"
            >
              Android only. See how to install
            </a>
          </div>
        </div>

        <div className="relative mx-auto w-full max-w-[22rem] pb-6 pt-2 md:max-w-none">
          <div className="mx-auto w-fit -rotate-2">
            <PhoneFrame>
              <HeroFlowMock />
            </PhoneFrame>
          </div>
          <ul aria-label="What Packurbag promises" className="contents">
            <Sticker tone="amber" shape="round" tilt={-9} delay={150} className="absolute -left-1 top-8 md:-left-4">
              <span className="text-2xl font-extrabold leading-none">FREE</span>
              <span className="mt-1 text-xs font-bold uppercase tracking-wide">no ads</span>
            </Sticker>
            <Sticker tone="white" shape="label" tilt={6} delay={300} className="absolute -right-1 top-[38%] md:-right-6">
              <span className="text-xl font-extrabold leading-none">AES-256</span>
              <span className="mt-1 text-xs font-bold leading-tight">
                documents encrypted on your phone
              </span>
            </Sticker>
            <Sticker tone="coral" shape="oval" tilt={-5} delay={450} className="absolute -left-2 bottom-4 md:-left-8">
              <span className="text-lg font-extrabold leading-none">OFFLINE</span>
              <span className="mt-0.5 text-xs font-bold leading-tight">trips &amp; vault</span>
            </Sticker>
          </ul>
        </div>
      </section>
    </div>
  );
}
