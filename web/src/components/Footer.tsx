import Image from "next/image";
import Link from "next/link";
import { CONTACT_EMAIL, ISSUES_URL } from "@/lib/contact";
import { SPONSOR_URL } from "@/lib/links";

const link = "rounded px-1 py-1 font-semibold text-mist hover:text-white";

export default function Footer() {
  return (
    <footer className="bg-teal-dark text-mist">
      <div className="mx-auto flex max-w-6xl flex-col gap-8 px-5 py-12 sm:px-6 md:flex-row md:items-center md:justify-between">
        <div className="flex items-center gap-3">
          <Image src="/packurbag-logo.png" alt="" width={28} height={28} />
          <div>
            <p className="font-extrabold text-white">Packurbag</p>
            <p className="text-sm">&copy; {new Date().getFullYear()} Packurbag</p>
          </div>
        </div>
        <nav aria-label="Footer" className="flex flex-wrap gap-x-5 gap-y-2 text-sm">
          <Link href="/changelog" className={link}>
            Changelog
          </Link>
          <Link href="/privacy" className={link}>
            Privacy
          </Link>
          <a
            href={CONTACT_EMAIL ? `mailto:${CONTACT_EMAIL}` : ISSUES_URL}
            className={link}
          >
            Contact
          </a>
          <a href={SPONSOR_URL} target="_blank" rel="noopener noreferrer" className={link}>
            Sponsor
          </a>
        </nav>
      </div>
    </footer>
  );
}
