import type { PlacePoint } from "#models/place.model";

// A rough idea of how far a buyer and a seller are from each other, so the
// listing and the order can say about how long the trip takes and warn when
// it is long enough to hurt fresh produce.
//
// It is an estimate on purpose: the buyer's side is the centre of their town
// (never their own address), the seller's side is where the map plots their
// listings, and there is no road routing. The app says so.

// Roads wind around hills, rivers and bays, so a trip by road is longer than
// the straight line. 1.3 is the usual detour factor for road networks.
const ROAD_FACTOR = 1.3;

// Door-to-door average including town traffic, for a car, van or motorcycle.
const AVERAGE_KMH = 35;

// Two points this close are the same town centre (both sides fell back to it).
const SAME_PLACE_KM = 0.05;

export interface TripEstimate {
    /** Estimated road distance, in km to one decimal. */
    km: number;
    /** Estimated travel time by road, in whole minutes. */
    minutes: number;
    /** Both ends are the same town centre, so the distance says nothing. */
    same_town: boolean;
}

/** Great-circle distance in km. */
export const kmBetween = (a: PlacePoint, b: PlacePoint): number => {
    const rad = Math.PI / 180;
    const dLat = (b.latitude - a.latitude) * rad;
    const dLon = (b.longitude - a.longitude) * rad;
    const h = Math.sin(dLat / 2) ** 2 + Math.cos(a.latitude * rad) * Math.cos(b.latitude * rad) * Math.sin(dLon / 2) ** 2;
    return 6371 * 2 * Math.asin(Math.sqrt(h));
};

export function estimateTrip(from: PlacePoint, to: PlacePoint): TripEstimate {
    const straight = kmBetween(from, to);
    const road = straight * ROAD_FACTOR;
    return {
        km: Math.round(road * 10) / 10,
        minutes: Math.round((road / AVERAGE_KMH) * 60),
        same_town: straight < SAME_PLACE_KM,
    };
}

/** The estimate between two points, or null when either is unknown. */
export const tripBetween = (from: PlacePoint | null | undefined, to: PlacePoint | null | undefined): TripEstimate | null =>
    from && to ? estimateTrip(from, to) : null;
