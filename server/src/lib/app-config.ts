// Public app settings that can change without a new app release.

const VERSION_PATTERN = /^\d{1,4}\.\d{1,4}\.\d{1,4}$/;

let warnedAboutBadValue = false;

/** The oldest app version still allowed, from the MIN_APP_VERSION env var,
 * or null when it is unset or not in the form 1.4.0. Read on every call so
 * tests (and a restart-free env change on some hosts) see the current value.
 * A bad value is ignored, with one warning that does not print the value. */
export function readMinAppVersion(): string | null {
  const raw = process.env.MIN_APP_VERSION?.trim();
  if (!raw) return null;
  if (VERSION_PATTERN.test(raw)) return raw;
  if (!warnedAboutBadValue) {
    warnedAboutBadValue = true;
    console.warn("MIN_APP_VERSION is set but is not in the form 1.4.0; ignoring it");
  }
  return null;
}
