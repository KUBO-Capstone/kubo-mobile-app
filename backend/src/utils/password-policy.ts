// What a new password must have. Checked on sign-up and on a password
// change; the app shows the same list as a live checklist under the field
// (frontend/lib/core/utils/password_policy.dart), so keep the two in step.
// Existing passwords are not re-checked at login.

export const PASSWORD_MIN_LENGTH = 8;
// scrypt runs over the whole password; this keeps one request cheap.
export const PASSWORD_MAX_LENGTH = 128;

export interface PasswordRule {
    key: 'length' | 'uppercase' | 'lowercase' | 'number' | 'special';
    // Reads as "Password must have ..." in an error.
    requirement: string;
    test: (password: string) => boolean;
}

export const PASSWORD_RULES: readonly PasswordRule[] = [
    { key: 'length', requirement: `at least ${PASSWORD_MIN_LENGTH} characters`, test: (p) => [...p].length >= PASSWORD_MIN_LENGTH },
    { key: 'uppercase', requirement: 'an uppercase letter', test: (p) => /\p{Lu}/u.test(p) },
    { key: 'lowercase', requirement: 'a lowercase letter', test: (p) => /\p{Ll}/u.test(p) },
    { key: 'number', requirement: 'a number', test: (p) => /\p{N}/u.test(p) },
    // Anything that is not a letter, a digit or a space: ! @ # _ - and so on.
    { key: 'special', requirement: 'a special character (e.g. ! @ # $)', test: (p) => /[^\p{L}\p{N}\s]/u.test(p) },
];

/** The rules [password] breaks, in the order the app lists them. */
export function unmetPasswordRules(password: string): PasswordRule[] {
    return PASSWORD_RULES.filter((rule) => !rule.test(password));
}

/** Why [password] cannot be used, or null when it can. */
export function passwordPolicyError(password: string): string | null {
    if ([...password].length > PASSWORD_MAX_LENGTH) {
        return `Password must be at most ${PASSWORD_MAX_LENGTH} characters`;
    }
    const unmet = unmetPasswordRules(password);
    if (unmet.length === 0) return null;
    const parts = unmet.map((rule) => rule.requirement);
    const list = parts.length === 1 ? parts[0] : `${parts.slice(0, -1).join(', ')} and ${parts[parts.length - 1]}`;
    return `Password must have ${list}`;
}
