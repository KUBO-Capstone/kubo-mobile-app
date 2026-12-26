// Philippine mobile numbers, saved as "+639171234567". The app asks for the
// 10 digits after +63 (frontend/lib/core/utils/ph_mobile_number.dart, keep
// the two in step); older versions of it send what was typed, usually
// "09171234567", which is taken too.

/** [value] as "+639171234567", or null when it is not a mobile number. */
export function normalizePhMobileNumber(value: string): string | null {
    const match = /^(?:\+?63|0)?(9\d{9})$/.exec(value.replace(/[\s()-]/g, ''));
    return match ? `+63${match[1]}` : null;
}
