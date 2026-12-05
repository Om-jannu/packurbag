// A bcrypt hash with no matching plaintext, compared against on every login
// attempt for an email that doesn't exist. That way a nonexistent-user
// response takes the same bcrypt-compare time as a wrong-password one.
// Without it, an attacker could time /login responses to learn which emails
// are registered before trying a credential-stuffing attack.
//
// It's a literal instead of `bcrypt.hashSync(...)` at import time because a
// cost-12 hash takes a noticeable moment on Render's free 0.1 CPU, and that
// was added to every cold start. It must stay cost 12, the same as
// SALT_ROUNDS in models/userSchema.ts, or the timing would no longer match.
// Generated once with:
//   node -e "require('bcrypt').hash('not-a-real-password',12).then(console.log)"
export const DUMMY_PASSWORD_HASH = "$2b$12$8pT3Qnu2kH8VKL9y/kYvZeb5kJ189L8FcB7UUDJ3jQDwIMtxIVb5W";
