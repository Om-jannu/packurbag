import { Hono } from "hono";
import bcrypt from "bcrypt";
import User from "../models/userSchema";
import RefreshToken from "../models/refreshTokenSchema";
import { hashToken, ROTATION_GRACE_MS } from "../lib/tokens";
import { issueTokenPair, revokeAllSessions } from "../lib/sessions";
import { hashRecoveryCode, passwordProblem } from "../lib/recovery-codes";
import { emailIsTaken, findUserByEmail, isValidEmail, normalizeEmail } from "../lib/email";
import { readJson } from "../lib/validation";
import { DUMMY_PASSWORD_HASH } from "../lib/password-timing";
import type { LoginBody, RegisterBody, ResetPasswordBody } from "../types/requests";
import { rateLimitByIp, SlidingWindowCounter, tooManyRequests } from "../middleware/rate-limit";

export const authRoutes = new Hono();

authRoutes.use("/register", rateLimitByIp({ limit: 5, windowMs: 60 * 60 * 1000 }));
authRoutes.use("/login", rateLimitByIp({ limit: 10, windowMs: 15 * 60 * 1000 }));

// Failed attempts per email, independent of IP — the per-IP limit above can
// be dodged by rotating IPs (or spoofing headers), this one can't. Only
// failures count, and a successful login clears the count, so the owner
// isn't locked out by their own typos once they get it right.
const failedLoginsByEmail = new SlidingWindowCounter({ limit: 10, windowMs: 15 * 60 * 1000 });

authRoutes.use("/reset-password", rateLimitByIp({ limit: 10, windowMs: 15 * 60 * 1000 }));

// Failed recovery-code attempts per email. Tighter than login: there's no
// legitimate reason to get a code wrong many times in a row.
const failedResetsByEmail = new SlidingWindowCounter({ limit: 5, windowMs: 15 * 60 * 1000 });

authRoutes.post("/register", async (c) => {
  const { username, password, userEmail } = await readJson<RegisterBody>(c);
  const name = typeof username === "string" ? username.trim() : "";
  if (!name || name.length > 50) {
    return c.json({ success: false, message: "Username must be 1 to 50 characters" }, 400);
  }
  const email = typeof userEmail === "string" ? normalizeEmail(userEmail) : "";
  if (!isValidEmail(email)) {
    return c.json({ success: false, message: "Enter a valid email address" }, 400);
  }
  const problem = passwordProblem(password);
  if (problem) {
    return c.json({ success: false, message: problem }, 400);
  }
  try {
    // This does tell a caller that the email has an account. That's the
    // usual trade-off for a clear sign-up error; /register is limited to 5
    // attempts per IP per hour, which keeps it from being used to scan.
    if (await emailIsTaken(email)) {
      return c.json({ success: false, message: "An account with this email already exists" }, 409);
    }
    const newUser = new User({ username: name, userEmail: email, password });
    await newUser.save();
    const tokens = await issueTokenPair(newUser.id);
    return c.json({ success: true, message: "User registered successfully", ...tokens });
  } catch (error) {
    // Two sign-ups with the same email at the same moment: the unique
    // index rejects the second one.
    if ((error as { code?: number }).code === 11000) {
      return c.json({ success: false, message: "An account with this email already exists" }, 409);
    }
    console.error("Registration error:", error);
    return c.json({ success: false, message: "Registration failed" }, 500);
  }
});

authRoutes.post("/login", async (c) => {
  const { userEmail, password } = await readJson<LoginBody>(c);
  // Must be plain strings: an object such as {"$ne": null} would otherwise
  // reach findOne() as a query operator and match an arbitrary account.
  if (typeof userEmail !== "string" || typeof password !== "string" || !userEmail || !password) {
    return c.json({ success: false, message: "Email and password are required" }, 400);
  }
  const emailKey = normalizeEmail(userEmail);
  const retryAfter = failedLoginsByEmail.retryAfterSeconds(emailKey);
  if (retryAfter > 0) return tooManyRequests(c, retryAfter);
  try {
    const user = await findUserByEmail(userEmail);
    const passwordMatches = user
      ? await user.comparePassword(password)
      : await bcrypt.compare(password, DUMMY_PASSWORD_HASH);

    if (user && passwordMatches) {
      failedLoginsByEmail.reset(emailKey);
      const userData = user.toObject();
      delete (userData as { password?: string }).password;
      delete (userData as { recoveryCodeHashes?: string[] }).recoveryCodeHashes;
      delete (userData as { blockedUserIds?: unknown }).blockedUserIds;
      const tokens = await issueTokenPair(user.id);
      return c.json({ success: true, message: "Login successful", data: userData, ...tokens });
    } else {
      failedLoginsByEmail.record(emailKey);
      // 400, not 401: the app treats any 401 as an expired session and
      // would try /refresh first. The account routes answer a wrong
      // password with 400 for the same reason. Both the current and older
      // app versions show this message from the error response.
      return c.json({ success: false, message: "Incorrect Password or Email" }, 400);
    }
  } catch {
    return c.json({ success: false, message: "Login failed" }, 500);
  }
});

interface RefreshBody {
  refreshToken: string;
}

authRoutes.post("/refresh", async (c) => {
  const { refreshToken } = await readJson<RefreshBody>(c);
  if (typeof refreshToken !== "string" || !refreshToken) {
    return c.json({ success: false, message: "refreshToken is required" }, 400);
  }

  try {
    const tokenHash = hashToken(refreshToken);
    const stored = await RefreshToken.findOne({ tokenHash });

    if (!stored) {
      return c.json({ success: false, message: "Invalid refresh token" }, 401);
    }

    if (stored.revokedAt) {
      if (stored.replacedByHash) {
        const userId = stored.userId.toString();
        const now = Date.now();
        // The app may never have received the response that rotated this
        // token (a dropped connection or a Render cold start), so it retries
        // with the old one. Shortly after the rotation that is allowed once
        // more, but only while the token it was rotated into is still
        // unused. If that one was already used, two holders have the same
        // session, which means theft.
        if (now - stored.revokedAt.getTime() < ROTATION_GRACE_MS && stored.expiresAt.getTime() > now) {
          // The unused successor is revoked so only one session chain stays
          // alive. It is marked as replaced, so presenting it later gets the
          // theft response. An app that lost the response never stored it,
          // so if it turns up, someone else also held the old token.
          const successor = await RefreshToken.findOneAndUpdate(
            { tokenHash: stored.replacedByHash, revokedAt: null },
            { revokedAt: new Date() }
          );
          if (successor) {
            const tokens = await issueTokenPair(userId);
            const newHash = hashToken(tokens.refreshToken);
            await RefreshToken.updateOne({ _id: successor._id }, { replacedByHash: newHash });
            stored.replacedByHash = newHash;
            await stored.save();
            return c.json({ success: true, message: "Token refreshed", ...tokens });
          }
        }
        // An already-rotated token being presented again means it was
        // either replayed or stolen — kill every session for this user.
        await revokeAllSessions(userId);
      }
      // Otherwise it was ended on purpose (logout, password change or
      // reset). Other devices still holding such a token must not trigger
      // the theft response above, or changing your password on one phone
      // would log you out of that same phone as soon as another one tried
      // to refresh.
      return c.json(
        { success: false, message: "Session revoked — please log in again" },
        401
      );
    }

    if (stored.expiresAt.getTime() < Date.now()) {
      return c.json({ success: false, message: "Refresh token expired" }, 401);
    }

    const userId = stored.userId.toString();
    const tokens = await issueTokenPair(userId);
    stored.revokedAt = new Date();
    stored.replacedByHash = hashToken(tokens.refreshToken);
    await stored.save();

    return c.json({ success: true, message: "Token refreshed", ...tokens });
  } catch (error) {
    console.error("Error refreshing token:", error);
    return c.json({ success: false, message: "Error refreshing token" }, 500);
  }
});

authRoutes.post("/logout", async (c) => {
  const { refreshToken } = await readJson<RefreshBody>(c);
  if (typeof refreshToken === "string" && refreshToken) {
    await RefreshToken.updateOne(
      { tokenHash: hashToken(refreshToken) },
      { revokedAt: new Date() }
    );
  }
  // Always succeed — whether or not the token existed, the client's job is done.
  return c.json({ success: true, message: "Logged out" });
});

// Resets a forgotten password with one of the user's recovery codes. The
// code is used up, and every existing session is logged out, so anyone who
// had access to the account loses it.
authRoutes.post("/reset-password", async (c) => {
  const { userEmail, recoveryCode, newPassword } = await readJson<ResetPasswordBody>(c);
  if (typeof userEmail !== "string" || !userEmail || typeof recoveryCode !== "string" || !recoveryCode) {
    return c.json({ success: false, message: "Email and recovery code are required" }, 400);
  }
  const problem = passwordProblem(newPassword);
  if (problem) {
    return c.json({ success: false, message: problem }, 400);
  }
  const emailKey = normalizeEmail(userEmail);
  const retryAfter = failedResetsByEmail.retryAfterSeconds(emailKey);
  if (retryAfter > 0) return tooManyRequests(c, retryAfter);

  // Same message whether the email or the code is wrong, so this can't be
  // used to find out which emails have accounts.
  const rejected = () => {
    failedResetsByEmail.record(emailKey);
    return c.json({ success: false, message: "Email or recovery code is incorrect" }, 400);
  };

  try {
    const codeHash = hashRecoveryCode(recoveryCode);
    // Removing the hash in the same query that matches it means a code can
    // only ever be used once, even if two requests arrive together.
    const account = await findUserByEmail(userEmail);
    if (!account) return rejected();
    const user = await User.findOneAndUpdate(
      { _id: account._id, recoveryCodeHashes: codeHash },
      { $pull: { recoveryCodeHashes: codeHash } },
      { returnDocument: "after" }
    );
    if (!user) return rejected();

    user.password = newPassword as string; // hashed by the pre-save hook
    await user.save();
    await revokeAllSessions(user.id);
    failedResetsByEmail.reset(emailKey);
    failedLoginsByEmail.reset(emailKey);
    return c.json({
      success: true,
      message: "Password reset. Log in with your new password.",
      recoveryCodesRemaining: user.recoveryCodeHashes.length,
    });
  } catch (error) {
    console.error("Error resetting password:", error);
    return c.json({ success: false, message: "Couldn't reset your password" }, 500);
  }
});
