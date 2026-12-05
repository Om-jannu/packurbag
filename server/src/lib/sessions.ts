import RefreshToken from "../models/refreshTokenSchema";
import { generateRefreshToken, hashToken, signAccessToken, REFRESH_TOKEN_TTL_MS } from "./tokens";

export interface TokenPair {
  accessToken: string;
  refreshToken: string;
}

/** Starts a new session: a short-lived access token plus a refresh token
 * stored (hashed) so it can be rotated or revoked later. */
export async function issueTokenPair(userId: string): Promise<TokenPair> {
  const accessToken = signAccessToken(userId);
  const refreshToken = generateRefreshToken();
  await RefreshToken.create({
    userId,
    tokenHash: hashToken(refreshToken),
    expiresAt: new Date(Date.now() + REFRESH_TOKEN_TTL_MS),
  });
  return { accessToken, refreshToken };
}

/** Logs the user out everywhere by revoking every refresh token. Access
 * tokens already issued stay valid until they expire (15 minutes at most). */
export async function revokeAllSessions(userId: string): Promise<void> {
  await RefreshToken.updateMany({ userId, revokedAt: null }, { revokedAt: new Date() });
}
