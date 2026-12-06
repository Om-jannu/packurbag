import PhoneFrame from "./PhoneFrame";
import HomeMock from "./mocks/HomeMock";
import TripsMock from "./mocks/TripsMock";
import NearbyMock from "./mocks/NearbyMock";
import TranslateMock from "./mocks/TranslateMock";
import CurrencyConverterMock from "./mocks/CurrencyConverterMock";
import AiAssistantMock from "./mocks/AiAssistantMock";
import SosMock from "./mocks/SosMock";
import ProfileMock from "./mocks/ProfileMock";
import LoginMock from "./mocks/LoginMock";
import RegisterMock from "./mocks/RegisterMock";

const SCREENS: { title: string; description: string; mock: React.ReactNode }[] = [
  { title: "Home", description: "Countdown, weather, calendar and recent photos.", mock: <HomeMock /> },
  { title: "Trips", description: "Every trip with a live countdown. Tap one to open it.", mock: <TripsMock /> },
  { title: "Nearby Travelers", description: "Opt in, then tap a traveler to open the chat.", mock: <NearbyMock /> },
  { title: "Translate", description: "Voice and text translation.", mock: <TranslateMock /> },
  { title: "Currency", description: "Convert between any two currencies.", mock: <CurrencyConverterMock /> },
  { title: "AI Assistant", description: "Destination-aware travel advice.", mock: <AiAssistantMock /> },
  { title: "Emergency SOS", description: "Countdown, slide-to-cancel, emergency contacts.", mock: <SosMock /> },
  { title: "Profile", description: "Account details, theme and permissions.", mock: <ProfileMock /> },
  { title: "Sign in", description: "Email and password, with show or hide.", mock: <LoginMock /> },
  { title: "Create account", description: "New account form.", mock: <RegisterMock /> },
];

export default function ScreensStrip() {
  return (
    <section id="screens" aria-labelledby="screens-title" className="bg-paper py-20 md:py-28">
      <div className="mx-auto max-w-6xl px-5 sm:px-6">
        <h2
          id="screens-title"
          className="max-w-[18ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] text-teal-dark md:text-5xl"
        >
          Every screen, in your pocket.
        </h2>
        <p className="mt-5 max-w-[54ch] text-base leading-relaxed text-ink-soft">
          These previews are rebuilt in code from the app&apos;s screens, not
          photographs. Scroll sideways, and tap inside them.
        </p>
      </div>
      <div
        role="region"
        aria-label="App screen previews, scrolls sideways"
        tabIndex={0}
        className="mt-12 flex snap-x snap-mandatory gap-8 overflow-x-auto px-5 pb-8 sm:px-[max(1.5rem,calc((100vw-72rem)/2+1.5rem))]"
      >
        {SCREENS.map(({ title, description, mock }) => (
          <figure key={title} className="w-[280px] shrink-0 snap-start scroll-ml-5">
            <PhoneFrame>{mock}</PhoneFrame>
            <figcaption className="mt-5">
              <span className="block font-extrabold text-teal-dark">{title}</span>
              <span className="mt-1 block text-sm leading-snug text-ink-soft">{description}</span>
            </figcaption>
          </figure>
        ))}
      </div>
    </section>
  );
}
