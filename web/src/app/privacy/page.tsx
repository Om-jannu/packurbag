import type { Metadata } from "next";
import LegalLayout from "@/components/LegalLayout";
import { ContactLink } from "@/lib/contact";

export const metadata: Metadata = {
  title: "Privacy Policy",
  description: "How Packurbag collects, uses, and protects your data.",
};

function H2({ children }: { children: React.ReactNode }) {
  return <h2 className="text-lg font-bold text-teal-dark">{children}</h2>;
}

export default function PrivacyPage() {
  return (
    <LegalLayout title="Privacy Policy" updated="January 2027">
      <section>
        <p>
          Packurbag (&ldquo;we&rdquo;, &ldquo;our&rdquo;, &ldquo;the app&rdquo;) is a trip-planning
          app. This page explains what data we collect, why, and how it&apos;s handled.
        </p>
      </section>

      <section>
        <H2>Account data</H2>
        <p className="mt-2">
          When you register, we store your username, email address, and a securely hashed
          password (we never store your password in plain text). This is used solely to sign
          you in and identify your data.
        </p>
      </section>

      <section>
        <H2>Trip data</H2>
        <p className="mt-2">
          Trips, itineraries, packing lists, budgets, and expenses you create are stored against
          your account so they sync across your own devices. We don&apos;t sell or share this
          data with advertisers.
        </p>
        <p className="mt-2">
          This data, and the rest of your account data, is stored in a hosted database (MongoDB
          Atlas). The app does not encrypt it separately. Only your travel documents, your
          emergency card and your lost-phone card are encrypted by the app on your phone, and
          they are never uploaded. By default, MongoDB Atlas encrypts stored data at rest with
          its cloud provider&apos;s disk encryption (AES-256) and protects connections to the
          database with TLS in transit. The app adds no extra encryption on top for this data.
        </p>
        <p className="mt-2">
          The app also keeps a copy of your trips stored on your phone, in the app&apos;s private
          storage and separately for each account, so you can view them without a connection.
          This copy is excluded from Android&apos;s cloud backup and phone-to-phone transfer.
          Signing out keeps it for your next sign-in, and deleting your account deletes it.
        </p>
      </section>

      <section>
        <H2>Location &amp; Nearby Travelers</H2>
        <p className="mt-2">
          Location sharing for the Nearby Travelers feature is opt-in and off by default. When
          you turn it on, we store an approximate location, rounded to about 1 km, never your
          exact position. Other opted-in travelers see your username and a rounded distance
          (for example &ldquo;About 3 km away&rdquo;), not your location. If you haven&apos;t
          opened the app&apos;s Nearby screen for 7 days, you stop appearing to others until
          you do. Turning the feature off removes you from discovery immediately and deletes
          the stored location.
        </p>
        <p className="mt-2">
          Only travelers who have opted in can be sent a new message. Messages you send to
          other travelers are stored on our servers to show your conversation history.
          Messages are deleted automatically one year after they&apos;re sent.
        </p>
        <p className="mt-2">
          Chat messages are not end-to-end encrypted. They travel over HTTPS and are stored on
          our servers, and the person who runs Packurbag can technically read them. If you report
          a traveler, a person reads the last 20 messages between you, as described below. Split
          requests and itineraries you send in a chat are messages too. Please don&apos;t use
          chat for anything very private.
        </p>
        <p className="mt-2">
          You can block a traveler from the chat screen. They can&apos;t message you any more,
          and neither of you sees the other in Nearby Travelers. You can unblock them in
          Profile → Blocked travelers.
        </p>
        <p className="mt-2">
          You can also report a traveler from the chat screen. A report stores the reason you
          pick, any note you add, and a copy of the last 20 messages between you, so a person
          can review what happened. Reports are reviewed by hand by the maintainer; nothing
          happens to the reported traveler automatically. A report, including its copy of the
          messages, is kept after it has been reviewed. If your account or the reported
          traveler&apos;s account is deleted, reports you filed or that were filed about you
          are kept until 90 days after either account is deleted, whichever comes first, then
          deleted automatically, together with a copy of the deleted traveler&apos;s username
          and the copied messages. Reports between two existing accounts don&apos;t expire.
        </p>
      </section>

      <section>
        <H2>Split requests</H2>
        <p className="mt-2">
          In a split screen you can ask a nearby traveler you can chat with to pay you their share.
          A request contains your username and theirs, the amount and currency, an optional note
          and trip name you choose to include, and, only if you switch it on, your UPI ID (INR
          requests only). It appears as a card in your chat. Only the two people involved can see
          it. Your UPI ID is stored with the request and is not put in the chat message.
        </p>
        <p className="mt-2">
          Only the person who asked can confirm that the money arrived, or cancel the request.
          The person asked can say they paid, or decline. Saying &ldquo;I paid&rdquo; is not
          proof, and Packurbag does not check it. No payment data passes through Packurbag: we
          don&apos;t handle, see or process any payment, and we never send a UPI collect request.
          Packurbag only opens a UPI payment link in the UPI app on your own phone, which you
          choose, and you enter your own PIN there. We can&apos;t tell whether a payment went
          through.
        </p>
        <p className="mt-2">
          A request is kept for 90 days after it is settled (confirmed, declined or cancelled),
          or 90 days after it was created if it is never settled, and is then deleted
          automatically, together with its chat card. Deleting your account deletes your requests
          on both sides. If you report a traveler, the copy of the last 20 messages can include a
          request card&apos;s text.
        </p>
        <p className="mt-2">
          Friends&apos; UPI IDs you save for Pay with UPI, and the payments you record in the
          settle-up list, stay on your phone and are not uploaded. Alerts about requests are
          notifications made by the app on your phone, and they appear only while the app is
          open.
        </p>
      </section>

      <section>
        <H2>Travel documents</H2>
        <p className="mt-2">
          Passport, visa, ticket, and insurance references you save, and any photos attached to
          them or to expenses, are stored only in the app&apos;s private storage on your own
          device. They are never uploaded to our servers and are excluded from Android&apos;s
          cloud backup and from phone-to-phone transfer, so they aren&apos;t restored if you
          move to a new phone or reinstall the app. The photos, files, titles, and notes are encrypted on the device with a key
          kept in your phone&apos;s secure storage. When you share an entry, the app makes a
          temporary decrypted copy for the app you share it with and deletes it shortly after.
        </p>
      </section>

      <section>
        <H2>Third-party services</H2>
        <p className="mt-2">
          Some features send data to other services. Requests go through our backend, so these
          services see our server rather than your device, and API keys never ship in the app:
        </p>
        <ul className="mt-2 list-disc space-y-1 pl-5">
          <li>
            Groq, for the AI travel assistant and translation. Your chat messages, text you
            translate, and, if you pick a trip in the assistant, that trip&apos;s destination,
            dates, budget and first few itinerary items are sent to Groq to generate a reply. The same
            applies to the trip planner (the destination, dates, budget and interests you enter) and
            to booking text you paste to import: both are sent to Groq to produce a draft, and the
            pasted text isn&apos;t stored or logged by our server. We don&apos;t store chat or
            translation history on our servers. The app keeps your assistant chats on your
            phone, separately for each account, and deletes them when you delete your account.
          </li>
          <li>OpenWeatherMap, for destination weather. It receives the city or coordinates being looked up.</li>
          <li>Open Exchange Rates, for currency conversion. It receives no personal data.</li>
        </ul>
        <p className="mt-2">
          An itinerary you send in a chat is a message like any other: it is stored on our servers
          and deleted after a year. Reading receipts and passport expiry dates from a photo
          happens on your phone, and your emergency card stays on your phone,
          encrypted and never uploaded.
        </p>
        <p className="mt-2">
          Once a day the app asks GitHub whether a newer version exists. GitHub sees your
          phone&apos;s IP address, like any website visit; nothing else is sent, and we receive
          nothing.
        </p>
        <p className="mt-2">
          When you tap Install in the app, it downloads the update file from GitHub, which sees
          your phone&apos;s IP address, and checks it before handing it to Android, which asks you
          to confirm. The app asks for Android&apos;s &quot;install unknown apps&quot; permission
          (REQUEST_INSTALL_PACKAGES) for this and nothing else. When it opens, the app also asks our
          server which is the lowest version still supported. That request carries no account
          data, and our server sees your IP address as it does for any request.
        </p>
        <p className="mt-2">
          If you share a UPI payment screenshot to Packurbag, the amount and payee are read on
          your phone and the screenshot is not uploaded. It is only kept, encrypted, if you save the
          expense with it as a receipt.
        </p>
        <p className="mt-2">
          Our backend runs on Render and stores data in MongoDB Atlas. The Emergency SOS feature
          doesn&apos;t send anything to our servers: it uses your phone to call your saved
          contact and open a text message with your location.
        </p>
      </section>

      <section>
        <H2>Your choices</H2>
        <p className="mt-2">
          You can edit or delete your trips, packing items, expenses, and documents at any time
          from within the app, and turn location sharing off whenever you like.
        </p>
        <p className="mt-2">
          To delete your account, go to Profile → Delete account in the app and enter your
          password. This immediately and permanently deletes your account, all of your trips,
          itineraries, packing lists and expenses, your stored location, every chat message you
          sent or received (on both sides of the conversation), your block list, and the travel documents, receipt photos and copy of your trips saved
          on that phone. Reports you filed or that were filed about you are kept for 90 days
          after your account is deleted, then deleted automatically. If you can&apos;t sign
          in any more, contact us
          using the details below and we&apos;ll delete it for you.
        </p>
      </section>

      <section>
        <H2>Using Packurbag</H2>
        <p className="mt-2">
          You&apos;re responsible for the information you enter and for keeping your sign-in
          details and recovery codes safe. Don&apos;t harass other travelers, impersonate
          someone, or try to reach another person&apos;s account or data. We may suspend accounts
          that do. You can block or report a traveler from the chat screen.
        </p>
      </section>
      <section>
        <H2>Emergency SOS is not a substitute for emergency services</H2>
        <p className="mt-2">
          SOS can call a saved contact and share your location. It is not connected to
          emergency services (911, 112, 100) and must never be your only way of getting help.
        </p>
      </section>
      <section>
        <H2>Third-party data and no warranty</H2>
        <p className="mt-2">
          Weather, currency, translation and the AI assistant come from third-party providers,
          so check anything safety-critical with official sources. Packurbag is provided
          &ldquo;as is&rdquo;, without warranties, and we aren&apos;t liable for losses from using it,
          to the extent the law allows. If this policy changes, the date above changes with it.
        </p>
      </section>
      <section>
        <H2>Contact</H2>
        <p className="mt-2">
          Questions about this policy, or need help deleting your account? Reach us{" "}
          <ContactLink />.
        </p>
      </section>
    </LegalLayout>
  );
}
