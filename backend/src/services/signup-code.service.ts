import { randomInt, timingSafeEqual } from "crypto";

// Signing up with an email: a 6-digit code goes to the address first, and
// the account is made only once it is typed back, so nobody can open one
// under an address that is not theirs. Google sign-up needs none.
//
// The same rules as password reset codes (password-reset.service.ts): 15
// minutes, 5 wrong tries, and few codes an hour (middleware/rateLimiter.ts).
// There is no account to keep a code with yet, so codes stay in this
// process's memory: a restart forgets them and people ask for a new one, and
// several server instances would need a shared store, as the limits would.

export const SIGNUP_CODE_MINUTES = 15;
export const MAX_SIGNUP_CODE_ATTEMPTS = 5;
const TTL_MS = SIGNUP_CODE_MINUTES * 60_000;

/**
 * Whether signing up needs a code. Off unless SIGNUP_EMAIL_CODE is "true":
 * apps before 1.0.4 cannot ask for one, and turning it off again is the way
 * out when emails do not arrive.
 */
export const signupCodeRequired = (): boolean => process.env.SIGNUP_EMAIL_CODE?.trim().toLowerCase() === 'true';

const live = new Map<string, { code: string; expiresAt: number; wrongTries: number }>();

/** Makes a new code for the address, replacing any earlier one. */
export function createSignupCode(email: string, now = Date.now()): string {
    for (const [key, { expiresAt }] of live) if (now >= expiresAt) live.delete(key);
    const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
    live.set(email, { code, expiresAt: now + TTL_MS, wrongTries: 0 });
    return code;
}

/**
 * Whether [code] is the address's live code. A wrong one uses up a try. A
 * right one stays live until forgetSignupCode, so a sign-up that then fails
 * on our side can be sent again.
 */
export function checkSignupCode(email: string, code: string, now = Date.now()): boolean {
    const entry = live.get(email);
    if (!entry || now >= entry.expiresAt || entry.wrongTries >= MAX_SIGNUP_CODE_ATTEMPTS) return false;
    if (/^\d{6}$/.test(code) && timingSafeEqual(Buffer.from(code), Buffer.from(entry.code))) return true;
    entry.wrongTries++;
    return false;
}

/** Spends the address's code, once the account exists. */
export const forgetSignupCode = (email: string): void => { live.delete(email); };
