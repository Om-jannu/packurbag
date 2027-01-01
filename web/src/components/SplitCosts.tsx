import { Check, HandCoins, Image as ImageIcon, Users } from "lucide-react";
import Sticker from "./Sticker";

const points = [
  {
    icon: Users,
    name: "Add people right in the expense.",
    text: "No setup first. Split equally, by shares, by percent or by exact amounts, and say that several people paid.",
  },
  {
    icon: HandCoins,
    name: "A ledger that shrinks as people pay.",
    text: "Mark payments as paid, including partial ones, and undo or delete a record. These records are your own notes.",
  },
  {
    icon: ImageIcon,
    name: "Share the result.",
    text: "Send who owes whom as an image, or export the expenses as a CSV or PDF file.",
  },
];

export default function SplitCosts() {
  return (
    <section id="split" aria-labelledby="split-title" className="bg-paper py-20 md:py-28">
      <div className="mx-auto grid max-w-6xl gap-12 px-5 sm:px-6 lg:grid-cols-[0.9fr_1.1fr] lg:gap-20">
        <div>
          <h2
            id="split-title"
            className="max-w-[14ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] text-teal-dark md:text-5xl"
          >
            Split trip costs with friends.
          </h2>
          <p className="mt-5 max-w-[44ch] text-lg leading-relaxed text-ink-soft">
            Who paid, who owes whom, and what is still open, kept on your phone.
            Packurbag does the sums. It never moves money.
          </p>
          <ul aria-label="How payments work" className="mt-10 flex flex-wrap gap-6 pl-2">
            <Sticker tone="amber" shape="label" tilt={-4}>
              <span className="text-xl font-extrabold leading-none">UPI</span>
              <span className="mt-1 text-xs font-bold leading-tight">opens your own UPI app, INR only</span>
            </Sticker>
            <Sticker tone="coral" shape="label" tilt={3} delay={150}>
              <span className="text-xl font-extrabold leading-none">NO MONEY</span>
              <span className="mt-1 text-xs font-bold leading-tight">moves through Packurbag</span>
            </Sticker>
          </ul>
        </div>
        <div>
          <ul className="divide-y divide-teal/15 border-y border-teal/15">
            {points.map(({ icon: Icon, name, text }) => (
              <li key={name} className="flex gap-4 py-4">
                <span className="mt-0.5 flex h-8 w-8 shrink-0 items-center justify-center rounded-md border-2 border-teal text-teal">
                  <Icon size={18} aria-hidden="true" />
                </span>
                <p className="max-w-[56ch] text-base leading-relaxed text-ink-soft">
                  <strong className="font-extrabold text-teal-dark">{name}</strong> {text}
                </p>
              </li>
            ))}
          </ul>
          <div className="mt-8 rounded-2xl border-2 border-teal bg-white p-6">
            <h3 className="flex items-center gap-2 text-lg font-extrabold text-teal-dark">
              <Check size={20} aria-hidden="true" /> Paying a friend
            </h3>
            <ul className="mt-4 space-y-3 text-base leading-relaxed text-ink">
              <li>
                Pay with UPI: if you owe a friend in INR and saved their UPI ID,
                one tap opens your own UPI app with the payee, amount and note
                filled in. You enter your PIN there, then tell Packurbag whether
                you paid.
              </li>
              <li>
                Packurbag does not confirm payments, and a screenshot or an
                &ldquo;I paid&rdquo; is never proof.
              </li>
              <li>
                Ask a nearby traveler to pay their share. The request shows up
                as a card in your chat, and only the person who asked can confirm
                the money arrived.
              </li>
              <li>
                Request alerts appear only while the app is open. Packurbag does
                not run in the background.
              </li>
            </ul>
          </div>
        </div>
      </div>
    </section>
  );
}
