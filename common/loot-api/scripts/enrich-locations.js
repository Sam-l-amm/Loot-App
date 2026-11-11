// enrich-locations.js
// Adds name / address / coordinates to shelfcheck.locations and creates the 2dsphere index.
// Needs a user with write access to shelfcheck (set MONGODB_WRITE_URI, or MONGODB_URI).
// Usage: node --env-file=.env scripts/enrich-locations.js [data/location-coordinates.json]
import { readFile } from "node:fs/promises";
import { MongoClient } from "mongodb";

const file = process.argv[2] ?? "data/location-coordinates.json";
const rows = JSON.parse(await readFile(file, "utf8"));

const client = new MongoClient(process.env.MONGODB_WRITE_URI ?? process.env.MONGODB_URI);
await client.connect();
const locations = client.db(process.env.DB_NAME).collection("locations");

const validCoord = (v, max) =>
  v !== null && v !== undefined && v !== "" && Number.isFinite(Number(v)) && Math.abs(Number(v)) <= max;

let updated = 0;
let skipped = 0;
let notFound = 0;

for (const r of rows) {
  const id = `${r.chain}:${r.locationId}`;
  if (!validCoord(r.lat, 90) || !validCoord(r.lng, 180)) {
    skipped++;
    console.warn(`skipped ${id}: lat/lng missing or invalid`);
    continue;
  }

  const res = await locations.updateOne(
    { _id: id },
    {
      $set: {
        name: r.name ?? null,
        address: r.address ?? null,
        postalCode: r.postalCode ?? null,
        // GeoJSON order is [longitude, latitude]
        location: { type: "Point", coordinates: [Number(r.lng), Number(r.lat)] },
      },
    }
  );
  if (res.matchedCount === 0) {
    notFound++;
    console.warn(`not found in locations: ${id}`);
  } else {
    updated++;
  }
}

await locations.createIndex({ location: "2dsphere" });
console.log({ updated, skipped, notFound });
await client.close();