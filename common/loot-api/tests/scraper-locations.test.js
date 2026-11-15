// Pure tests (no database needed).
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  zipFromAddress,
  stateFromAddress,
  parseScraperLocations,
  geocodeZip,
} from "../scripts/lib/scraper-locations.js";

test("zipFromAddress extracts the ZIP", () => {
  assert.equal(zipFromAddress("Culver City, CA 90232"), "90232");
  assert.equal(zipFromAddress("Torrance, CA 90505-1234"), "90505");
  assert.equal(zipFromAddress(""), null);
  assert.equal(zipFromAddress(null), null);
});

test("stateFromAddress extracts the state", () => {
  assert.equal(stateFromAddress("Culver City, CA 90232"), "CA");
  assert.equal(stateFromAddress("nothing here"), null);
});

test("parseScraperLocations splits keys and cleans values", () => {
  const rows = parseScraperLocations([
    {
      locations: {
        "ralphs:70300209": { name: "8824 S Sepulveda Blvd", address: "Los Angeles, CA 90045" },
        "ralphs:70300086": { name: "Ralphs, 3827 Culver Center", address: "Culver City, CA 90232" },
        "vons:4700": { name: "", address: "" },
      },
    },
  ]);
  assert.equal(rows.length, 3);
  assert.deepEqual(rows[0], {
    _id: "ralphs:70300209",
    chain: "ralphs",
    locationId: "70300209",
    name: "Ralphs, 8824 S Sepulveda Blvd",
    address: "Los Angeles, CA 90045",
    postalCode: "90045",
  });
  assert.equal(rows[1].name, "Ralphs, 3827 Culver Center");
  assert.equal(rows[2].name, null);
  assert.equal(rows[2].address, null);
  assert.equal(rows[2].postalCode, null);
});

test("parseScraperLocations rejects the wrong shape", () => {
  assert.throws(() => parseScraperLocations([{ foo: 1 }]));
});

test("geocodeZip returns plausible LA-area coordinates", () => {
  const g = geocodeZip("90045");
  assert.equal(g.state, "CA");
  assert.ok(g.lat > 33.5 && g.lat < 34.5);
  assert.ok(g.lng > -119 && g.lng < -117.5);
  assert.equal(geocodeZip("00000"), null);
  assert.equal(geocodeZip(null), null);
});
