import type { AddressInput } from "#models/user.model";

// The box the app's maps stay inside (frontend kuboPhilippineArea). It is
// only the viewport: it also holds Taiwan, Palau, Sabah and Indonesian
// islands, so a farm pin is checked against PHILIPPINE_OUTLINE instead.
export const PHILIPPINE_AREA = { south: 4, north: 25, west: 114, east: 135 } as const;

// A rough outline of the Philippines as [latitude, longitude] corners, going
// round clockwise from the north: Batanes (Y'Ami) to the Pacific coast,
// Siargao, Davao Oriental, south past Sarangani and Tawi-Tawi (Sitangkai),
// then up between Sabah and Balabac, along Palawan, Mindoro, Zambales and
// Ilocos. It keeps a few kilometres of sea round the coasts and leaves out
// Taiwan (Orchid Island included), Palau, Sabah and its islands, and
// Indonesia's Miangas and Marore. The Turtle Islands and the Kalayaan
// Islands, too close to or among other countries' land for it, are in
// OUTLYING_AREAS instead.
export const PHILIPPINE_OUTLINE: ReadonlyArray<readonly [number, number]> = [
    [21.5, 121.6], [21.5, 122.5], [18.5, 122.8], [14.0, 125.0], [12.5, 126.0], [9.5, 126.6],
    [7.5, 126.9], [6.0, 126.35], [5.2, 125.6], [4.4, 119.2], [4.9, 119.0], [6.6, 118.4],
    [7.4, 117.8], [7.45, 116.6], [10.5, 117.6], [12.0, 119.2], [13.8, 119.7], [16.4, 119.4],
    [18.6, 120.2],
];

// Philippine towns the outline leaves out, which the app's address lists
// still offer, as [south, north, west, east]: the Turtle Islands (Tawi-Tawi)
// and Pag-asa (Kalayaan, Palawan). The Turtle Islands box also takes in
// Sabah's turtle park islets beside them, but stays off Sabah's coast; an
// admin still checks every farm before its pin shows.
export const OUTLYING_AREAS: ReadonlyArray<readonly [number, number, number, number]> = [
    [6.0, 6.35, 118.05, 118.55],
    [10.95, 11.15, 114.2, 114.4],
];

// Whether a point is inside PHILIPPINE_OUTLINE (ray casting) or one of the
// OUTLYING_AREAS.
export const inPhilippines = (latitude: number, longitude: number): boolean => {
    if (OUTLYING_AREAS.some(([south, north, west, east]) =>
        latitude >= south && latitude <= north && longitude >= west && longitude <= east)) return true;
    let inside = false;
    for (let i = 0, j = PHILIPPINE_OUTLINE.length - 1; i < PHILIPPINE_OUTLINE.length; j = i++) {
        const [latA, lngA] = PHILIPPINE_OUTLINE[i];
        const [latB, lngB] = PHILIPPINE_OUTLINE[j];
        if ((latA > latitude) !== (latB > latitude)
            && longitude < ((lngB - lngA) * (latitude - latA)) / (latB - latA) + lngA) {
            inside = !inside;
        }
    }
    return inside;
};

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
    if (!inPhilippines(address.latitude, address.longitude)) return 'The pin must be on your farm in the Philippines';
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
