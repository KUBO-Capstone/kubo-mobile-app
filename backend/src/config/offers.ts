// Limits on offers that are product decisions rather than code; set them in
// backend/.env to change them without a release.

const DEFAULT_MAX_OFFER_WITHDRAWALS = 2;

/**
 * How many times one person may withdraw an offer or counter-offer in one
 * listing's thread (a buyer on a listing, a seller with that buyer). Once
 * they are used up, the offer on the table can only be accepted or declined
 * by the other side, so nobody can keep withdrawing and re-offering to spam
 * the other person with notifications. MAX_OFFER_WITHDRAWALS_PER_LISTING,
 * default 2; 0 turns withdrawing off.
 */
export function maxOfferWithdrawals(): number {
    const raw = process.env.MAX_OFFER_WITHDRAWALS_PER_LISTING;
    if (raw === undefined || raw.trim() === '') return DEFAULT_MAX_OFFER_WITHDRAWALS;
    const value = Number(raw);
    return Number.isInteger(value) && value >= 0 ? value : DEFAULT_MAX_OFFER_WITHDRAWALS;
}
