import type { AddressInput } from "#models/user.model";

// How far a farm pin may be: the Philippine Area of Responsibility, widened a
// little to the south and west, the same box the app's maps stay inside
// (frontend kuboPhilippineArea). A pin outside it is a mistake, not a farm.
export const PHILIPPINE_AREA = { south: 4, north: 25, west: 114, east: 135 } as const;

const isText = (value: unknown): value is string => typeof value === 'string' && value.trim() !== '';
const isCoordinate = (value: unknown): value is number => typeof value === 'number' && Number.isFinite(value);

// What is wrong with a farm address, in words for the farmer, or null when it
// can be saved. Unlike a buyer's address, a farm needs its pin: placing the
// farm on the map is what the farm address is for.
export const farmAddressProblem = (address: AddressInput): string | null => {
    if (!isText(address.region)) return 'Choose the region your farm is in';
    // NCR addresses leave the province empty.
    if (typeof address.province !== 'string') return 'Choose the province your farm is in';
    if (!isText(address.city_municipality)) return 'Choose the city or municipality your farm is in';
    if (!isText(address.barangay)) return 'Choose the barangay your farm is in';
    if (typeof address.zip_code !== 'string' || !/^\d{4}$/.test(address.zip_code)) return 'ZIP codes have 4 digits';
    if (address.street_details !== null && typeof address.street_details !== 'string') return 'Street details must be text';
    if (address.landmark !== null && typeof address.landmark !== 'string') return 'The landmark must be text';
    if (!isCoordinate(address.latitude) || !isCoordinate(address.longitude)) return 'Put the pin on your farm on the map';
    const { south, north, west, east } = PHILIPPINE_AREA;
    if (address.latitude < south || address.latitude > north || address.longitude < west || address.longitude > east) {
        return 'The pin must be on your farm in the Philippines';
    }
    return null;
};

// Whether a saved farm and a new one are the same place, field by field, so
// saving the farm unchanged does not send it back for checking. Empty and
// missing optional fields count as the same.
export const sameFarmAddress = (saved: AddressInput, next: AddressInput): boolean => {
    const text = (value: unknown) => (typeof value === 'string' ? value.trim() : '');
    const number = (value: unknown) => (value === null || value === undefined ? null : Number(value));
    return text(saved.region) === text(next.region)
        && text(saved.province) === text(next.province)
        && text(saved.city_municipality) === text(next.city_municipality)
        && text(saved.barangay) === text(next.barangay)
        && text(saved.zip_code) === text(next.zip_code)
        && text(saved.street_details) === text(next.street_details)
        && text(saved.landmark) === text(next.landmark)
        && number(saved.latitude) === number(next.latitude)
        && number(saved.longitude) === number(next.longitude);
};
