# Packurbag

Packurbag is your travel companion — plan trips with itineraries, packing lists, and budgets, get destination weather, translate on the go, connect with nearby travelers, and reach help fast with emergency SOS.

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
- **Itinerary**: day-by-day activities per trip, with priority and location
- **Packing lists**: checklists with quick-apply templates (Beach, Hiking, Business, General)
- **Budget tracking**: log expenses in any currency, converted automatically
- **Travel documents vault**: passport/visa/ticket/insurance references, stored only on-device and encrypted (AES-256, key kept in Android's Keystore through secure storage); never uploaded and excluded from Android backups and phone-to-phone transfer. Receipt photos attached to expenses are encrypted the same way. Photos and PDFs preview in the app (a PDF shows its first page as a thumbnail); other files open in whichever app handles that type
- **Destination weather** and a **home currency snapshot** on the dashboard
- **Nearby Travelers**: opt-in discovery of other registered travelers by approximate location (about 1 km), with 1:1 chat, blocking and reporting
- **AI Travel Assistant**: destination-aware trip advice
- **Currency Converter** and **Language Translation**
- **Emergency SOS**: countdown, slide-to-cancel, auto-dial your first emergency contact, then open a pre-filled SMS with your location once the call ends; one tap texts it to your other contacts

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

The server refuses to start without the two required variables. Each optional feature returns a clear "not configured" message (HTTP 503) if its key is missing.

Run it:

```bash
npm run dev
```

`GET /health` reports service status and MongoDB connectivity, for uptime checks and deploy health checks. `GET /ping` is a lighter keep-alive endpoint that doesn't touch the database.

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
| Node version | 22, read from `server/.node-version` |
| Environment | `NODE_ENV=production` plus everything from the table above, set in the Render dashboard (never committed) |

With `NODE_ENV=production`, a plain `npm install` or `npm ci` skips devDependencies, including TypeScript, so the build would fail; `--include=dev` keeps them. Change these in the Render dashboard; this file can't change them.

**First deploy after 1.2.0.** When the server starts, it creates a 1-year TTL index on messages, so MongoDB deletes messages older than a year within about a minute. That can't be undone. Reports about or by a deleted account now expire 90 days after the deletion. No migration script is needed.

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

Use Flutter 3.44.8 (the version CI and release builds use).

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
- Run release.yml once from the Actions tab (Run workflow) before pushing a new tag, to check the signed split-APK build without publishing.
- Releases are Android only. iOS would need a paid Apple Developer account to distribute.

## Contributing

1. Fork the repository.
2. Create a new branch (`git checkout -b feature`)
3. Make your changes
4. Commit your changes (`git commit -am 'Add new feature'`)
5. Push to the branch (`git push origin feature`)
6. Create a new Pull Request.

## License

MIT, see [LICENSE](LICENSE).
