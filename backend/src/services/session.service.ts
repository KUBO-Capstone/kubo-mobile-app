import { LegalModel } from "#models/legal.model";
import { User, UserModel } from "#models/user.model";
import { signToken, TokenPayload, verifyToken } from "#utils/token";

// Sessions are signed tokens (utils/token.ts) that the server keeps no list
// of. To revoke them anyway, each user has a token_version: every token
// carries the version it was issued under, and only tokens with the current
// one are accepted. A password change raises it (UserModel.updatePassword),
// which signs out every device at once; deleting the account does too.

/** Whether a genuine token is still good: the account exists and has not revoked its sessions since. */
export async function isSessionCurrent(payload: TokenPayload): Promise<boolean> {
    const version = await UserModel.tokenVersion(payload.sub);
    return version !== undefined && version === payload.ver;
}

/** A bearer token's payload if it is still good, or undefined: forged, expired, revoked or a deleted account. */
export async function authenticateSession(token: unknown): Promise<TokenPayload | undefined> {
    const payload = typeof token === 'string' && token ? verifyToken(token) : undefined;
    return payload && (await isSessionCurrent(payload)) ? payload : undefined;
}

/** The user id a bearer token signs in as, or undefined: forged, expired, revoked or a deleted account. */
export async function authenticate(token: unknown): Promise<number | undefined> {
    return (await authenticateSession(token))?.sub;
}

/**
 * What login, sign-up, Google sign-in and GET /auth/me answer with: the
 * user's own row (no password hash), a fresh token, whether they still have
 * to accept the current Terms and Privacy Policy (the app then asks before
 * anything else), and whether the account has a password at all (a
 * Google-only one does not).
 *
 * `tokenVersion` is the session version that was just proved: read with the
 * password hash that matched (login) or carried by the token that was
 * checked (GET /auth/me). Signing with that rather than the version now
 * means a password change in between leaves the new token as dead as the
 * old ones. Left out (sign-up, Google sign-in), the current version is used.
 */
export async function signedInAnswer(user: User, tokenVersion?: number): Promise<Record<string, unknown>> {
    const { password_hash: passwordHash, ...ownRow } = user;
    const [token, needsLegalAcceptance] = await Promise.all([
        tokenVersion === undefined ? issueSessionToken(user) : signToken(user.user_id, user.role, tokenVersion),
        LegalModel.needsAcceptance(user.user_id),
    ]);
    return { ...ownRow, token, needs_legal_acceptance: needsLegalAcceptance, has_password: passwordHash !== '' };
}

/** A token at the account's current session version, for a user who just signed up or in with Google. */
export async function issueSessionToken(user: { user_id: number; role: string }): Promise<string> {
    const version = await UserModel.tokenVersion(user.user_id);
    if (version === undefined) throw new Error(`Cannot sign in user ${user.user_id}: the account is gone`);
    return signToken(user.user_id, user.role, version);
}
