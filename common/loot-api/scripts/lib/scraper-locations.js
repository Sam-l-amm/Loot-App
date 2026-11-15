import zipcodes from "zipcodes";

const ZIP_RE = /\b(\d{5})(?:-\d{4})?\s*$/;
const STATE_RE = /,\s*([A-Z]{2})\s+\d{5}/;

// "Culver City, CA 90232" -> "90232"
export function zipFromAddress(address) {
  const m = String(address ?? "").trim().match(ZIP_RE);
  return m ? m[1] : null;
}

export function stateFromAddress(address) {
  return String(address ?? "").match(STATE_RE)?.[1] ?? null;
}

// ZIP -> centroid of that ZIP code (approximate: typically within a mile or two of the store).
export function geocodeZip(zip) {
  const z = zip ? zipcodes.lookup(String(zip)) : null;
  if (!z) return null;
  return { lat: Number(z.latitude), lng: Number(z.longitude), city: z.city, state: z.state };
}

// Accepts the scraper export: an array whose document has a `locations` object
// keyed "chain:locationId" -> { name, address }. Blank names/addresses become null.
export function parseScraperLocations(raw) {
  const doc = Array.isArray(raw) ? raw.find((d) => d?.locations) : raw;
  if (!doc?.locations) throw new Error('Expected a document containing a "locations" object');

  return Object.entries(doc.locations).map(([key, v]) => {
    const i = key.indexOf(":");
    const chain = key.slice(0, i);
    const locationId = key.slice(i + 1);

    let name = String(v?.name ?? "").trim() || null;
    if (chain === "ralphs" && name && !/^ralphs/i.test(name)) name = `Ralphs, ${name}`;
    const address = String(v?.address ?? "").trim() || null;

    return { _id: key, chain, locationId, name, address, postalCode: zipFromAddress(address) };
  });
}
