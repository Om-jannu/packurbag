import { Check, CloudOff, FileText, KeyRound, Lock, Smartphone, Wifi } from "lucide-react";
import Link from "next/link";
import type { ReactNode } from "react";
import { SPONSOR_URL } from "@/lib/links";

function Row({
  id,
  title,
  lead,
  children,
}: {
  id: string;
  title: string;
  lead: ReactNode;
  children: ReactNode;
}) {
  return (
    <div
      aria-labelledby={id}
      role="group"
      className="grid gap-8 border-t-2 border-teal-dark/80 py-14 md:grid-cols-[0.8fr_1.2fr] md:gap-16 md:py-20"
    >
      <div>
        <h2
          id={id}
          className="max-w-[14ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] text-teal-dark md:text-5xl"
        >
          {title}
        </h2>
        <p className="mt-5 max-w-[40ch] text-lg leading-relaxed text-ink-soft">{lead}</p>
      </div>
      <div>{children}</div>
    </div>
  );
}

/** Where a document goes: stays in the phone, key in the Keystore, nothing to the cloud. */
function VaultDiagram() {
  return (
    <figure
      role="img"
      aria-label="Diagram: a document on the phone is encrypted with AES-256 using a key held in Android's Keystore. Nothing goes to the cloud or to Android backups."
      className="rounded-2xl bg-teal-dark p-5 text-white sm:p-7"
    >
      <div className="grid items-center gap-4 sm:grid-cols-[1fr_auto_1fr]">
        <div className="rounded-xl border-2 border-mist/40 p-4">
          <div className="flex items-center gap-2 text-sm font-bold text-mist">
            <Smartphone size={18} aria-hidden="true" /> Your phone
          </div>
          <div className="mt-3 flex items-center gap-2 rounded-lg bg-white px-3 py-2 text-sm font-bold text-teal-dark">
            <FileText size={16} aria-hidden="true" /> Passport
          </div>
          <div className="mt-2 flex items-center gap-2 rounded-lg bg-amber px-3 py-2 text-sm font-bold text-teal-dark">
            <Lock size={16} aria-hidden="true" /> AES-256
          </div>
          <div className="mt-2 flex items-center gap-2 rounded-lg border-2 border-amber px-3 py-2 text-sm font-bold">
            <KeyRound size={16} aria-hidden="true" /> Key in Android Keystore
          </div>
        </div>
        <div className="flex items-center justify-center gap-2 sm:flex-col" aria-hidden="true">
          <span className="h-px w-8 border-t-2 border-dashed border-coral sm:h-8 sm:w-px sm:border-l-2 sm:border-t-0" />
          <span className="rounded-full border-2 border-coral bg-teal-dark px-3 py-1 text-xs text-white font-extrabold uppercase tracking-wide">
            Never sent
          </span>
          <span className="h-px w-8 border-t-2 border-dashed border-coral sm:h-8 sm:w-px sm:border-l-2 sm:border-t-0" />
        </div>
        <div className="rounded-xl border-2 border-dashed border-mist/40 p-4 text-mist">
          <div className="flex items-center gap-2 text-sm font-bold">
            <CloudOff size={18} aria-hidden="true" /> Outside the phone
          </div>
          <ul className="mt-3 space-y-2 text-sm font-semibold">
            <li>Servers: nothing uploaded</li>
            <li>Android backups: excluded</li>
            <li>Phone-to-phone transfer: excluded</li>
          </ul>
        </div>
      </div>
    </figure>
  );
}

function Tick({ children }: { children: ReactNode }) {
  return (
    <li className="flex gap-3">
      <Check size={20} className="mt-0.5 shrink-0 text-teal" aria-hidden="true" />
      <span>{children}</span>
    </li>
  );
}

export default function Claims() {
  return (
    <section id="privacy-offline" aria-label="Free, private and offline" className="bg-paper">
      <div className="mx-auto max-w-6xl px-5 sm:px-6">
        <Row
          id="free-title"
          title="Free, with no ads."
          lead="Download the APK and use the app. There are no ad networks inside it."
        >
          <p className="max-w-[52ch] text-lg leading-relaxed text-ink">
            Packurbag is a solo project that runs on free hosting. If it
            helps your trip and you want to say thanks,{" "}
            <a
              href={SPONSOR_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="font-bold text-teal underline underline-offset-4 hover:text-teal-dark"
            >
              sponsoring is optional
            </a>
            . Nothing is locked behind it.
          </p>
        </Row>

        <Row
          id="vault-title"
          title="Your documents stay on your phone."
          lead="The vault holds passport, visa, ticket and insurance details. They are encrypted on the device and never uploaded."
        >
          <VaultDiagram />
          <ul className="mt-7 max-w-[56ch] space-y-3 text-base leading-relaxed text-ink">
            <Tick>Encrypted with AES-256. The key sits in Android&apos;s Keystore.</Tick>
            <Tick>Left out of Android backups and phone-to-phone transfer.</Tick>
            <Tick>Receipt photos you attach to expenses are encrypted the same way.</Tick>
            <Tick>
              Add an expiry date and get a reminder at 9:00. It shows only the
              title and the date.
            </Tick>
            <Tick>
              Back up to one password-protected file that you keep yourself, and
              restore it on this or another phone. It is not uploaded, and there
              is no way to open it without the password.
            </Tick>
          </ul>
          <p className="mt-5 max-w-[56ch] text-base leading-relaxed text-ink-soft">
            The trade-off: there is no copy on our side. If you lose or wipe the
            phone and have no backup file, the vault goes with it. Keep your
            originals.
          </p>
        </Row>
        <Row
          id="onphone-title"
          title="Stays on your phone."
          lead="Reading and splitting happen on the device. A few features do send text out, and each one says so."
        >
          <div className="grid gap-5 sm:grid-cols-2">
            <div className="rounded-2xl border-2 border-teal bg-white p-6">
              <h3 className="flex items-center gap-2 text-lg font-extrabold text-teal-dark">
                <Smartphone size={20} aria-hidden="true" /> Only on your phone
              </h3>
              <ul className="mt-4 space-y-3 text-base text-ink">
                <li>Documents and receipt photos</li>
                <li>Reading receipts, UPI screenshots and expiry dates</li>
                <li>Your split, recorded payments and friends&apos; UPI IDs</li>
                <li>Emergency card and lost-phone card</li>
              </ul>
            </div>
            <div className="rounded-2xl border-2 border-dashed border-ink-soft/50 p-6">
              <h3 className="flex items-center gap-2 text-lg font-extrabold text-teal-dark">
                <Wifi size={20} aria-hidden="true" /> Sent when you use it
              </h3>
              <ul className="mt-4 space-y-3 text-base text-ink">
                <li>
                  AI assistant, AI trip planner and booking import: the text you
                  enter goes to our server and the AI provider. Opt-in
                </li>
                <li>Translator text</li>
                <li>Chat messages and requests to nearby travelers</li>
                <li>A once-a-day check with GitHub for a newer version</li>
              </ul>
            </div>
          </div>
          <p className="mt-5 max-w-[56ch] text-base leading-relaxed text-ink-soft">
            The{" "}
            <Link href="/privacy" className="font-bold text-teal underline underline-offset-4 hover:text-teal-dark">
              privacy page
            </Link>{" "}
            has the full list.
          </p>
        </Row>

        <Row
          id="offline-title"
          title="Offline, with the limits stated."
          lead="Some of the app works with no signal. Edits to a trip need a connection. The parts that need the internet are listed here, so nothing surprises you at the airport."
        >
          <div className="grid gap-5 sm:grid-cols-2">
            <div className="rounded-2xl border-2 border-teal bg-white p-6">
              <h3 className="flex items-center gap-2 text-lg font-extrabold text-teal-dark">
                <Check size={20} aria-hidden="true" /> Works without a connection
              </h3>
              <ul className="mt-4 space-y-3 text-base text-ink">
                <li>Trips you have opened, from the copy kept on your phone</li>
                <li>The document vault</li>
                <li>Phrasebook in eight languages</li>
                <li>Emergency card and emergency numbers</li>
                <li>Checklists, trip recap and the currency cheat sheet (from the last saved rates)</li>
              </ul>
            </div>
            <div className="rounded-2xl border-2 border-dashed border-ink-soft/50 p-6">
              <h3 className="flex items-center gap-2 text-lg font-extrabold text-teal-dark">
                <Wifi size={20} aria-hidden="true" /> Needs a connection
              </h3>
              <ul className="mt-4 space-y-3 text-base text-ink">
                <li>Destination weather</li>
                <li>Currency conversion</li>
                <li>Translation</li>
                <li>AI travel assistant</li>
                <li>Nearby travelers, chat and split requests</li>
                <li>AI trip planner and booking import</li>
              </ul>
            </div>
          </div>
          <p className="mt-5 max-w-[56ch] text-base leading-relaxed text-ink-soft">
            The server runs on a free plan and sleeps when idle, so the first
            request after a quiet spell can take up to a minute.
          </p>
        </Row>
      </div>
    </section>
  );
}
