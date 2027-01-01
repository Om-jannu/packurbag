import Link from "next/link";
import PhoneFrame from "./PhoneFrame";
import SosMock from "./mocks/SosMock";
import NearbyMock from "./mocks/NearbyMock";

export default function Safety() {
  return (
    <section aria-label="Safety and company" className="bg-teal-dark text-white">
      <div className="mx-auto max-w-6xl space-y-24 px-5 py-20 sm:px-6 md:space-y-32 md:py-28">
        <div className="grid items-center gap-12 md:grid-cols-2 md:gap-20">
          <div className="md:order-2 mx-auto -rotate-2" role="group" aria-label="Emergency SOS screen of the app (interactive preview)">
            <PhoneFrame>
              <SosMock />
            </PhoneFrame>
          </div>
          <div>
            <h2 className="max-w-[14ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] md:text-5xl">
              Help is one slide away.
            </h2>
            <p className="mt-6 max-w-[46ch] text-lg leading-relaxed text-mist">
              Start an SOS and a countdown begins. Slide to cancel if it was a
              mistake. Otherwise the app dials your first emergency contact,
              then opens a text with your location already filled in. One tap
              sends it to your other contacts.
            </p>
            <p className="mt-4 max-w-[46ch] text-base leading-relaxed text-mist">
              Open SOS from a Quick Settings tile or a home-screen widget that
              you add yourself. The countdown and slide to cancel still apply.
              An emergency card and a lost-phone card are encrypted on your
              phone, and a check-in timer opens SOS if you do not confirm.
              The timer contacts no one, and Android battery settings can delay it.
            </p>
            <p className="mt-4 max-w-[46ch] text-base leading-relaxed text-mist">
              SOS is not connected to emergency services. It uses your
              phone&apos;s own calling and texting, so it needs signal like any
              call. See the{" "}
              <Link href="/privacy" className="font-bold text-amber underline underline-offset-4">
                privacy page
              </Link>{" "}
              for what SOS can and cannot promise.
            </p>
          </div>
        </div>

        <div className="grid items-center gap-12 md:grid-cols-2 md:gap-20">
          <div className="mx-auto rotate-2" role="group" aria-label="Nearby Travelers screen of the app (interactive preview)">
            <PhoneFrame>
              <NearbyMock />
            </PhoneFrame>
          </div>
          <div>
            <h2 className="max-w-[14ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] md:text-5xl">
              Meet travelers, only if you want to.
            </h2>
            <p className="mt-6 max-w-[46ch] text-lg leading-relaxed text-mist">
              Nearby Travelers is opt-in. When you turn it on, others see only your
              approximate location, about 1 km. You can chat 1:1, and you can block
              or report anyone from the chat screen.
            </p>
          </div>
        </div>
      </div>
    </section>
  );
}
