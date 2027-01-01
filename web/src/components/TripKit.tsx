import {
  Bot,
  CloudSun,
  Coins,
  Languages,
  LayoutGrid,
  ListChecks,
  MapPinned,
  Sparkles,
  Wallet,
  type LucideIcon,
} from "lucide-react";
import PhoneFrame from "./PhoneFrame";
import TripsMock from "./mocks/TripsMock";

const items: { icon: LucideIcon; name: string; text: string }[] = [
  { icon: MapPinned, name: "Itinerary", text: "Day-by-day activities, each with a priority and a location. Share it as text, a calendar file, a PDF or a chat card." },
  { icon: Sparkles, name: "AI trip planner and booking import", text: "Drafts an itinerary, or turns pasted booking text into items. You review the draft and choose what to add. The text you enter is sent to our server and the AI provider." },
  { icon: ListChecks, name: "Packing lists", text: "Checklists with Beach, Hiking, Business and General templates, plus suggestions from the forecast that are added only when you tap them." },
  { icon: Wallet, name: "Budget", text: "Log expenses in any currency. They are converted and counted against the trip budget, with alerts at 80% and 100%. Scan a receipt, or share a UPI payment screenshot, and the app reads it on your phone and fills in the expense for you to check." },
  { icon: CloudSun, name: "Weather", text: "Forecast for your destination, plus a home-currency snapshot, on the dashboard." },
  { icon: Coins, name: "Currency converter", text: "Convert between any two currencies." },
  { icon: Languages, name: "Translation", text: "Voice and text translation, plus an offline phrasebook in eight languages. The phrases were written by an AI model and have not been checked by native speakers." },
  { icon: LayoutGrid, name: "Home-screen widgets", text: "A trip countdown with an Add expense button, and an SOS shortcut. You add them yourself from Android's widget list." },
  { icon: Bot, name: "AI travel assistant", text: "Advice that knows the destination: local tips, food, safety, itinerary ideas." },
];

export default function TripKit() {
  return (
    <section id="kit" aria-labelledby="kit-title" className="bg-white py-20 md:py-28">
      <div className="mx-auto grid max-w-6xl items-center gap-14 px-5 sm:px-6 lg:grid-cols-[auto_1fr] lg:gap-20">
        <div className="mx-auto rotate-2" aria-label="Trips screen of the app (interactive preview)" role="group">
          <PhoneFrame>
            <TripsMock />
          </PhoneFrame>
        </div>
        <div>
          <h2
            id="kit-title"
            className="max-w-[16ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] text-teal-dark md:text-5xl"
          >
            Plan it, pack it, budget it.
          </h2>
          <ul className="mt-9 divide-y divide-teal/15 border-y border-teal/15">
            {items.map(({ icon: Icon, name, text }) => (
              <li key={name} className="flex gap-4 py-4">
                <span className="mt-0.5 flex h-8 w-8 shrink-0 items-center justify-center rounded-md border-2 border-teal text-teal">
                  <Icon size={18} aria-hidden="true" />
                </span>
                <p className="max-w-[56ch] text-base leading-relaxed text-ink-soft">
                  <strong className="font-extrabold text-teal-dark">{name}.</strong> {text}
                </p>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </section>
  );
}
