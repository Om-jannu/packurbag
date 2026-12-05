import User from "../models/userSchema";

/** Emails are stored trimmed and lowercased, so "Maya@Mail.com" and
 * "maya@mail.com" are the same account. */
export function normalizeEmail(email: string): string {
  return email.trim().toLowerCase();
}

// Deliberately simple: something@something.tld, no spaces. Real validation
// would need to send an email, which this app doesn't do.
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

export function isValidEmail(email: string): boolean {
  return email.length <= 254 && EMAIL_PATTERN.test(email);
}

// Case-insensitive match (strength 2 ignores case but not accents).
const CASE_INSENSITIVE = { locale: "en", strength: 2 } as const;

/** Finds a user by email, ignoring case.
 *
 * New accounts are stored lowercase, so the first, indexed lookup finds
 * them. Accounts created before emails were normalized may be stored with
 * capitals, so a miss falls back to a case-insensitive query. That fallback
 * can't use the index; `npm run migrate:normalize-emails` lowercases the
 * old rows so it's rarely needed. */
export async function findUserByEmail(email: string) {
  const normalized = normalizeEmail(email);
  const exact = await User.findOne({ userEmail: normalized });
  if (exact) return exact;
  return User.findOne({ userEmail: normalized }).collation(CASE_INSENSITIVE);
}

export async function emailIsTaken(email: string): Promise<boolean> {
  const existing = await User.exists({ userEmail: normalizeEmail(email) }).collation(CASE_INSENSITIVE);
  return existing !== null;
}
