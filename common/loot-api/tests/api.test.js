// Integration tests: run against the real database in your .env.
// Usage: npm test
import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import app from "../src/app.js";
import { connectDb, closeDb } from "../src/db.js";

let server;
let base;
let sampleItem; // an item discovered via search, reused by later tests

before(async () => {
  await connectDb();
  await new Promise((resolve) => {
    server = app.listen(0, resolve); // port 0 = any free port
  });
  base = `http://localhost:${server.address().port}`;
});

after(async () => {
  await new Promise((resolve) => server.close(resolve));
  await closeDb();
});

// If API_KEYS is set in .env, send the first key so these tests still pass.
const apiKey = (process.env.API_KEYS ?? "").split(",")[0].trim();
const getJson = async (path) => {
  const res = await fetch(base + path, { headers: apiKey ? { "x-api-key": apiKey } : {} });
  return { status: res.status, body: await res.json() };
};

test("GET /health", async () => {
  const { status, body } = await getJson("/health");
  assert.equal(status, 200);
  assert.deepEqual(body, { status: "ok" });
});

test("unknown route returns 404 in the standard error shape", async () => {
  const { status, body } = await getJson("/nope");
  assert.equal(status, 404);
  assert.equal(body.error.code, "NOT_FOUND");
});

test("search without q returns 400", async () => {
  const { status, body } = await getJson("/v1/items/search");
  assert.equal(status, 400);
  assert.equal(body.error.code, "BAD_REQUEST");
});

test("search returns matching items", async () => {
  const { status, body } = await getJson("/v1/items/search?q=milk&limit=5");
  assert.equal(status, 200);
  assert.ok(Array.isArray(body.data));
  assert.ok(body.data.length > 0, "expected at least one item matching 'milk'");
  assert.ok(body.data.length <= 5, "limit should be respected");
  for (const item of body.data) assert.ok(item.name);
  sampleItem = body.data[0];
});

test("GET /v1/items/:id returns the item", async () => {
  const { status, body } = await getJson(`/v1/items/${sampleItem._id}`);
  assert.equal(status, 200);
  assert.equal(body.data._id, sampleItem._id);
});

test("GET /v1/items/:id with unknown id returns 404", async () => {
  const { status, body } = await getJson("/v1/items/does-not-exist");
  assert.equal(status, 404);
  assert.equal(body.error.code, "NOT_FOUND");
});

test("prices are sorted cheapest first", async (t) => {
  const { status, body } = await getJson(`/v1/items/${sampleItem._id}/prices`);
  assert.equal(status, 200);
  const { byChain, cheapest } = body.data;
  if (byChain.length === 0) return t.skip("no recent prices for this item");

  const prices = byChain.map((c) => c.cheapest.price);
  assert.deepEqual(prices, [...prices].sort((a, b) => a - b));
  assert.equal(cheapest.price, prices[0]);
});

test("nearby stores requires coordinates", async () => {
  const { status, body } = await getJson("/v1/stores/nearby");
  assert.equal(status, 400);
  assert.equal(body.error.code, "BAD_REQUEST");
});

test("nearby stores are sorted nearest first", async (t) => {
  const { status, body } = await getJson("/v1/stores/nearby?lat=34.05&lng=-118.24&radiusMiles=25");
  if (status === 503) return t.skip("store coordinates not loaded yet");
  assert.equal(status, 200);
  const d = body.data.map((s) => s.distanceMeters);
  assert.deepEqual(d, [...d].sort((a, b) => a - b));
});

test("prices with invalid coordinates returns 400", async () => {
  const { status } = await getJson(`/v1/items/${sampleItem._id}/prices?lat=abc&lng=-118`);
  assert.equal(status, 400);
});

test("deals requires a location or a store", async () => {
  const { status, body } = await getJson("/v1/deals");
  assert.equal(status, 400);
  assert.equal(body.error.code, "BAD_REQUEST");
});

test("deals near a point are sorted by discount", async (t) => {
  const { status, body } = await getJson("/v1/deals?lat=33.96&lng=-118.40&radiusMiles=10&limit=10");
  if (status === 503) return t.skip("store coordinates not loaded yet");
  assert.equal(status, 200);
  if (!body.data.length) return t.skip("no deals found");

  const d = body.data.map((x) => x.discountPct);
  assert.deepEqual(d, [...d].sort((a, b) => b - a));
  for (const deal of body.data) {
    assert.ok(deal.item.name);
    assert.ok(deal.price < deal.regularPrice);
  }
});

test("deals at one store only return that store", async (t) => {
  const { status, body } = await getJson("/v1/deals?chain=ralphs&locationId=70300185&limit=5");
  assert.equal(status, 200);
  if (!body.data.length) return t.skip("no deals found at that store");
  for (const deal of body.data) assert.equal(deal.store.locationId, "70300185");
});

test("deals for an unknown store returns 404", async () => {
  const { status } = await getJson("/v1/deals?chain=ralphs&locationId=nope");
  assert.equal(status, 404);
});

test("store items require q", async () => {
  const { status, body } = await getJson("/v1/stores/ralphs/70300185/items");
  assert.equal(status, 400);
  assert.equal(body.error.code, "BAD_REQUEST");
});

test("store items for an unknown store returns 404", async () => {
  const { status } = await getJson("/v1/stores/ralphs/nope/items?q=milk");
  assert.equal(status, 404);
});

test("store items are sorted by price by default", async (t) => {
  const { status, body } = await getJson("/v1/stores/ralphs/70300185/items?q=milk&limit=10");
  assert.equal(status, 200);
  if (!body.data.length) return t.skip("no milk prices at that store yet");
  const p = body.data.map((x) => x.price);
  assert.deepEqual(p, [...p].sort((a, b) => a - b));
});
