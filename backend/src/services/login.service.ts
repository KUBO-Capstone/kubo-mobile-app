// What the login form is told when it does not get in. It says which part
// is wrong, so someone who typed a new address is not sent to hunt for a
// password that never existed. That does tell whether an email is on Kubo,
// as registering does ("already registered"); the login limits
// (middleware/rateLimiter.ts) keep that slow.

export const NO_ACCOUNT = 'There is no Kubo account with that email. Check the spelling, or create an account.';
export const GOOGLE_ONLY = 'This account signs in with Google. Tap Continue with Google, or set a password with Forgot password.';
export const WRONG_PASSWORD = 'Wrong password. Try again, or tap Forgot password.';

/** Why a login is refused, or undefined when it may go in. */
export function loginRefusal(user: { password_hash: string } | undefined, passwordMatches: boolean): string | undefined {
    if (!user) return NO_ACCOUNT;
    if (passwordMatches) return undefined;
    // Made with Google and never given a password (models/user.model.ts).
    return user.password_hash === '' ? GOOGLE_ONLY : WRONG_PASSWORD;
}
