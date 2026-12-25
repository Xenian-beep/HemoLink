/**
 * Geo helpers for proximity donor matching.
 *
 * WHY GEOHASH: Firestore cannot do "within N km of this point" natively. The
 * standard workaround is a geohash — a string where a shared prefix means
 * physical closeness — so a radius becomes a small set of string range queries
 * that Firestore CAN index. Ranges over-select (they cover a square that
 * encloses the circle), so every candidate is re-checked with a real
 * great-circle distance before being kept.
 *
 * Falls back to district equality when a user or request has no coordinates,
 * so profiles created before location capture existed still match.
 */

const geofire = require('geofire-common');

/** Progressive search radii (km). Widen only if the tighter ring is too thin. */
const RADIUS_TIERS_KM = [15, 30, 60];

/** Below this many reachable donors, widen to the next tier. */
const MIN_DONORS_BEFORE_WIDENING = 5;

/** Geohash string for a Firestore GeoPoint (or {latitude, longitude}). */
function geohashFor(location) {
  const point = toLatLng(location);
  return point ? geofire.geohashForLocation(point) : null;
}

/** Normalise a Firestore GeoPoint / plain object to [lat, lng], or null. */
function toLatLng(location) {
  if (!location) return null;
  const lat = location.latitude;
  const lng = location.longitude;
  if (typeof lat !== 'number' || typeof lng !== 'number') return null;
  if (Number.isNaN(lat) || Number.isNaN(lng)) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  return [lat, lng];
}

/** Great-circle distance in km between two GeoPoint-ish values (null if either is missing). */
function distanceKm(a, b) {
  const p = toLatLng(a);
  const q = toLatLng(b);
  if (!p || !q) return null;
  return geofire.distanceBetween(p, q);
}

/**
 * Find donors near a point, widening the radius until enough are found.
 *
 * Returns { docs, radiusKm, mode } where docs are Firestore QueryDocumentSnapshots
 * already filtered to the true circle and sorted nearest-first.
 *
 * `baseQuery` must already carry the non-geo filters (blood group, availability)
 * so the same composite index serves every tier.
 */
async function findNearbyDonors(baseQuery, center, limit) {
  const point = toLatLng(center);
  if (!point) return { docs: [], radiusKm: null, mode: 'no-location' };

  let lastTier = null;
  for (const radiusKm of RADIUS_TIERS_KM) {
    lastTier = radiusKm;
    const bounds = geofire.geohashQueryBounds(point, radiusKm * 1000);

    // One range query per bound; Firestore has no OR across ranges.
    const snaps = await Promise.all(bounds.map((b) => baseQuery
      .orderBy('geohash')
      .startAt(b[0])
      .endAt(b[1])
      .limit(limit)
      .get()));

    // Merge, drop duplicates (bounds can overlap), then apply the true circle.
    const seen = new Set();
    const withDistance = [];
    for (const snap of snaps) {
      for (const doc of snap.docs) {
        if (seen.has(doc.id)) continue;
        seen.add(doc.id);
        const d = distanceKm(center, doc.data().location);
        if (d !== null && d <= radiusKm) withDistance.push({ doc, distanceKm: d });
      }
    }

    withDistance.sort((a, b) => a.distanceKm - b.distanceKm);

    if (withDistance.length >= MIN_DONORS_BEFORE_WIDENING) {
      return {
        docs: withDistance.slice(0, limit).map((x) => x.doc),
        distances: withDistance.slice(0, limit).map((x) => x.distanceKm),
        radiusKm,
        mode: 'geo',
      };
    }

    // Too thin — remember it and try a wider ring. The widest tier's result is
    // returned even if still thin, because some donors beat none.
    if (radiusKm === RADIUS_TIERS_KM[RADIUS_TIERS_KM.length - 1]) {
      return {
        docs: withDistance.slice(0, limit).map((x) => x.doc),
        distances: withDistance.slice(0, limit).map((x) => x.distanceKm),
        radiusKm,
        mode: 'geo',
      };
    }
  }

  return { docs: [], distances: [], radiusKm: lastTier, mode: 'geo' };
}

module.exports = {
  RADIUS_TIERS_KM,
  MIN_DONORS_BEFORE_WIDENING,
  geohashFor,
  toLatLng,
  distanceKm,
  findNearbyDonors,
};
