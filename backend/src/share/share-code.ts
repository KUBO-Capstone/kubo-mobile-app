import { randomInt } from "crypto";

// Share link codes (database/migrations/017_share_links.sql): random, so a
// link cannot be guessed from another or counted.

export type ShareTargetType = 'listing' | 'profile';

export interface ShareTarget {
    type: ShareTargetType;
    id: number;
}

export const isShareTargetType = (value: unknown): value is ShareTargetType => value === 'listing' || value === 'profile';

const codeAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/** Characters in a code: 62^10 is about 8 * 10^17, far too many to guess. */
export const shareCodeLength = 10;

const codePattern = new RegExp(`^[A-Za-z0-9]{${shareCodeLength}}$`);

/** What a code looks like; anything else is not looked up. */
export const isShareCode = (value: string): boolean => codePattern.test(value);

/** A new random code, from the crypto generator (randomInt is unbiased). */
export const newShareCode = (): string =>
    Array.from({ length: shareCodeLength }, () => codeAlphabet[randomInt(codeAlphabet.length)]).join('');
