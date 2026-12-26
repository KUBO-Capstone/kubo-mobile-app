import { OAuth2Client } from "google-auth-library";
import type { User } from "#models/user.model";
import { normalizeNameCase } from "#utils/text-format";

// Sign in with Google: the app gets an ID token from Google's own sign-in
// on the phone and sends it here; this checks it really is Google's and
// decides which Kubo account it opens.
//
// The token's audience (`aud`) is the client ID it was issued for. The phone
// SDKs issue it for the *Web* client ID passed to them as serverClientId, so
// that is the ID GOOGLE_CLIENT_IDS has to hold; more than one (comma
// separated) lets a second Google Cloud project or a staging client in too.

/** What a verified token says about the person signing in. */
export interface GoogleIdentity {
    /** Google's stable account id. Never changes or gets reused, unlike email. */
    sub: string;
    email: string;
    emailVerified: boolean;
    /**
     * Google owns the address itself: a verified @gmail.com, or a Workspace
     * account (`hd`) on its own domain. For any other address Google only
     * checked it once, so it is no proof the person still controls it.
     */
    emailAuthoritative: boolean;
    firstName: string;
    lastName: string;
}

/** The token is not a genuine, current Google ID token for this app. */
export class GoogleTokenError extends Error {}

/** The token is genuine, but no account may be opened with it. */
export class GoogleAccountError extends Error {
    /** code: what the app should do about it, beyond showing the message. */
    constructor(message: string, readonly status: 403 | 409, readonly code?: 'terms_required') {
        super(message);
    }
}

/** The client IDs a token may be issued for, from GOOGLE_CLIENT_IDS. */
export const googleClientIds = (): string[] =>
    (process.env.GOOGLE_CLIENT_IDS ?? '').split(',').map((id) => id.trim()).filter(Boolean);

// users.first_name / last_name are varchar(50), email varchar(100).
const NAME_MAX = 50;
const EMAIL_MAX = 100;

/** The part of a verified token's payload that is read. */
export interface GoogleTokenClaims {
    sub?: string;
    email?: string;
    email_verified?: boolean | string;
    /** Workspace domain; absent for consumer accounts. */
    hd?: string;
    given_name?: string;
    family_name?: string;
    name?: string;
}

/** Checks the token with Google's certificates; the payload of a good one. */
export type TokenVerifier = (idToken: string, audience: string[]) => Promise<GoogleTokenClaims | undefined>;

let client: OAuth2Client | undefined;

// google-auth-library checks the RSA signature against Google's published
// certificates (fetched and cached), that iat/exp put the token inside its
// lifetime, that iss is accounts.google.com or https://accounts.google.com,
// and that aud is one of `audience`.
const verifyWithGoogle: TokenVerifier = async (idToken, audience) => {
    client ??= new OAuth2Client();
    const ticket = await client.verifyIdToken({ idToken, audience });
    return ticket.getPayload();
};

const clip = (text: string, max: number): string => text.trim().slice(0, max).trim();

/**
 * Verifies a Google ID token and reads who it is for. Throws
 * GoogleTokenError for anything that is not a genuine, current token issued
 * for one of `audience`. An empty `audience` is refused outright: without it
 * a token minted for any other app would pass.
 */
export async function verifyGoogleIdToken(
    idToken: string,
    audience: string[],
    verify: TokenVerifier = verifyWithGoogle,
): Promise<GoogleIdentity> {
    if (audience.length === 0) throw new GoogleTokenError('No Google client ID is configured');
    let claims: GoogleTokenClaims | undefined;
    try {
        claims = await verify(idToken, audience);
    } catch (error) {
        throw new GoogleTokenError(error instanceof Error ? error.message : String(error));
    }
    const sub = typeof claims?.sub === 'string' ? claims.sub.trim() : '';
    const email = typeof claims?.email === 'string' ? claims.email.trim().toLowerCase() : '';
    if (!sub) throw new GoogleTokenError('Token has no subject');
    if (!email) throw new GoogleTokenError('Token has no email');

    // Older tokens carried "true" as a string.
    const emailVerified = claims?.email_verified === true || claims?.email_verified === 'true';
    // Google's rule for when it is authoritative for an address:
    // https://developers.google.com/identity/gsi/web/guides/verify-google-id-token
    const hostedDomain = typeof claims?.hd === 'string' ? claims.hd.trim().toLowerCase() : '';
    const emailAuthoritative = emailVerified
        && (email.endsWith('@gmail.com') || (hostedDomain !== '' && email.endsWith(`@${hostedDomain}`)));
    // Google's names go through the same case rule as a typed sign-up
    // (text-format.ts); an email's local part is a handle, not a name, and
    // is kept as it is.
    let firstName = clip(normalizeNameCase(claims?.given_name ?? ''), NAME_MAX);
    let lastName = clip(normalizeNameCase(claims?.family_name ?? ''), NAME_MAX);
    if (!firstName) {
        // No given name (some Workspace accounts): use the full name, or the
        // email's local part, so the profile has something to show.
        const [first, ...rest] = (normalizeNameCase(claims?.name ?? '') || email.split('@')[0]).split(/\s+/);
        firstName = clip(first, NAME_MAX);
        if (!lastName) lastName = clip(rest.join(' '), NAME_MAX);
    }
    return { sub, email, emailVerified, emailAuthoritative, firstName, lastName };
}

/** Where Google sign-in reads and writes accounts. */
export interface GoogleUserStore {
    /** The live account already linked to this Google account. */
    findByGoogleSub(sub: string): Promise<User | undefined>;
    findByEmail(email: string): Promise<User | undefined>;
    /**
     * Links the Google account, clears the password and signs the account out
     * everywhere, in one step; the account as it is after. Undefined when
     * the user is linked to another Google account already.
     */
    linkGoogleSub(userId: number, sub: string): Promise<User | undefined>;
    /** A new Google-only account; undefined when another request created it first. */
    createGoogleUser(identity: GoogleIdentity): Promise<User | undefined>;
}

/**
 * Which account a verified Google identity opens:
 *  1. The account already linked to this Google account (by `sub`).
 *  2. Otherwise only a verified email may go further. An unverified one is
 *     refused: linking it would hand a stranger an existing account, and
 *     creating one with it would let someone claim an address they do not
 *     own, which the real owner's later sign-in would then land in.
 *  3. The account with that email, now linked to this Google account,
 *     unless it is linked to a different Google account already, or Google
 *     is not authoritative for the address (see emailAuthoritative). Then
 *     nothing proves the person owns that account, so they are sent to log
 *     in with its password instead of being let in.
 *     Linking ends the old password and every open session. Sign-up does
 *     not check that an email is the person's own, so the password may be a
 *     stranger's who signed up with this address first; Google has now
 *     proved whose it is. The owner can set a password again with Forgot
 *     password. `onLinked` runs right after, to drop live connections.
 *  4. Otherwise a new account, but only once the person has agreed to the
 *     Terms of Service and Privacy Policy (`acceptedTerms`). Until then
 *     the answer is a 403 with code 'terms_required': the app asks, then
 *     sends the same Google token again with the agreement.
 */
export async function resolveGoogleUser(
    identity: GoogleIdentity,
    store: GoogleUserStore,
    { acceptedTerms = false, onLinked }: { acceptedTerms?: boolean; onLinked?: (userId: number) => void } = {},
): Promise<User> {
    // Two first sign-ins at once both get past the lookups; the database's
    // unique indexes let one create the account, and the other goes round
    // once more and finds it.
    for (let attempt = 0; attempt < 2; attempt++) {
        const linked = await store.findByGoogleSub(identity.sub);
        if (linked) return linked;

        if (!identity.emailVerified) {
            throw new GoogleAccountError('Your Google account email is not verified. Verify it with Google, or sign up with email instead.', 403);
        }
        if (identity.email.length > EMAIL_MAX) {
            throw new GoogleAccountError('This Google account email is too long for Kubo. Sign up with email instead.', 403);
        }

        const existing = await store.findByEmail(identity.email);
        if (existing) {
            if (!identity.emailAuthoritative) {
                throw new GoogleAccountError('An account with this email already exists. Log in with your email and password.', 409);
            }
            const nowLinked = await store.linkGoogleSub(existing.user_id, identity.sub);
            if (nowLinked) {
                onLinked?.(nowLinked.user_id);
                return nowLinked;
            }
            // A unique-index clash means this Google account was just linked by
            // a request running alongside; the next round finds it by sub.
            if (await store.findByGoogleSub(identity.sub)) continue;
            throw new GoogleAccountError('This email is already linked to a different Google account. Log in with your email and password.', 409);
        }

        if (!acceptedTerms) {
            throw new GoogleAccountError('To create your Kubo account, please agree to the Terms of Service and Privacy Policy.', 403, 'terms_required');
        }
        const created = await store.createGoogleUser(identity);
        if (created) return created;
    }
    throw new GoogleAccountError('Could not finish signing in with Google. Please try again.', 409);
}
