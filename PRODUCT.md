# Product
<!-- impeccable:product-schema 1 -->

Provenance: the user could not be interviewed in this session. Answers marked "user-confirmed defaults" were pre-approved by the user in the task brief. Everything else comes from README.md and the repository.

## Platform
web

(The surface being designed is the Packurbag marketing site in `web/`. The product it promotes is a native-style Flutter app released for Android only.)

## Users
User-confirmed defaults: Android travelers who plan trips, build packing lists, track budgets, keep travel documents, and need the app to keep working without a connection. The site's visitor is deciding whether to install the app.

## Product Purpose
Packurbag is a travel companion: plan trips with itineraries, packing lists and budgets, get destination weather, translate on the go, connect with nearby travelers, and reach help fast with emergency SOS.

Success (user-confirmed default): the visitor downloads the APK from https://github.com/Om-jannu/packurbag/releases/latest/download/packurbag.apk.

## Positioning
User-confirmed defaults, in order of emphasis:
1. Free with no ads.
2. Travel documents are encrypted on the phone and never uploaded.
3. Works offline.

Secondary: emergency SOS, and opt-in nearby travelers.

## Operating Context
- Distribution is Android only, through GitHub Releases (`packurbag.apk` is the 64-bit ARM build). No iOS release; do not imply one.
- The site is deployed on Vercel's free plan at packurbag.vercel.app. Everything must stay free: no paid services or APIs.
- The backend runs on a free Render plan and is not to be shown publicly. Do not put the server URL on the site. The Terms and Status pages are being removed for this reason.
- Contact: omjannu2002@gmail.com.

## Capabilities and Constraints
Only claim what README.md supports:
- Account: change password, reset with one-time recovery codes (no email needed), delete the account and all its data from Profile.
- Trips: destinations, dates, budget; a copy is kept on the phone so trips can be viewed offline.
- Itinerary: day-by-day activities with priority and location (date only, no time of day). Tap a place to open a maps app. Share as text, .ics calendar file or printable PDF built on the phone (plain text offered if the PDF font lacks the script), or send as a card in chat to a nearby traveler. "Plan with AI" and "Import booking" produce drafts the user reviews before anything is saved.
- Packing lists: checklists with templates (Beach, Hiking, Business, General).
- Budget tracking: expenses in any currency, converted automatically. Receipt photos are encrypted on-device. "Scan receipt" fills fields on the phone and asks the user to check them.
- Travel documents vault: passport, visa, ticket and insurance references, stored only on the device, encrypted with AES-256, key in Android's Keystore, never uploaded, excluded from Android backups and phone-to-phone transfer. Optional expiry date with a local reminder (title and date only). Expiry dates are read from photos on the phone. A password-protected `.pkbvault` backup file is made and kept by the user (AES-256-GCM); it is not uploaded.
- Destination weather and a home currency snapshot on the dashboard. Packing suggestions come from fixed rules on the forecast (5 days) or current weather; they are added only when tapped.
- Nearby Travelers: opt-in, approximate location (about 1 km), 1:1 chat, blocking and reporting.
- AI Travel Assistant: destination-aware trip advice.
- Currency Converter (offline cheat sheet from the last saved rates) and Language Translation.
- Trip recap and entry checklist (prompts to check against official sources, not rules for any country).
- Update notice: once a day the app asks GitHub (public API) whether a newer release exists and offers a banner with release notes and a Download button that opens the right APK in the browser. Profile has a manual "Check for updates" row. From 1.5.0 an Install button downloads the APK from GitHub on request, verifies it, and Android always asks the user to confirm (permission REQUEST_INSTALL_PACKAGES, used only for this). Nothing installs by itself. GitHub sees the phone's IP address like any website visit; nothing else is sent.
- Minimum version: the app asks our server (`/app-config`) for the lowest supported version and shows an update-required screen below it. It never blocks SOS or the emergency screens and fails open if the server is unreachable.
- UPI screenshot to expense (read on the phone, nothing saved until confirmed), budget alerts at 80% and 100%, expense splitting that includes the user ("You"), where people are added right in the expense form (search, everyone-except, several names at once, up to 50) with settle-up, a shareable summary and optional UPI request links (own UPI ID stays on the phone), before-you-leave checklist, time zone and jet-lag helper, lost-phone card (encrypted, on the phone) and a resizable trip countdown home-screen widget (off until the user adds it).
- Settling up (1.6.0): record payments against the settle-up list (the user's own record, never checked by Packurbag), split equally, by shares, percent or exact amounts, several people paying one expense, share who owes whom as an image, export expenses as CSV or PDF, and share a spending story. "Pay with UPI" (INR, friend's saved UPI ID) only opens the user's own UPI app; the user enters their own PIN there and tells Packurbag whether they paid.
- Payment requests (1.6.0): a split request sent to a nearby traveler in chat. It contains the names involved, amount, an optional note and trip name, and optionally the requester's UPI ID (INR only). Only the person who asked can confirm the money arrived. No payment data passes through Packurbag. Alerts for requests are local notifications that fire only while the app is open; there is no background service or push. Do not claim real-time alerts.
- Offline phrasebook in eight languages, written by an AI model and not yet checked by native speakers. Do not claim native-verified phrases.
- 1.7.0: the download is about 19 MB for most phones (64-bit ARM); the installed app takes more room than the download. No photo, video, audio or file read permissions. In-app Install (1.5.0 onward) checks size, SHA-256 digest, package name, version code and signing certificate.
- Home page blocks (1.7.0 refresh): "Split trip costs with friends" (Pay with UPI only opens the user's own UPI app; Packurbag never moves or confirms money; a screenshot or "I paid" is never proof) and "Stays on your phone" (on-device vs sent).
- Safety: emergency card encrypted on the phone and never uploaded; emergency numbers for a few countries from public listings, to verify locally; safety check-in timer with an alarm that opens the SOS screen (can be delayed by Android battery and alarm limits, contacts no one).
- SOS can also be opened from a Quick Settings tile or home-screen widget the user adds; it only opens the screen with its countdown.
- Emergency SOS: countdown, slide-to-cancel, auto-dials the first emergency contact, then opens a pre-filled SMS with location; one tap texts the other contacts.

Privacy facts (what leaves the phone):
- Sent to our server and on to Groq (AI provider): AI assistant messages, translator text, trip planner inputs (destination, dates, budget, interests) and pasted booking text. Planner and booking text are not stored or logged by the server.
- Sent to our server: the minimum-version check on launch (no account data, IP only). Sent to GitHub: the APK download when the user taps Install.
- Sent to our server: itinerary cards sent in chat (stored like any message, deleted after a year).
- On the phone only: UPI screenshot reading, split data, lost-phone card, phrasebook, documents and receipt photos, the vault backup file, receipt and expiry-date scanning, emergency card, check-in, entry checklist, trip recap, reminders.
- Sent to our server: split requests (names, amount, note, trip name, optional UPI ID), seen by the two people involved, kept 90 days after they settle (or 90 days after creation if never settled), then deleted. No payment is made or seen by Packurbag.
- Friends' UPI IDs saved for Pay with UPI, recorded payments and exports stay on the phone.
- Not sent anywhere: SOS tile, widget and check-in contact no one. Packurbag does not contact emergency services.

Caveats that limit claims:
- "Works offline" is only supported for viewing trips (a local copy) and the on-device document vault. Weather, currency conversion, translation, AI assistant, the AI planner and booking import, and nearby travelers need a connection. Cheat sheet, recap, checklist, emergency card work offline. Word offline claims accordingly.
- The free backend sleeps after 15 minutes idle; first request may take 30-60 seconds. Do not promise instant server responses.
- Messages are deleted after one year (TTL index).
- Stack: keep Next.js 16, React 19, Tailwind 4 (existing codebase). Current routes: home, screens, changelog, privacy.

## Brand Commitments
User-confirmed defaults:
- Palette stays: teal #075e72, teal-dark #043a47, amber #f9a624, coral #ef533a.
- Font stays: Plus Jakarta Sans.
- Logo stays: `web/public/packurbag-logo.png`.
- Layout and visual world are free to change.

## Evidence on Hand
- Real app screens exist only as coded mockups in `web/src/components/mocks/` (home, trips, trip detail, nearby, chat, SOS, translate, currency, AI assistant, profile, login, register, splash). No photographs of the app on a device.
- A real changelog page and privacy page exist in `web/src/app/`.
- Absent, and not to be fabricated: testimonials, user counts, download counts, ratings, press, awards, store listings, pricing tiers.

## Product Principles
1. Lead with the three trust claims (free and ad-free, documents encrypted on the phone, works offline), stated plainly and no stronger than the README allows.
2. Every claim must be true and checkable against the repository; qualify the offline claim honestly.
3. One primary action: download the Android APK. Be clear that it is Android only.
4. Show the real product through the app's own screens, not stock imagery.
5. Keep the infrastructure private and the site free to host.

## Accessibility & Inclusion
No product-specific standard was stated. Visitors are travelers who may be on mobile web with slow or metered connections; keep pages light and legible on small screens. Default to WCAG AA contrast and keyboard access.
