/** Project contact email, shown on the privacy and terms pages. Set this
 * once the project Gmail address exists. While it's null, those pages link
 * to GitHub Issues instead, so they never show an address nobody reads. */
export const CONTACT_EMAIL: string | null = null;

export const ISSUES_URL = "https://github.com/Om-jannu/packurbag/issues";

const linkClass = "font-semibold text-teal underline hover:text-teal-dark";

export function ContactLink() {
  if (CONTACT_EMAIL) {
    return (
      <a href={`mailto:${CONTACT_EMAIL}`} className={linkClass}>
        {CONTACT_EMAIL}
      </a>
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
