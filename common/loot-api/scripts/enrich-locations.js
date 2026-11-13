// enrich-locations.js
// Builds <WRITE_DB_NAME>.locations (with coordinates) from the scraper's location export.
//
// Coordinates come from, in order of preference:
//   1. data/location-coordinates.json  - optional MANUAL coordinates (exact; overrides everything)
//          Currently set to data/Ralphs_locations.json, but can be used for any chain. Format is an array of objects with:
//          { chain, locationId, name?, address?, postalCode?, lat, lng }.
//          The chain and locationId must match the scraper's _id (chain:locationId).
//   2. the ZIP code in the scraped address -> centre of that ZIP (approximate)
//   3. for stores with no address: the postalCode found in that chain's listings (approximate)
//
// Usage:
//   node --env-file=.env scripts/enrich-locations.js --dry-run [data/Ralphs_Locations.json]
//   node --env-file=.env scripts/enrich-locations.js           [data/Ralphs_Locations.json]
// --dry-run: prints what would be written and writes NOTHING (uses MONGODB_URI).
// A real run needs write access (MONGODB_WRITE_URI, or MONGODB_URI).
import { readFile } from "node:fs/promises";
import { MongoClient } from "mongodb";
import {
  parseScraperLocations,
  geocodeZip,
  stateFromAddress,
} from "./lib/scraper-locations.js";

const args = process.argv.slice(2);
const DRY_RUN = args.includes("--dry-run");
const SCRAPER_FILE = args.find((a) => !a.startsWith("--")) ?? "data/Ralphs_Locations.json";
const MANUAL_FILE = "data/location-coordinates.json";

const WRITE_DB = process.env.WRITE_DB_NAME ?? process.env.DB_NAME;
if (!WRITE_DB || ["Loot", "admin", "local", "config"].includes(WRITE_DB)) {
  console.error(`Refusing to write to database "${WRITE_DB}".`);
  process.exit(1);
}

// Raw listing collections that record a postalCode per shopId (used only when a store has no address)
const LISTINGS = {
  vons: "Vons_listings",
  pavilions: "Pavilions_listings",
  bristol_farms: "Bristol_farms_listings",
};

const validCoord = (v, max) =>
  v !== null && v !== undefined && v !== "" && Number.isFinite(Number(v)) && Math.abs(Number(v)) <= max;

// ---- Load inputs ----
async function readJson(path) {
  const text = (await readFile(path, "utf8")).trim();
  if (!text) throw new Error(`${path} is empty`);
  try {
    return JSON.parse(text);
  } catch (e) {
    throw new Error(`${path} is not valid JSON: ${e.message}`);
  }
}

const stores = new Map(
  parseScraperLocations(await readJson(SCRAPER_FILE)).map((r) => [r._id, r])
);

let manual = [];
try {
  // The manual file is optional: missing or empty means "no manual coordinates".
  const text = (await readFile(MANUAL_FILE, "utf8")).trim();
  if (text) manual = JSON.parse(text);
} catch (e) {
  if (e.code === "ENOENT") {
    // not present, fine
  } else if (e instanceof SyntaxError) {
    throw new Error(`${MANUAL_FILE} is not valid JSON: ${e.message}`);
  } else {
    throw e;
  }
}
for (const m of manual) {
  if (!validCoord(m.lat, 90) || !validCoord(m.lng, 180)) continue; // blank template rows are ignored
  const id = `${m.chain}:${m.locationId}`;
  const base = stores.get(id) ?? { _id: id, chain: m.chain, locationId: String(m.locationId) };
  stores.set(id, {
    ...base,
    ...(m.name && { name: m.name }),
    ...(m.address && { address: m.address }),
    ...(m.postalCode && { postalCode: String(m.postalCode) }),
    manual: { lat: Number(m.lat), lng: Number(m.lng) },
  });
}

const client = new MongoClient(
  DRY_RUN ? process.env.MONGODB_URI : process.env.MONGODB_WRITE_URI ?? process.env.MONGODB_URI
);
await client.connect();
const loot = client.db("Loot");
const locations = client.db(WRITE_DB).collection("locations");
console.log(`Mode: ${DRY_RUN ? "DRY RUN (no writes)" : "WRITE"} | target: ${WRITE_DB}.locations`);

// ---- Resolve coordinates ----
const table = [];
const stats = { located: 0, unlocated: 0, created: 0, updated: 0 };

for (const r of stores.values()) {
  let point = null;
  let source = null;
  let zip = r.postalCode;
  let city = null;

  if (r.manual) {
    point = r.manual;
    source = "manual";
  } else {
    if (!zip && LISTINGS[r.chain]) {
      const l = await loot
        .collection(LISTINGS[r.chain])
        .findOne({ shopId: r.locationId }, { projection: { postalCode: 1 } });
      zip = l?.postalCode ? String(l.postalCode) : null;
      source = "listing-postal-code";
    } else {
      source = "address-zip";
    }
    const g = geocodeZip(zip);
    if (g) {
      point = { lat: g.lat, lng: g.lng };
      city = g.city;
      const addrState = stateFromAddress(r.address);
      if (addrState && addrState !== g.state) {
        console.warn(`warning ${r._id}: address says ${addrState} but ZIP ${zip} is in ${g.state}`);
      }
    }
  }

  point ? stats.located++ : stats.unlocated++;
  table.push({
    id: r._id,
    name: r.name ?? "(none)",
    zip: zip ?? "-",
    lat: point ? +point.lat.toFixed(4) : "-",
    lng: point ? +point.lng.toFixed(4) : "-",
    source: point ? source : "NOT LOCATED",
  });

  if (DRY_RUN) continue;

  const res = await locations.updateOne(
    { _id: r._id },
    {
      $set: {
        name: r.name ?? null,
        address: r.address ?? null,
        postalCode: zip ?? null,
        city,
        ...(point && {
          // GeoJSON order is [longitude, latitude]
          location: { type: "Point", coordinates: [point.lng, point.lat] },
          geoPrecision: source === "manual" ? "exact" : "zip-centroid",
          geoSource: source,
        }),
      },
      $setOnInsert: { chain: r.chain, locationId: r.locationId },
    },
    { upsert: true }
  );
  res.upsertedCount ? stats.created++ : stats.updated++;
}

console.table(table);

if (!DRY_RUN) await locations.createIndex({ location: "2dsphere" });
console.log(DRY_RUN ? { located: stats.located, unlocated: stats.unlocated } : stats);
if (stats.unlocated) {
  console.log("Stores marked NOT LOCATED have no address or listing ZIP; they won't appear in nearby results.");
  console.log("Add them to data/location-coordinates.json with lat/lng to include them.");
}
console.log("ZIP-based locations are approximate: stores in the same ZIP share one point.");
await client.close();