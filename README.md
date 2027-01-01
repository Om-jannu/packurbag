# Packurbag

Packurbag is a free, ad-free Android travel companion (no iOS version yet) — plan trips with itineraries, packing lists, and budgets, split trip costs with friends, get destination weather, translate on the go, connect with nearby travelers, and reach help fast with emergency SOS. Travel documents are encrypted on the phone and never uploaded. It is distributed on GitHub Releases, not the Play Store; the 1.7.0 download for most phones (64-bit ARM) is about 19 MB.

## Screenshots
<p>
  <img src="docs/screenshots/itinerary.png" alt="Itinerary tab of a sample Goa trip, with four activities over two days" width="200">
  <img src="docs/screenshots/packing.png" alt="Packing list using the Beach template, four of six items ticked" width="200">
  <img src="docs/screenshots/expenses.png" alt="Budget tab with four expenses in INR and USD against a 30000 INR budget" width="200">
  <img src="docs/screenshots/translator.png" alt="Translate screen converting English to French" width="200">
</p>

Captured on Android from a demo trip with sample data.

## Repo layout

This is a monorepo with three independent projects:

```
mobile/   Flutter app (released for Android; also runs locally on web/desktop)
server/   Node backend (Hono + MongoDB)
web/      Next.js marketing site
```

## Features

- **Account**: change your password, reset a forgotten one with one-time recovery codes (no email needed), and delete your account and all its data from Profile
- **Trips**: plan trips with destinations, dates, and a budget; viewable offline (a copy is kept on the phone)
- **Itinerary**: day-by-day activities per trip, with priority and location. Tap a place to open it in any maps app (searched as "place, destination"). Share the itinerary as a printable PDF built on the phone with the bundled Plus Jakarta Sans font, which covers Latin scripts; if a title or place uses other characters (Devanagari, Chinese and so on) the app warns before sharing and offers plain text instead. Share it as text or a calendar (`.ics`, all-day events) file through any app, or send it in a chat with a nearby traveler as a card they can save as their own trip. "Plan with AI" drafts a day-by-day plan from the destination, dates, budget and interests you enter, and "Import booking" turns pasted booking text into itinerary items. Both are drafts you review; nothing is saved until you tap Add. Items have a date only, no time of day
- **Packing lists**: checklists with quick-apply templates (Beach, Hiking, Business, General), and suggestions from the destination's weather by fixed rules (rain, cold, heat, snow). Trip days inside the 5-day forecast use the forecast; later days use today's weather and the card says "Based on current weather". Suggestions are only added when you tap them
- **Budget tracking**: log expenses in any currency, converted automatically. "Scan receipt" reads a receipt photo on the phone (ML Kit text recognition, bundled Latin model) and fills in the shop, total, date and currency where you haven't typed anything; the photo is attached as a receipt
- **Travel documents vault**: passport/visa/ticket/insurance references, stored only on-device and encrypted (AES-256, key kept in Android's Keystore through secure storage); never uploaded and excluded from Android backups and phone-to-phone transfer. Receipt photos attached to expenses are encrypted the same way. Photos and PDFs preview in the app (a PDF shows its first page as a thumbnail); other files open in whichever app handles that type. An entry can have an expiry date with a local reminder (default 30 days before, at 09:00); the notification shows only the entry's title and the date. When you add a photo, the app looks for an expiry date in it on the phone and offers it for you to confirm. Profile → Back up documents saves every entry and file into one password-protected `.pkbvault` file you keep yourself, and restores it on this or another phone (see [Document backup format](#document-backup-format))
- **Destination weather** and a **home currency snapshot** on the dashboard
- **Nearby Travelers**: opt-in discovery of other registered travelers by approximate location (about 1 km), with 1:1 chat, blocking and reporting
- **AI Travel Assistant**: destination-aware trip advice
- **Currency Converter** (with an offline cheat sheet from the last saved rates) and **Language Translation**
- **Trip recap** (days, activities done, spending by category against the budget, from saved rates, works offline) and a per-trip **entry checklist** of prompts to check against official sources
- **UPI screenshot to expense**: share a payment screenshot to Packurbag and the amount, payee, date and reference are read on the phone (ML Kit) into an expense form. Nothing is saved until you confirm; the screenshot is only kept, encrypted, as the receipt if you save
- **Budget alerts**: a private notification when a trip's spending reaches 80% and 100% of its budget (once each; a SnackBar if notifications are off)
- **Expense splitting**: you are always in the group as "You". Add people right in the expense form ("Split with": Everyone by default, a search sheet to choose people, "everyone except" for big groups, several names at once with commas, up to 50 people), new expenses are paid by You and split equally by default (or custom shares, edited in a sheet for more than 6 people), and a settle-up list in the budget currency reads from your side. Share the summary as text, with optional UPI request links if you save your own UPI ID. Removing a person keeps past expenses as they are (they show as removed in settle-up while they owe or are owed). Stored on the phone; expenses without an exchange rate are named, never guessed
- **Settling up and exports** (1.6.0): record payments against the settle-up list ("Mark as paid", partial payments allowed, undo and delete), so balances shrink as people pay; these records are your own note and Packurbag never checks them. Split an expense equally, by shares, by percent or by exact amounts, and record several people paying one expense. **Pay with UPI** (INR only, for a friend whose UPI ID you saved) opens your own UPI app with payee, amount and note filled in; you enter your own PIN there and then tell Packurbag whether you paid. Friends' UPI IDs stay on the phone. Share who owes whom as an image, export expenses as CSV or PDF, and share a spending story as text or PDF.
- **Payment requests** (1.6.0): from the split screen, *Send request* asks a nearby traveler you can chat with for money (the requester's UPI ID is included only if they switch it on, and the Pay button is INR only). The request shows up as a card in the chat, and older apps see it as plain text. The payer can pay in their own UPI app (Packurbag only opens the app with a `upi://pay` link, it never sends a UPI collect request and never learns whether a payment happened), say "I paid", or decline. Only the person who asked can confirm that the money arrived, or cancel; a screenshot or "I paid" is never proof. Open requests expire after 90 days and settled ones are deleted 90 days after they settle. **Alerts only appear while the app is open**: there is no background service, Firebase or push, so a closed app shows nothing until it is opened (a light refresh runs on start and resume, at most every 10 minutes). The Requests screen is in Profile and on the split screen
- **1.7.0 build notes**: the app no longer asks Android for photo, video, audio or file read permissions (documents stay in the app's own encrypted storage); the AI chat keeps the last 100 messages per conversation on the phone; the smaller download (about 19 MB instead of 40 MB for most phones) comes from compressed app files, so the installed app takes more room than the download
- **Forced update**: the app asks `GET /app-config` for the minimum supported version and shows an update-required screen below it. SOS, the emergency card, emergency numbers and the lost-phone card stay reachable, and an unreachable server never blocks the app
- **Offline phrasebook** (Translate tab, book icon): bundled travel phrases in French, Spanish, German, Italian, Portuguese, Turkish, Hindi and Japanese (greetings, getting around, food and drink, emergencies, health), shown with no connection and spoken with the phone's text-to-speech voice (needs that language's voice installed). Hindi and Japanese show a Latin-letter reading. The phrases are standard phrasebook wording written by an AI model and have not been checked by native speakers
- **Before you leave** checklist and **Time zone and jet lag** helper (trip menu): a per-trip tick-off list from a General, International or Domestic template, and home against destination time, with a built-in map of common destinations, a manual picker, and general (non-medical) jet-lag tips. Both stay on the phone and need no network
- **Lost-phone card** (Profile → Safety, also linked from the emergency card): your name, a phone or email and an optional reward note, encrypted on the phone and never uploaded. Android lets no app draw on the lock screen, so the card gives you a ready-made text to paste into the lock screen message in Settings
- **Trip countdown widget** (off by default; add it from Android's widget list): days to your next trip and an "Add expense" button. Both widgets are resizable, rounded, follow dark mode and show a preview and description in the picker. The app only writes the trip title and two day numbers for it; signing out clears it
- **Update notice**: the app is only distributed on GitHub Releases, so it checks itself. At most once a day it asks the public GitHub API whether a newer release exists (GitHub sees the phone's IP address like any website visit; nothing else is sent) and shows a banner with What's new, Download, Later and Skip this version. Download opens the right APK for the phone's CPU in the browser. **Install** (from 1.5.0, so it first helps 1.5.0 users update) downloads the APK from GitHub on request, checks the size, the SHA-256 digest GitHub publishes, the package name, a higher version code and the same signing certificate, then hands it to Android's installer, which always asks for confirmation. It needs the `REQUEST_INSTALL_PACKAGES` permission (the user allows "install unknown apps" for Packurbag), used only for this. Profile → Check for updates does it on demand
- **Safety tools** (Profile → Safety): an **emergency card** (blood type, allergies and similar, encrypted on the phone and never uploaded), a list of emergency numbers for a few countries from public listings (verify locally; the app does not contact emergency services), and a **safety check-in** timer that sounds an alert and opens the SOS screen if you don't tap "I'm OK". The check-in contacts no one by itself. Android battery saver, exact-alarm and full-screen limits can delay it
- **Emergency SOS**: countdown, slide-to-cancel, auto-dial your first emergency contact, then open a pre-filled SMS with your location once the call ends; one tap texts it to your other contacts. You can also open the SOS screen from a Quick Settings tile or a red SOS shortcut home-screen widget; both only open the screen, whose countdown and slide-to-cancel still apply. Add the tile and widget yourself from Android's menus

## Getting started

### Backend (`server/`)

```bash
cd server
npm install
```

Copy `server/.env.example` to `server/.env` and fill it in. It documents every variable:

| Variable | Required | Used for |
|---|---|---|
| `MONGO_URL` | Yes | MongoDB connection string (a free MongoDB Atlas cluster works) |
| `JWT_SECRET` | Yes | Signs access tokens. Generate one with `node -e "console.log(require('crypto').randomBytes(48).toString('hex'))"` |
| `PORT` | No | Defaults to 5000. Render sets its own. |
| `NODE_ENV` | No | Set `production` on Render. 500 responses then say "Internal server error" instead of the error text |
| `GROQ_API_KEY` | No | AI Travel Assistant and translation ([free key](https://console.groq.com/keys)) |
| `OPEN_EXCHANGE_RATES_APP_ID` | No | Currency conversion (free plan; rates are cached for an hour to stay within its monthly quota) |
| `WEATHER_API_KEY` | No | Destination weather (OpenWeatherMap free plan) |
| `MIN_APP_VERSION` | No | Lowest app version still allowed, in the form `1.4.0`. Empty or invalid means no minimum. Older apps see an update-required screen. Read on every request, so no restart is needed on Render after changing it |

The server refuses to start without the two required variables. Each optional feature returns a clear "not configured" message (HTTP 503) if its key is missing.

Run it:

```bash
npm run dev
```

`GET /weather/forecast?city=<name>` (added in 1.4.0) returns up to five daily summaries (`date`, `minC`, `maxC`, `rainChance`, `rainMm`, `condition`) from OpenWeatherMap's free 5-day forecast, in the city's own calendar days. It uses the same `WEATHER_API_KEY`; the existing `GET /weather` is unchanged.

`POST /trips` now also returns the new trip's id as `data._id`, and `POST /trips/:tripId/itinerary` accepts one item or an array of up to 50 (200 per trip). Messages can carry `type: "itinerary"` with a `payload` (an itinerary card, up to 40 KB and 100 items) next to the normal text; the server rebuilds the payload from a whitelist, and apps that don't know the type show the text.
`POST /ai/plan-trip` (destination, dates up to 14 days, budget, currency, up to 8 interests; 5 an hour per user) and `POST /ai/parse-booking` (pasted text up to 6000 characters; 10 an hour per user) call Groq, on top of the existing 20 an hour limit on `/ai`, and return drafts only. Both need `GROQ_API_KEY` (503 without it). The pasted booking text is not stored or logged.
`GET /app-config` (public, 60 requests per 10 minutes per IP, cached for 5 minutes) returns `{"success":true,"data":{"minAppVersion":"1.4.0"}}`, or `null` when `MIN_APP_VERSION` is not set. Apps 1.4.0 and older never call it. Deploy the server first, and set `MIN_APP_VERSION` only after that app release exists.

`GET /health` reports service status and MongoDB connectivity, for uptime checks and deploy health checks. `GET /ping` is a lighter keep-alive endpoint that doesn't touch the database.

`/split-requests` (1.6.0, all need sign-in): `POST /split-requests` (20 per 10 minutes per user) creates a request and its chat card, and a repeated `clientRequestId` returns the same request. `POST /split-requests/:id/transition` with `action` of `paid`, `decline`, `cancel` or `confirm` (60 per 10 minutes) moves it along; only the person asked can say paid or decline, and only the requester can confirm or cancel. `GET /split-requests` and `GET /split-requests/:id` (30 per minute, shared) list and read requests for the two people involved. Limits: amount up to 1,000,000.00, note 100 characters, trip name 80, at most 5 open requests per pair of people, 30 sent per user and 50 received per person. A request's optional UPI ID is stored on the request only (INR only) and shown only to the two people involved. `GET /messages/:otherUserId` is now limited to 30 a minute per user. Request cards cannot be created through `POST /messages`. No new environment variable is needed.

#### Tests

`npm test` runs the API tests against a throwaway in-memory MongoDB. The first run downloads the MongoDB binary (about 100 MB) into a local cache. Tests never use `MONGO_URL` from `.env`, so they can't touch a real database. To run them against a local MongoDB instead, set `TEST_MONGO_URL` (for example `mongodb://127.0.0.1:27017`): each test file then uses its own random `pkb_test_*` database and drops it at the end. `npm run typecheck` checks the tests too.

#### Deploying to Render (free plan)

Production runs on a free Render web service at `https://packurbag-server.onrender.com`. The settings, if you ever need to recreate it (**New → Web Service**, connect this repo):

| Setting | Value |
|---|---|
| Root directory | `server` |
| Build command | `npm ci --include=dev && npm run build` |
| Start command | `npm start` |
| Health check path | `/health` |
| Node version | 26, read from `server/.node-version` |
| Environment | `NODE_ENV=production` plus everything from the table above, set in the Render dashboard (never committed) |

With `NODE_ENV=production`, a plain `npm install` or `npm ci` skips devDependencies, including TypeScript, so the build would fail; `--include=dev` keeps them. Change these in the Render dashboard; this file can't change them.

**First deploy after 1.2.0.** When the server starts, it creates a 1-year TTL index on messages, so MongoDB deletes messages older than a year within about a minute. That can't be undone. Reports about or by a deleted account now expire 90 days after the deletion. No migration script is needed.

**First deploy of 1.6.0 (payment requests).** Deploy the server before the app. On start it creates the `splitrequests` collection's indexes (a TTL index on `expiresAt`, a unique partial index on `requesterId` + `clientRequestId`, and two query indexes) and a second TTL index on `messages.expiresAt`, which only affects payment request cards (other messages keep the 1-year rule). No migration script is needed and older apps keep working. `GET /messages/:otherUserId` is now limited to 30 requests a minute per user (the app polls at most about 15 a minute). Deleting an account also deletes its payment requests, on both sides.
**Limit of request alerts.** Alerts for payment requests are local notifications made by the app itself, and they fire only while the app is open (after a refresh on start or resume, or while a chat or the Requests screen is open). There is no background service, Firebase or push, so a closed or force-stopped app shows nothing until it is opened again.

Things to know about the free plan:

- **It sleeps after 15 minutes without traffic**, and the next request takes 30–60 seconds while it wakes up. The app waits long enough for that: it pings `/ping` as soon as it starts, so the server begins waking during the splash, and it shows a "Waking up the server" banner when a request takes more than a few seconds. To avoid the delay altogether, point a free cron service ([cron-job.org](https://cron-job.org) or [UptimeRobot](https://uptimerobot.com)) at `https://packurbag-server.onrender.com/ping` every 10–14 minutes. That's a one-time step the owner does in their own cron-job.org or UptimeRobot account; nothing in this repo sets it up. Render's free plan allows 750 instance-hours a month per workspace, and one service kept awake all month uses about 720–744 of them, so keep-alive only fits if this is the only free service you keep awake.
- **Outgoing SMTP (email) ports are blocked**, so any email has to be sent through an HTTPS API rather than SMTP.
- In-memory state (rate limits, the currency cache) resets on every deploy or restart. That's fine for a single instance.

#### Migrations

One-off scripts, each needed once for data saved before a change. Each does a dry run by default; add `-- --apply` to write. They use `MONGO_URL`, so check which database that points at first.

- `npm run migrate:coarsen-locations` rounds stored traveler locations to about 1 km.
- `npm run migrate:normalize-emails` lowercases stored emails. Two accounts whose emails differ only by case are listed and left alone for you to sort out by hand.
- `npm run migrate:move-trips` moves trips that are still stored inside user documents into their own `trips` collection, keeping their ids. The server also moves a user's trips on their next trip request, so this only cleans up the rest. Deploy the server first, then run the dry run, then `-- --apply`. It is safe to run while the server is up. Deploy at a quiet time: while Render switches over, the old instance can still save an edit to a trip the new instance has just moved, and that edit is lost.

#### Reviewing reports

Travelers can report someone from the chat screen. A report stores the reason, an optional note and a copy of the last 20 messages between the two. Nothing happens to the reported traveler automatically; reports wait in the `reports` collection for you to review by hand.

- `npm run reports` lists open reports, oldest first, with both travelers' usernames and emails, how many open reports the reported traveler has, the note and the messages. It changes nothing. When one of the travelers has deleted their account, the report shows them as `(deleted: <username>)` using the username copied at deletion time, and a "Deletes" line says when the report will be deleted automatically (90 days after the deletion).
- `npm run reports -- --resolve <report id>` marks a report as resolved once you've dealt with it.

Both use `MONGO_URL`, like the migrations. You can also browse the `reports` collection in MongoDB Atlas.

### Mobile app (`mobile/`)

Use Flutter 3.50.4 (the version CI and release builds use). Server and web need Node 26 (`server/.node-version`; CI uses Node 26 too).

```bash
cd mobile
flutter pub get
flutter run -d chrome
```

To run on an Android phone connected over USB against the backend on your computer, forward the phone's port 5000 to your computer, then run on the phone. The app's default `http://localhost:5000` then reaches your local server:

```bash
adb reverse tcp:5000 tcp:5000
flutter devices            # find the phone's device id
flutter run -d <device-id>
```

Point it at a different backend with:

```bash
flutter run --dart-define=API_BASE_URL=https://your-server
```

Run the tests (no device or server needed; requests are answered by a fake HTTP adapter):

```bash
flutter test
```

### Document backup format

Profile → Back up documents writes a `.pkbvault` file (code: `mobile/lib/data/vault_backup.dart`). The phone's own vault key is never written into it: entries and files are decrypted on the phone and sealed again under a key derived from the backup password. Integers are big-endian.

| Offset | Size | Field |
|---|---|---|
| 0 | 4 | Magic `PKBV` |
| 4 | 1 | Format version, `1` |
| 5 | 1 | KDF id, `1` = PBKDF2-HMAC-SHA256 |
| 6 | 4 | KDF iterations (written as 600000; readers accept 100000 to 5000000) |
| 10 | 16 | Random salt |
| 26 | 12 | Random AES-GCM nonce |
| 38 | n | AES-256-GCM ciphertext |
| 38+n | 16 | GCM tag |

- Key: PBKDF2-HMAC-SHA256 over the UTF-8 bytes of the password with the salt and iteration count, 32 bytes.
- The 38-byte header is the AES-GCM additional data, so changing any header byte fails authentication.
- Plaintext: a 4-byte manifest length, the manifest JSON (UTF-8), then every file's bytes back to back in manifest order.
- Manifest: `{"v":1,"createdAt":"<ISO 8601>","documents":[{"id","tripId","title","notes","expiryDate"?,"reminderLeadDays"?,"files":[{"name","mime","size"}]}]}`.
- A new salt and nonce are drawn for every export. A wrong password and a damaged file both fail the GCM check, so the app reports both as "Wrong password or damaged file".
- The whole file is encrypted in one piece in memory, so exports are limited to 64 MB of content and restores to 96 MB files.
- Restore adds entries and never replaces one already on the phone (matched by entry id). Entries for trips that aren't on the account go into a trip you pick, or are skipped.

### Marketing site (`web/`)

```bash
cd web
npm install
npm run dev
```

The site is deployed on Vercel's free plan at [packurbag.vercel.app](https://packurbag.vercel.app). It has a home page (with an install guide), a changelog and the privacy policy, which also covers the acceptable-use and SOS notices. The social preview image is generated at build time from `web/src/lib/og.tsx` using the bundled Plus Jakarta Sans font. `PRODUCT.md` and `DESIGN.md` at the repo root record the product facts and the visual design the site follows.

## CI/CD

- **`.github/workflows/ci.yml`** runs on every push, pull request and version tag: server type check and tests, web lint and build, and `flutter analyze` plus `flutter test`.
- **`.github/workflows/release.yml`** runs when you push a tag like `v1.2.0`. The tag must equal the `version:` in `mobile/pubspec.yaml` without the build number (for example `v1.2.0` for `1.2.0+3`); otherwise the build stops with an error before anything is built. It runs `flutter analyze` and `flutter test`, then builds signed per-CPU APKs and an AAB and attaches them to a GitHub Release: `packurbag.apk` is the 64-bit ARM build the website's download button links to, next to `packurbag-armeabi-v7a.apk` (older 32-bit phones), `packurbag-x86_64.apk` and `packurbag.aab`. Flutter gives the split APKs versionCode 1000+N, 2000+N and 4000+N (N is the `+build` number), so never publish a universal APK again: its lower versionCode can't install over them, and uninstalling first deletes the documents saved on the phone. It needs these repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`. If any are missing, the build stops rather than producing an APK signed with the wrong key.
- Both workflows pin Flutter 3.50.4 and Node 26. `release.yml` caches the Flutter SDK, pub packages and Gradle, builds with `--obfuscate --split-debug-info` (the symbol files are uploaded as the `android-debug-symbols` workflow artifact, not as release assets; keep them to read crash traces), and runs one release per ref at a time.
- Run release.yml once from the Actions tab (Run workflow) before pushing a new tag, to check the signed split-APK build without publishing.
- Releases are Android only. iOS would need a paid Apple Developer account to distribute.

## Project

- [Security policy](SECURITY.md): how to report a vulnerability privately.
- [Contributing](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md).
- [Discussions](https://github.com/Om-jannu/packurbag/discussions) for questions and ideas.
- [Changelog](https://packurbag.vercel.app/changelog): what is new in each release.

Releases are built and attested by GitHub Actions. You can check a downloaded file with `gh attestation verify packurbag.apk --repo Om-jannu/packurbag`.

## Contributing

1. Fork the repository.
2. Create a new branch (`git checkout -b feature`)
3. Make your changes
4. Commit your changes (`git commit -am 'Add new feature'`)
5. Push to the branch (`git push origin feature`)
6. Create a new Pull Request.

## License

MIT, see [LICENSE](LICENSE).
