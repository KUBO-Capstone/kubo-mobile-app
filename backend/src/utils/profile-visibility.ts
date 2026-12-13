import type { ProfilePrivacy, User } from "#models/user.model";

// What a profile shows others when its owner has not chosen otherwise
// (users.profile_privacy, migration 015). The contact number is off until
// the owner turns it on; the rest is on. A key missing from a saved setting
// takes its value from here, so a setting added later starts out private
// only if it is listed false here.
export const defaultPrivacy: ProfilePrivacy = {
    public_profile: true,
    show_bio: true,
    show_contact_number: false,
    show_location: true,
    show_follow_lists: true,
};

const privacyKeys = Object.keys(defaultPrivacy) as (keyof ProfilePrivacy)[];

/** The account's settings, with every key filled in. */
export const readPrivacy = (saved: Partial<ProfilePrivacy> | null | undefined): ProfilePrivacy => {
    const privacy = { ...defaultPrivacy };
    for (const key of privacyKeys) {
        if (typeof saved?.[key] === 'boolean') privacy[key] = saved[key] as boolean;
    }
    return privacy;
};

/**
 * The settings a profile save sent, for merging over the saved ones: only
 * known keys, and only true or false. Anything else leaves that setting as
 * it is. Undefined when no settings were sent (Edit Profile sends none).
 */
export const sentPrivacy = (body: unknown): Partial<ProfilePrivacy> | undefined => {
    if (typeof body !== 'object' || body === null || Array.isArray(body)) return undefined;
    const sent = body as Record<string, unknown>;
    return Object.fromEntries(privacyKeys
        .filter((key) => typeof sent[key] === 'boolean')
        .map((key) => [key, sent[key]]));
};

// The parts of an address others may see: the town and what it is in.
// Never the barangay, ZIP code, street, landmark or map point.
const townOnly = (address: unknown) => {
    const { address_id, city_municipality, province, region } = (address ?? {}) as Record<string, unknown>;
    return { address_id, city_municipality, province, region };
};

// What someone other than the owner sees of a profile. An allowlist, so a
// column added to users later (or email, google_sub) never leaks by default.
// The privacy settings themselves go along, so the app can say "This
// profile is private" rather than show an empty page.
export const visibleProfile = (user: (User & { addresses?: unknown }) | undefined, viewerId?: number) => {
    if (!user) return undefined;
    const { password_hash: _passwordHash, ...safeUser } = user;
    if (viewerId === user.user_id) return { ...safeUser, profile_privacy: readPrivacy(user.profile_privacy) };

    const privacy = readPrivacy(user.profile_privacy);
    const visible: Record<string, unknown> = {
        user_id: user.user_id,
        first_name: user.first_name,
        last_name: user.last_name,
        role: user.role,
        is_verified: user.is_verified,
        profile_photo_url: user.profile_photo_url,
        profile_privacy: privacy,
    };
    if (!privacy.public_profile) return visible;

    visible.created_at = user.created_at;
    visible.business_name = user.business_name;
    visible.business_type = user.business_type;
    if (privacy.show_bio) visible.bio = user.bio;
    if (privacy.show_contact_number) visible.contact_number = user.contact_number;
    if (privacy.show_location) {
        // The typed town, and the town of each address (the app labels the
        // profile with the preferred one's).
        visible.location = user.location;
        visible.addresses = Array.isArray(user.addresses) ? user.addresses.map(townOnly) : [];
        visible.preferred_address_id = user.preferred_address_id;
    }
    return visible;
};
