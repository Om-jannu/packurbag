import { Download } from "lucide-react";
import { APK_URL, RELEASES_URL } from "@/lib/links";

const steps = [
  {
    title: "Download the APK",
    body: "Open the download on your Android phone. Your browser may warn that this type of file can harm your device. Choose Download anyway; the file comes straight from the project's GitHub Releases page.",
  },
  {
    title: "Open the file and allow the install",
    body: "Tap the downloaded file. Android asks whether your browser (or Files app) may install apps. Open Settings from that prompt and switch on Allow from this source, then go back.",
  },
  {
    title: "If Play Protect warns you, choose Install anyway",
    body: "Packurbag is not on the Play Store, so Google Play Protect may say it has not seen the app before or flag it as an unknown app. Tap More details, then Install anyway.",
  },
  {
    title: "Open Packurbag",
    body: "Create an account and start a trip. You can switch Allow from this source back off in Settings once it is installed. Later, the app tells you when a newer version is out. If you allow installs from Packurbag, it can download the update, check its checksum and signature, and hand it to Android, which asks you to confirm. Nothing installs by itself.",
  },
];

export default function InstallGuide() {
  return (
    <section id="install" aria-labelledby="install-title" className="bg-white py-20 md:py-28">
      <div className="mx-auto grid max-w-6xl gap-12 px-5 sm:px-6 lg:grid-cols-[0.8fr_1.2fr] lg:gap-20">
        <div>
          <h2
            id="install-title"
            className="max-w-[12ch] text-balance text-4xl font-extrabold leading-[1.05] tracking-[-0.03em] text-teal-dark md:text-5xl"
          >
            Install it in four steps.
          </h2>
          <p className="mt-5 max-w-[40ch] text-lg leading-relaxed text-ink-soft">
            Android only. The scary-looking warnings are normal for an app
            installed outside the Play Store.
          </p>
          <a
            href={APK_URL}
            className="mt-8 inline-flex items-center gap-2.5 rounded-full bg-teal-dark px-7 py-3.5 font-extrabold text-white transition hover:bg-teal"
          >
            <Download size={20} aria-hidden="true" />
            Download for Android
          </a>
          <p className="mt-5 max-w-[44ch] text-sm leading-relaxed text-ink-soft">
            The download is the 64-bit ARM build (about 19 MB in 1.7.0), which
            fits almost every Android phone from the last eight years or so. An older 32-bit phone
            needs <code className="font-semibold">packurbag-armeabi-v7a.apk</code> from the{" "}
            <a
              href={RELEASES_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="font-bold text-teal underline underline-offset-4 hover:text-teal-dark"
            >
              releases page
            </a>
            .
          </p>
        </div>
        <ol className="space-y-0 border-t-2 border-teal-dark">
          {steps.map((s, i) => (
            <li key={s.title} className="grid grid-cols-[3.25rem_1fr] gap-4 border-b border-teal/20 py-6">
              <span
                aria-hidden="true"
                className="flex h-12 w-12 items-center justify-center rounded-full bg-amber text-xl font-extrabold text-teal-dark"
              >
                {i + 1}
              </span>
              <div>
                <h3 className="text-xl font-extrabold text-teal-dark">{s.title}</h3>
                <p className="mt-2 max-w-[56ch] text-base leading-relaxed text-ink-soft">{s.body}</p>
              </div>
            </li>
          ))}
        </ol>
      </div>
    </section>
  );
}
