/** Contact email, shown on the privacy and terms pages. If it's ever set to
 * null, those pages fall back to linking GitHub Issues, so they never show an
 * address nobody reads. */
export const CONTACT_EMAIL: string | null = "omjannu2002@gmail.com";

export const ISSUES_URL = "https://github.com/Om-jannu/packurbag/issues";

const linkClass = "font-semibold text-teal underline hover:text-teal-dark";

/** Completes a sentence like "Reach us ...", so the email case starts with
 * "at" and the fallback with "by opening an issue on". */
export function ContactLink() {
  if (CONTACT_EMAIL) {
    return (
      <>
        at{" "}
        <a href={`mailto:${CONTACT_EMAIL}`} className={linkClass}>
          {CONTACT_EMAIL}
        </a>
      </>
    );
  }
  return (
    <>
      by opening an issue on{" "}
      <a href={ISSUES_URL} className={linkClass} target="_blank" rel="noopener noreferrer">
        GitHub
      </a>
    </>
  );
}
