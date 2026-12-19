import { createHmac, randomInt, timingSafeEqual } from "crypto";
import { resetCodeSecret } from "#utils/token";

// Forgot password: a 6-digit code goes to the account's email, and typing it
// back proves the person can read that inbox.
//
// Six digits are only safe because guessing is held down: a code lasts 15
// minutes and takes 5 tries, and how often one can be asked for is limited
// (middleware/rateLimiter.ts). The database keeps a hash keyed with a
// secret from AUTH_SECRET, so a copy of the table alone gives no code away.

export const RESET_CODE_MINUTES = 15;
export const MAX_RESET_ATTEMPTS = 5;

/** Where codes are kept; models/password-reset.model.ts. */
export interface PasswordResetStore {
    /** Keeps [codeHash] as the account's only live code. */
    save(userId: number, codeHash: string, ttlSeconds: number): Promise<void>;
    /** Uses up one try; the live code's hash, or undefined with none left to try. */
    takeAttempt(userId: number, maxAttempts: number): Promise<string | undefined>;
    /** Gives back the try a right code used to be checked; see [checkResetCode]. */
    returnAttempt(userId: number): Promise<void>;
    /** Spends the code and sets the password; false if the code was already spent. */
    setPassword(userId: number, codeHash: string, passwordHash: string): Promise<boolean>;
}

// Bound to the account, so the same digits hash differently for each.
const hashCode = (userId: number, code: string): string =>
    createHmac('sha256', resetCodeSecret()).update(`${userId}:${code}`).digest('hex');

/** Makes a new code for the account, replacing any earlier one. */
export async function createResetCode(userId: number, store: PasswordResetStore): Promise<string> {
    const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
    await store.save(userId, hashCode(userId, code), RESET_CODE_MINUTES * 60);
    return code;
}

/**
 * Sets the password if [code] is the account's live code. [hash] is only
 * run for a right code, so wrong guesses cost no password hashing.
 */
export async function resetPassword(
    userId: number,
    code: string,
    hash: () => Promise<string>,
    store: PasswordResetStore,
): Promise<boolean> {
    const stored = await tryCode(userId, code, store);
    if (!stored) return false;
    return store.setPassword(userId, stored, await hash());
}

/**
 * Whether [code] is the account's live code, without spending it: the app
 * checks the code first and asks for the new password after. A wrong code
 * uses up a try as in [resetPassword]; a right one gives its try back, so
 * checking it never leaves the right code locked out.
 */
export async function checkResetCode(userId: number, code: string, store: PasswordResetStore): Promise<boolean> {
    if (!(await tryCode(userId, code, store))) return false;
    await store.returnAttempt(userId);
    return true;
}

/** Uses up a try; the stored hash when [code] is right. */
async function tryCode(userId: number, code: string, store: PasswordResetStore): Promise<string | undefined> {
    const stored = await store.takeAttempt(userId, MAX_RESET_ATTEMPTS);
    if (!stored) return undefined;
    const expected = Buffer.from(stored, 'hex');
    const actual = Buffer.from(hashCode(userId, code), 'hex');
    if (expected.length !== actual.length || !timingSafeEqual(expected, actual)) return undefined;
    return stored;
}
