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
- Itinerary: day-by-day activities with priority and location.
- Packing lists: checklists with templates (Beach, Hiking, Business, General).
- Budget tracking: expenses in any currency, converted automatically. Receipt photos are encrypted on-device.
- Travel documents vault: passport, visa, ticket and insurance references, stored only on the device, encrypted with AES-256, key in Android's Keystore, never uploaded, excluded from Android backups and phone-to-phone transfer.
- Destination weather and a home currency snapshot on the dashboard.
- Nearby Travelers: opt-in, approximate location (about 1 km), 1:1 chat, blocking and reporting.
- AI Travel Assistant: destination-aware trip advice.
- Currency Converter and Language Translation.
- Emergency SOS: countdown, slide-to-cancel, auto-dials the first emergency contact, then opens a pre-filled SMS with location; one tap texts the other contacts.

Caveats that limit claims:
- "Works offline" is only supported for viewing trips (a local copy) and the on-device document vault. Weather, currency conversion, translation, AI assistant and nearby travelers need a connection. Word offline claims accordingly.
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
