import Footer from "./Footer";
import SiteHeader from "./SiteHeader";

export default function LegalLayout({
  title,
  updated,
  children,
}: {
  title: string;
  updated: string;
  children: React.ReactNode;
}) {
  return (
    <div className="flex min-h-screen flex-col bg-paper">
      <SiteHeader tone="light" />
      <main className="mx-auto w-full max-w-3xl flex-1 px-5 py-14 sm:px-6 md:py-20">
        <h1 className="text-balance text-4xl font-extrabold leading-tight tracking-[-0.03em] text-teal-dark md:text-5xl">
          {title}
        </h1>
        <p className="mt-3 text-sm text-ink-soft">Last updated {updated}</p>
        <div className="mt-10 space-y-8 text-base leading-7 text-ink">{children}</div>
      </main>
      <Footer />
    </div>
  );
}
