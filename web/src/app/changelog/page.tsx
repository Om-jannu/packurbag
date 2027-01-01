import type { Metadata } from "next";
import LegalLayout from "@/components/LegalLayout";

export const metadata: Metadata = {
  title: "Changelog",
  description: "What's new in Packurbag.",
};

interface Highlight {
  text: string;
  href?: string;
  linkLabel?: string;
}

interface ChangelogEntry {
  version: string;
  date: string;
  highlights: (string | Highlight)[];
}

const ANDROID_APK_URL =
  "https://github.com/Om-jannu/packurbag/releases/latest/download/packurbag.apk";

const ENTRIES: ChangelogEntry[] = [
  {
    version: "1.7.0",
    date: "January 2027",
    highlights: [
      "A smaller download: the Android app is about half the size, around 19 MB instead of 40 MB for most phones. Because the app files are now stored compressed, the installed app takes more room on your phone than the download does, and installing or updating can take a little longer.",
      "The app no longer asks Android for permission to read your photos, videos, audio or other files. Documents are still stored encrypted in the app's own storage.",
      "A faster start: the app no longer waits half a second on the opening screen before it shows your trips.",
      "The AI chat keeps the last 100 messages of each conversation on your phone. Older messages are dropped the next time you chat, and the AI still uses the most recent messages for its replies.",
      "Under the hood, the app now uses newer versions of Flutter, Android's build tools and most of the libraries it is built on, and the server sends smaller responses. Apart from the chat limit above, your data is stored and shared the same way as before.",
      "If a phone update ever makes saved documents unreadable, the app now shows a message that points to Restore from vault backup, and after detecting unreadable data it no longer creates a new encryption key on its own.",
      "The round menu button on the home screen is rebuilt. It has the same actions in the same order: New Trip, Currency Converter, AI Chat and SOS.",
    ],
  },
  {
    version: "1.6.0",
    date: "December 2026",
    highlights: [
      "Mark payments as paid in your split. Balances shrink as people pay, partial payments work, and you can undo or delete a record. These records are your own notes: Packurbag does not check or confirm any payment.",
      "More ways to split an expense: equally, by shares, by percent or by exact amounts, and you can say that several people paid.",
      "Pay with UPI: if you owe a friend in INR and saved their UPI ID, one tap opens your own UPI app with the payee, amount and note filled in. You enter your PIN there, then tell Packurbag whether you paid. Friends' UPI IDs stay on your phone.",
      "Clearer colours and signs for who is owed and who owes, so you do not rely on colour alone.",
      "Share who owes whom as an image, export the expenses as a CSV or PDF file, and share a spending story for the trip as text or PDF.",
      "Ask a nearby traveler to pay their share. The request shows up as a card in your chat. They can pay in their own UPI app, say they paid, or decline, and only you can confirm the money arrived. Requests are deleted 90 days after they are settled, or 90 days after they were made if never settled. Older app versions see the request as plain text.",
      "Request alerts are notifications made by the app on your phone, and they only appear while the app is open. Packurbag does not run in the background, so a closed app shows nothing until you open it.",
      "Fixed the time zone on some phones, for example those set to India. The time zone and jet-lag screen now shows your real home time, and document expiry reminders arrive at 9:00 in your own time zone instead of 9:00 UTC. Reminders you already set move to the right time the next time you open the app.",
    ],
  },
  {
    version: "1.5.0",
    date: "December 2026",
    highlights: [
      "Share a UPI payment screenshot to Packurbag and it fills in an expense for you: amount, who you paid and the date. The screenshot is read on your phone, and nothing is saved until you check it and tap save.",
      "Budget alerts: the app notifies you when a trip reaches 80% and 100% of its budget.",
      "Split expenses with friends: add people right when you add an expense, with no setup first. Each expense starts as \"Everyone\", you are included as \"You\", and you can search for people, pick everyone except a few, or paste a list of names to add up to 50 people. Say who paid and how to share each expense, and get a simple list of who owes whom. Share the summary as text, and if you save your own UPI ID (it stays on your phone) add a UPI link to each line that pays you. Splitting is on your phone only; it does not contact the other people.",
      "An offline phrasebook in the Translate tab with common travel phrases in eight languages, spoken aloud with your phone's voice. The phrases have not been checked by a native speaker yet, so double-check anything important.",
      "A Before you leave checklist for each trip, to tick off before you go.",
      "A time zone helper that compares your home time with your destination and gives general jet-lag tips.",
      "A lost-phone card with your name and contact details, stored encrypted on your phone. It gives you text to paste into your lock screen message.",
      "Two home-screen widgets you add yourself from Android's widget list: a trip countdown with an Add expense button, and a red SOS shortcut that only opens the SOS screen. Both have rounded cards, can be resized, follow dark mode, and show a preview and a description in the widget list.",
      "If an old version is no longer supported, the app asks you to update. SOS and the emergency screens stay available.",
      "Install updates inside the app. The app downloads the update, checks it, and Android asks you to confirm. This starts working from the update after 1.5.0, so 1.4.0 users still update from the browser this time.",
    ],
  },
  {
    version: "1.4.0",
    date: "December 2026",
    highlights: [
      "Share an itinerary as text, a calendar file or a printable PDF through any app, or send it in a chat with a nearby traveler. They can save it as their own trip.",
      "Plan with AI drafts an itinerary from your destination, dates, budget and interests. Import booking turns pasted booking text into itinerary items. Both are drafts: you choose what to add. The text you enter is sent to our server and the AI provider (Groq) to make the draft.",
      "Tap a place in your itinerary to open it in a maps app.",
      "Packing suggestions from the destination's weather forecast, added only when you tap them.",
      "Travel documents can have an expiry date and a reminder. The app can read an expiry date from a photo on your phone and asks you to confirm it.",
      "Back up your documents to one password-protected file that you keep yourself, and restore it on this or another phone. There is no way to open the file without the password.",
      "Scan a receipt to fill in an expense. Reading the photo happens on your phone.",
      "New in Profile → Safety: an emergency card stored encrypted on your phone, emergency numbers for a few countries (check them locally), and a safety check-in timer that sounds an alert and opens SOS if you don't confirm. It doesn't call or text anyone, and Android battery settings can delay it.",
      "Open SOS from a Quick Settings tile or a home-screen widget. You add them yourself. The usual countdown and slide-to-cancel still apply.",
      "A trip recap with your spending, an entry checklist, and an offline currency cheat sheet.",
      "Forms no longer slide under the round menu button.",
      "The app tells you when a newer version is out. It asks GitHub once a day (GitHub sees your phone's IP address, nothing else is sent), and you can also check in Profile → Check for updates. You choose when to download; nothing installs by itself.",
      "The app is bigger: the Android download grows by about 30 MB because of on-device text reading.",
    ],
  },
  {
    version: "1.3.0",
    date: "December 2026",
    highlights: [
      "Travel documents now preview in the app: photos open full screen, and a PDF shows its first page as a thumbnail and opens in a built-in viewer.",
      "Other file types show a label with their extension, and open in whichever app on your phone handles them. If none can, you can share the file instead.",
      "Opening a document for another app uses a temporary decrypted copy that is deleted a few minutes later. The stored file stays encrypted.",
      "A lighter app: seven unmaintained or unneeded packages were removed, and the remaining ones are up to date where the toolchain allows.",
      "Choosing a trip cover colour now shows a simple palette instead of a colour wheel.",
      "The SOS countdown and the translator microphone were rebuilt without third-party packages. SOS still calls your first emergency contact, then opens a text with your location.",
      "A redesigned website with an install guide, and a Privacy page that now also covers acceptable use and the SOS notice. The Terms and Status pages are gone.",
    ],
  },
  {
    version: "1.2.0",
    date: "30 November 2026",
    highlights: [
      "New account tools in Profile: change your password, reset a forgotten one with one-time recovery codes, and delete your account and its data.",
      "You can block and report travelers from the chat screen.",
      "Travel documents and receipt photos are encrypted on the phone and excluded from backups and phone-to-phone transfer.",
      "Your Nearby Travelers location is rounded to about 1 km.",
      "The app's font is now built in, so nothing is downloaded from Google, and italics look right.",
      "Smaller downloads: there's now one APK per phone type, and packurbag.apk fits most phones.",
      "Editing an expense or a trip budget keeps its decimals, and amounts with a decimal comma are accepted.",
      "Trips, itinerary items and expenses show on the day you picked, whatever your timezone.",
      "Fewer surprise sign-outs on a bad connection.",
      "Email addresses with a + or a long ending are accepted.",
      "Weather icons are built in, so your phone never contacts the weather service.",
      "Photos are stored smaller and thumbnails load faster.",
      "A \"Try again\" button appears when your trips fail to load.",
      "Profile now lists the Phone permission that SOS uses.",
      "AI assistant chats are kept separately for each account and deleted with it.",
      "Budget totals say when an exchange rate is missing instead of mixing currencies.",
      "The app opens faster and tells you when the free server is waking up, instead of saying you have no internet.",
      "Your trips open instantly and stay readable offline, with a note saying when they were last updated. Edits need a connection and say so when they can't be saved.",
      "Ticking a packing item or editing an activity no longer re-downloads all your trips.",
      "Chat uses much less data and battery: it only downloads new messages, slows down when the chat is quiet, stops in the background, keeps your messages on screen if a check fails, and scrolls to the newest message.",
    ],
  },
  {
    version: "1.1.0",
    date: "30 July 2026",
    highlights: [
      "Turned trip Documents into a per-trip photo journal — create dated entries, attach multiple photos (or any file type, not just images), and browse them as a collage grid with a full-screen swipeable viewer.",
      "Budget expenses can now attach multiple bill/receipt photos, shown as a mini collage right on the expense row.",
      "Added CSV export and a plain-text share for a trip's whole budget.",
      "Added a quick-add-budget shortcut on the Home screen and a \"Recent photos\" strip, replacing a Quick Actions row that only duplicated the bottom nav.",
      "The Trips list now shows a small document-photo preview and quick document/packing/itinerary counts on each trip card.",
      "Fixed a crash on the SOS screen if you left it before your emergency contacts finished loading, and stopped it from claiming your location was shared when the SMS actually failed to send.",
      "Fixed a background-crash risk shared by every add/edit/delete form in the app, where closing a screen mid-save could throw.",
      "Hardened the backend: rate-limited login/register, closed a timing side-channel that could reveal which emails are registered, rejected empty passwords, and fixed several update routes that could silently wipe unrelated trip data.",
    ],
  },
  {
    version: "1.0.0",
    date: "29 July 2026",
    highlights: [
      {
        text: "First public release — Android builds are now available to download directly.",
        href: ANDROID_APK_URL,
        linkLabel: "Download the APK",
      },
      "Set up automated Android builds and releases via GitHub Actions, including proper release signing.",
      "Switched AI Chat and Translate from OpenAI to Groq — a free, actively-maintained provider — removing a dependency on an unofficial Google Translate scraper.",
      "The Translate screen now speaks the result only when you tap the new speaker button, instead of always speaking automatically.",
      "Voice input now auto-translates as soon as you stop speaking, instead of requiring a separate tap.",
      "Fixed the language picker's search box not filtering the list.",
      "Replaced the abandoned `torch_controller` package (unmaintained since 2022) with an actively-maintained alternative for the SOS flashlight signal.",
      "Polished several UI details: rounded budget expense tiles, properly centered icons in circular buttons, and theme-aware Speed Dial labels.",
    ],
  },
  {
    version: "0.3.0",
    date: "25 July 2026",
    highlights: [
      "Secured every backend route behind JWT access tokens (short-lived) and rotating refresh tokens (long-lived), with automatic reuse detection.",
      "Removed user IDs from API URLs — the backend now derives identity from the signed token on every request, closing a hole where one account could reach another's trips.",
      "The mobile app now transparently refreshes an expired session in the background, retrying the original request instead of dropping the user out.",
      "Error messages in the app now surface the backend's actual reason for a failure instead of a generic message.",
      "Added a `/health` endpoint and a Render deployment blueprint to prepare the backend for production hosting.",
      "Added a live backend status page and footer badge on this site.",
      "Synced the design-reference mocks with the latest app UI: trip budget-usage bars, the edit-trip icon, and document thumbnails.",
      "Fixed a text-alignment bug that was subtly centering copy inside every phone mock instead of left-aligning it like the real app.",
      "Installed a full favicon and app-icon set across the marketing site.",
    ],
  },
  {
    version: "0.2.0",
    date: "25 July 2026",
    highlights: [
      "Rebranded from Tour Buddy to Packurbag — new name, logo, and a teal/amber/coral color scheme across the whole app.",
      "Rebuilt around Trips as the core entity: itineraries, packing lists, budgets, and travel documents all live under a trip.",
      "Added Nearby Travelers — opt-in location sharing to discover and chat with other travelers nearby.",
      "Added an AI travel assistant, destination weather, currency conversion, translation, and emergency SOS.",
      "Redesigned the home dashboard with a trip calendar, quick stats, and upcoming itinerary items.",
      "Rewrote the backend from Express to Hono, in TypeScript, with a modular, production-ready structure.",
      "Restructured the repo into mobile/, server/, and web/ workspaces.",
      "Launched this marketing site, including a full screen-mock design reference gallery.",
    ],
  },
  {
    version: "0.1.0",
    date: "Initial release",
    highlights: [
      "Original Tour Buddy app: to-do lists, categories, a currency converter, and Bluetooth-based nearby chat.",
    ],
  },
];

export default function ChangelogPage() {
  return (
    <LegalLayout title="Changelog" updated="30 July 2026">
      <div className="space-y-10">
        {ENTRIES.map((entry) => (
          <section key={entry.version}>
            <div className="flex items-center gap-3">
              <span className="rounded-full bg-teal/10 px-3 py-1 text-sm font-bold text-teal-dark">
                v{entry.version}
              </span>
              <span className="text-sm text-ink-soft">{entry.date}</span>
            </div>
            <ul className="mt-4 list-disc space-y-2 pl-5">
              {entry.highlights.map((point) => {
                const text = typeof point === "string" ? point : point.text;
                const href = typeof point === "string" ? undefined : point.href;
                return (
                  <li key={text}>
                    {text}
                    {href && (
                      <>
                        {" "}
                        <a
                          href={href}
                          className="font-semibold text-teal underline hover:text-teal-dark"
                        >
                          {typeof point === "string" ? "" : point.linkLabel ?? "Download"}
                        </a>
                      </>
                    )}
                  </li>
                );
              })}
            </ul>
          </section>
        ))}
      </div>
    </LegalLayout>
  );
}
