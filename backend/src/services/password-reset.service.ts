import { createHmac, randomInt } from "crypto";
import { resetCodeSecret } from "#utils/token";

// Forgot password: a 6-digit code goes to the account's email, and typing it
// back proves the person can read that inbox.
//
// Six digits are only safe because guessing is held down: a code lasts 15
// minutes and takes 5 wrong tries, and how often one can be asked for is
// limited (middleware/rateLimiter.ts). The database keeps a hash keyed with
// a secret from AUTH_SECRET, so a copy of the table alone gives no code
// away. The database compares the hashes; how long that takes says nothing
// useful, as a guesser cannot work out the hash of a guess without the secret.

export const RESET_CODE_MINUTES = 15;
export const MAX_RESET_ATTEMPTS = 5;

/** Where codes are kept; models/password-reset.model.ts. */
export interface PasswordResetStore {
    /** Keeps [codeHash] as the account's only live code. */
    save(userId: number, codeHash: string, ttlSeconds: number): Promise<void>;
    /**
     * Whether [codeHash] is the live code's, in one step with the counting:
     * a wrong one uses up a try, a right one none. False, without counting,
     * once there is no live code or [maxAttempts] wrong tries were made.
     */
    tryCode(userId: number, codeHash: string, maxAttempts: number): Promise<boolean>;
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
    const codeHash = hashCode(userId, code);
    if (!(await store.tryCode(userId, codeHash, MAX_RESET_ATTEMPTS))) return false;
    return store.setPassword(userId, codeHash, await hash());
}

/**
 * Whether [code] is the account's live code, without spending it: the app
 * checks the code first and asks for the new password after. Only wrong
 * codes use up tries, so checking the right one never locks it out.
 */
export async function checkResetCode(userId: number, code: string, store: PasswordResetStore): Promise<boolean> {
    return store.tryCode(userId, hashCode(userId, code), MAX_RESET_ATTEMPTS);
}
