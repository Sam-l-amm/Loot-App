const METERS_PER_MILE = 1609.344;

// Returns { lat, lng, radiusMiles } or null if lat/lng are missing or invalid.
export function parseGeo(query) {
  const lat = Number.parseFloat(query.lat);
  const lng = Number.parseFloat(query.lng);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  if (Math.abs(lat) > 90 || Math.abs(lng) > 180) return null;

  const radius = Number.parseFloat(query.radiusMiles);
  const radiusMiles = Math.min(Math.max(Number.isFinite(radius) ? radius : 10, 0.1), 50);
  return { lat, lng, radiusMiles };
}

// Nearest-first list of stores within radiusMiles, optionally limited to one chain.
// Requires a 2dsphere index on locations.location (created by scripts/enrich-locations.js).
export function findNearbyStores(db, { lat, lng, radiusMiles, chain, limit = 25 }) {
  const geoNear = {
    near: { type: "Point", coordinates: [lng, lat] },
    distanceField: "distanceMeters",
    maxDistance: radiusMiles * METERS_PER_MILE,
    spherical: true,
    key: "location",
  };
  if (chain) geoNear.query = { chain };

  return db
    .collection("locations")
    .aggregate([
      { $geoNear: geoNear },
      { $limit: limit },
      {
        $project: {
          chain: 1,
          locationId: 1,
          name: 1,
          address: 1,
          postalCode: 1,
          city: 1,
          geoPrecision: 1,
          location: 1,
          lastFetchedAt: 1,
          distanceMeters: { $round: ["$distanceMeters", 0] },
          distanceMiles: { $round: [{ $divide: ["$distanceMeters", METERS_PER_MILE] }, 1] },
        },
      },
    ])
    .toArray();
}

// $geoNear fails with a message mentioning the index when coordinates/index are missing.
export const isGeoIndexError = (err) => /2dsphere|geoNear/i.test(String(err?.message));

export function geoUnavailable(res) {
  console.warn("Geo query failed: add coordinates with scripts/enrich-locations.js");
  return res.status(503).json({
    error: { code: "GEO_UNAVAILABLE", message: "Store location data is not available yet" },
  });
}
