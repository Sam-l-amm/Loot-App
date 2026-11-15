// Pure tests (no database needed).
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  tokenize,
  discountOf,
  buildDealsPipeline,
  shapeDeals,
  joinStoreItems,
} from "../src/pricing.js";

test("tokenize lowercases and splits", () => {
  assert.deepEqual(tokenize("  Root  BEER "), ["root", "beer"]);
  assert.deepEqual(tokenize(undefined), []);
});

test("discountOf computes percent off", () => {
  assert.equal(discountOf({ price: 7.5, regularPrice: 10 }), 25);
  assert.equal(discountOf({ price: 5 }), 0);
  assert.equal(discountOf({ price: 5, regularPrice: 0 }), 0);
});

test("buildDealsPipeline targets the given stores and optional items", () => {
  const stores = [
    { chain: "ralphs", locationId: "1" },
    { chain: "vons", locationId: "9" },
  ];
  const p = buildDealsPipeline({ stores, cutoff: new Date(0), itemIds: ["a"], limit: 5 });
  assert.deepEqual(p[0].$match.$or, [
    { chain: "ralphs", locationKey: "1" },
    { chain: "vons", locationKey: "9" },
  ]);
  assert.deepEqual(p[0].$match.itemId, { $in: ["a"] });
  assert.equal(p.at(-1).$limit, 5);
  assert.equal(buildDealsPipeline({ stores, cutoff: new Date(0) })[0].$match.itemId, undefined);
});

test("shapeDeals picks the nearest store among those tied for best price", () => {
  const groups = [
    {
      _id: { itemId: "a", chain: "ralphs" },
      best: {
        itemId: "a", chain: "ralphs", locationKey: "2", price: 2, regularPrice: 4,
        discountPct: 50, promoLabels: [], fetchedAt: new Date(0),
      },
      stores: [
        { locationKey: "1", price: 2 },
        { locationKey: "2", price: 2 },
        { locationKey: "3", price: 3 }, // nearest overall, but not the best price
      ],
    },
  ];
  const storeByKey = new Map([
    ["ralphs:1", { chain: "ralphs", locationId: "1", distanceMeters: 5000, distanceMiles: 3.1 }],
    ["ralphs:2", { chain: "ralphs", locationId: "2", distanceMeters: 1000, distanceMiles: 0.6 }],
    ["ralphs:3", { chain: "ralphs", locationId: "3", distanceMeters: 100, distanceMiles: 0.1 }],
  ]);
  const itemMap = new Map([["a", { _id: "a", name: "Milk" }]]);

  const [deal] = shapeDeals(groups, storeByKey, itemMap);
  assert.equal(deal.store.locationId, "2");
  assert.equal(deal.storesWithDeal, 3);
  assert.equal(deal.savings, 2);
  assert.equal(deal.discountPct, 50);
  assert.deepEqual(shapeDeals(groups, storeByKey, new Map()), []); // unknown item is dropped
});

test("joinStoreItems sorts by price, discount or name and drops unknown items", () => {
  const rows = [
    { itemId: "a", price: 3, regularPrice: 4, onSale: true },
    { itemId: "b", price: 2, regularPrice: 2, onSale: false },
    { itemId: "c", price: 1, regularPrice: 1, onSale: false }, // no item info
  ];
  const itemMap = new Map([
    ["a", { _id: "a", name: "Zebra cakes" }],
    ["b", { _id: "b", name: "Apples" }],
  ]);
  assert.deepEqual(joinStoreItems(rows, itemMap, "price").map((r) => r.item._id), ["b", "a"]);
  assert.deepEqual(joinStoreItems(rows, itemMap, "discount").map((r) => r.item._id), ["a", "b"]);
  assert.deepEqual(joinStoreItems(rows, itemMap, "name").map((r) => r.item._id), ["b", "a"]);
});
