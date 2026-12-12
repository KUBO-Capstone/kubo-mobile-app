import { test } from "node:test";
import assert from "node:assert/strict";
import type { User } from "#models/user.model";
import { readPrivacy, sentPrivacy, visibleProfile } from "#utils/profile-visibility";

const address = {
    address_id: 7,
    region: 'Region III',
    province: 'Nueva Ecija',
    city_municipality: 'Cabanatuan City',
    barangay: 'Sumacab Este',
    zip_code: '3100',
    street_details: '12 Rizal St.',
    landmark: 'Near the chapel',
    latitude: 15.48,
    longitude: 120.97,
};

const account = (privacy: unknown): User & { addresses: unknown[] } => ({
    user_id: 5,
    first_name: 'Ana',
    last_name: 'Reyes',
    email: 'ana@example.com',
    password_hash: 'scrypt$hash',
    contact_number: '09171234567',
    location: 'Cabanatuan City',
    business_name: 'Reyes Farm',
    business_type: 'Rice',
    profile_privacy: privacy as User['profile_privacy'],
    role: 'farmer',
    preferred_address_id: 7,
    is_verified: false,
    profile_photo_url: null,
    bio: 'Rice and onions.',
    created_at: '2026-01-02T00:00:00.000Z',
    addresses: [address],
});

test('a profile that never saved its settings hides the contact number and nothing else', () => {
    const seen = visibleProfile(account(undefined), 9)!;
    assert.equal(seen.contact_number, undefined);
    assert.equal(seen.bio, 'Rice and onions.');
    assert.equal(seen.location, 'Cabanatuan City');
    assert.deepEqual(seen.profile_privacy, {
        public_profile: true, show_bio: true, show_contact_number: false, show_location: true, show_follow_lists: true,
    });
});

test('the old four-key default no longer shows the number once a key is missing, but a saved true does', () => {
    // Rows migration 015 left alone carry all five keys; this one chose to show it.
    const shown = visibleProfile(account({ public_profile: true, show_bio: true, show_contact_number: true, show_location: true, show_follow_lists: true }), 9)!;
    assert.equal(shown.contact_number, '09171234567');
    const unset = visibleProfile(account({ public_profile: true, show_location: true }), 9)!;
    assert.equal(unset.contact_number, undefined);
});

test('others see only the town of an address, never the street, barangay, ZIP or map point', () => {
    const seen = visibleProfile(account({ show_contact_number: true }), 9)!;
    assert.deepEqual(seen.addresses, [{ address_id: 7, city_municipality: 'Cabanatuan City', province: 'Nueva Ecija', region: 'Region III' }]);
    assert.equal(seen.preferred_address_id, 7);
    const text = JSON.stringify(seen);
    for (const hidden of ['Rizal', 'chapel', 'Sumacab', '3100', '15.48', 'ana@example.com', 'scrypt']) {
        assert.ok(!text.includes(hidden), `${hidden} leaked`);
    }
});

test('hiding the location hides the town too', () => {
    const seen = visibleProfile(account({ show_location: false }), 9)!;
    assert.equal(seen.location, undefined);
    assert.equal(seen.addresses, undefined);
    assert.equal(seen.preferred_address_id, undefined);
});

test('a private profile shows only name and photo', () => {
    const seen = visibleProfile(account({ public_profile: false, show_contact_number: true }), 9)!;
    assert.deepEqual(Object.keys(seen).sort(), ['first_name', 'is_verified', 'last_name', 'profile_photo_url', 'profile_privacy', 'role', 'user_id']);
});

test('the owner sees their whole profile, number and full address included, but never the password hash', () => {
    const own = visibleProfile(account(undefined), 5)!;
    assert.equal(own.contact_number, '09171234567');
    assert.deepEqual((own as { addresses: unknown[] }).addresses, [address]);
    assert.equal((own as Record<string, unknown>).password_hash, undefined);
    assert.equal((own.profile_privacy as { show_contact_number: boolean }).show_contact_number, false);
});

test('a signed-out visitor is treated like any other visitor', () => {
    assert.equal(visibleProfile(account(undefined), undefined)!.contact_number, undefined);
});

test('a save changes only the known settings it sends as true or false', () => {
    assert.equal(sentPrivacy(undefined), undefined);
    assert.equal(sentPrivacy(null), undefined);
    assert.equal(sentPrivacy([true]), undefined);
    assert.deepEqual(sentPrivacy({ show_contact_number: true, show_bio: 'yes', is_admin: true }), { show_contact_number: true });
    assert.deepEqual(sentPrivacy({}), {});
});

test('saved settings are read with the defaults filling the gaps', () => {
    assert.deepEqual(readPrivacy({ show_bio: false, show_contact_number: 'true' as unknown as boolean }), {
        public_profile: true, show_bio: false, show_contact_number: false, show_location: true, show_follow_lists: true,
    });
});
