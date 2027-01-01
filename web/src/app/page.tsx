import Hero from "@/components/Hero";
import Claims from "@/components/Claims";
import TripKit from "@/components/TripKit";
import SplitCosts from "@/components/SplitCosts";
import Safety from "@/components/Safety";
import ScreensStrip from "@/components/ScreensStrip";
import InstallGuide from "@/components/InstallGuide";
import Cta from "@/components/Cta";
import Footer from "@/components/Footer";

export default function Home() {
  return (
    <>
      <a
        href="#main"
        className="absolute left-4 top-3 z-50 -translate-y-20 rounded-full bg-amber px-4 py-2 font-bold text-teal-dark focus:translate-y-0"
      >
        Skip to content
      </a>
      <Hero />
      <main id="main">
        <Claims />
        <TripKit />
        <SplitCosts />
        <Safety />
        <ScreensStrip />
        <InstallGuide />
        <Cta />
      </main>
      <Footer />
    </>
  );
}
