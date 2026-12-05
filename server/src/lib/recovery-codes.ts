import crypto from "crypto";

/** How many codes a user gets each time they generate a set. */
export const RECOVERY_CODE_COUNT = 8;

// No 0/O, 1/I/L or U, so codes survive being written down and read back.
// 30 symbols x 10 characters is about 49 bits per code. Combined with the
// reset endpoint's rate limits, guessing one is not practical.
const ALPHABET = "23456789ABCDEFGHJKMNPQRSTVWXYZ";
const CODE_LENGTH = 10;

function randomCode(): string {
  let code = "";
  for (let i = 0; i < CODE_LENGTH; i++) {
    code += ALPHABET[crypto.randomInt(ALPHABET.length)];
  }
  return code;
}

/** Uppercases and strips spaces/dashes, so "abcde-fghjk", "ABCDE FGHJK" and
 * "ABCDEFGHJK" are all the same code. */
export function normalizeRecoveryCode(input: string): string {
  return input.toUpperCase().replace(/[\s-]/g, "");
}

/** SHA-256 is enough here (unlike for passwords) because the codes are long
 * random values, not something a person chose. */
export function hashRecoveryCode(code: string): string {
  return crypto.createHash("sha256").update(normalizeRecoveryCode(code)).digest("hex");
}

/** Shown to the user as "ABCDE-FGHJK". */
function formatForDisplay(code: string): string {
  return `${code.slice(0, 5)}-${code.slice(5)}`;
}

export function generateRecoveryCodes(): { codes: string[]; hashes: string[] } {
  const raw = Array.from({ length: RECOVERY_CODE_COUNT }, randomCode);
  return { codes: raw.map(formatForDisplay), hashes: raw.map(hashRecoveryCode) };
}

export const PASSWORD_MIN_LENGTH = 8;
// bcrypt ignores everything after the first 72 bytes, so a longer password
// would give a false sense of security. Checked in bytes, not characters.
const PASSWORD_MAX_BYTES = 72;

/** Returns an error message, or null if [password] is acceptable. */
export function passwordProblem(password: unknown): string | null {
  if (typeof password !== "string" || password.length < PASSWORD_MIN_LENGTH) {
    return `Password must be at least ${PASSWORD_MIN_LENGTH} characters`;
  }
  if (Buffer.byteLength(password, "utf8") > PASSWORD_MAX_BYTES) {
    return "Password is too long (72 characters at most)";
  }
  return null;
}
