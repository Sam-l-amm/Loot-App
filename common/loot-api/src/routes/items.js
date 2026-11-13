import { Router } from "express";
import { getDb, getDerivedDb } from "../db.js";
import { parseGeo, findNearbyStores, isGeoIndexError, geoUnavailable } from "../geo.js";

const router = Router();
const STALE_DAYS = 7; // ignore price rows older than this

const bad = (res, message) =>
  res.status(400).json({ error: { code: "BAD_REQUEST", message } });
const notFound = (res) =>
  res.status(404).json({ error: { code: "NOT_FOUND", message: "Item not found" } });

// GET /v1/items/search?q=root beer&chain=vons&limit=20
router.get("/search", async (req, res, next) => {
  try {
    const tokens = String(req.query.q || "")
      .toLowerCase()
      .split(/\s+/)
      .filter(Boolean);
    if (!tokens.length) return bad(res, "q is required");

    const limit = Math.min(parseInt(req.query.limit) || 20, 100);
    const filter = { words: { $all: tokens } };
    if (req.query.chain) filter.chains = String(req.query.chain).toLowerCase();

    const items = await getDb()
      .collection("items")
      .find(filter)
      .project({ name: 1, brand: 1, size: 1, image: 1, upc: 1, chains: 1 })
      .limit(limit)
      .toArray();

    res.json({ data: items });
  } catch (err) {
    next(err);
  }
});

// GET /v1/items/:id
router.get("/:id", async (req, res, next) => {
  try {
    const item = await getDb()
      .collection("items")
      .findOne({ _id: req.params.id }, { projection: { words: 0 } });
    if (!item) return notFound(res);
    res.json({ data: item });
  } catch (err) {
    next(err);
  }
});

// GET /v1/items/:id/prices
//   Without lat/lng: cheapest listing per chain, overall winner first.
//   With lat/lng (&radiusMiles=&chain=): prices at nearby stores, cheapest first,
//   each with its store and distance.
router.get("/:id/prices", async (req, res, next) => {
  try {
    const db = getDb();
    const item = await db
      .collection("items")
      .findOne(
        { _id: req.params.id },
        { projection: { name: 1, brand: 1, size: 1, image: 1, upc: 1 } }
      );
    if (!item) return notFound(res);

    const derived = getDerivedDb(); // prices and store coordinates may live in a separate database
    const cutoff = new Date(Date.now() - STALE_DAYS * 24 * 3600 * 1000);
    const chain = req.query.chain ? String(req.query.chain).toLowerCase() : undefined;
    const wantsGeo = req.query.lat !== undefined || req.query.lng !== undefined;

    // ---- Nearby mode ----
    if (wantsGeo) {
      const geo = parseGeo(req.query);
      if (!geo) return bad(res, "lat and lng must be valid coordinates");

      const stores = await findNearbyStores(derived, { ...geo, chain, limit: 50 });
      const storeByKey = new Map(stores.map((s) => [`${s.chain}:${s.locationId}`, s]));

      let rows = [];
      if (stores.length) {
        rows = await derived
          .collection("prices")
          .find({
            itemId: item._id,
            fetchedAt: { $gt: cutoff },
            chain: { $in: [...new Set(stores.map((s) => s.chain))] },
            locationKey: { $in: stores.map((s) => s.locationId) },
          })
          .toArray();
      }

      const prices = rows
        .filter((r) => storeByKey.has(`${r.chain}:${r.locationKey}`))
        .map((r) => {
          const s = storeByKey.get(`${r.chain}:${r.locationKey}`);
          return {
            ...r,
            store: {
              chain: s.chain,
              locationId: s.locationId,
              name: s.name ?? null,
              address: s.address ?? null,
              distanceMiles: s.distanceMiles,
              geoPrecision: s.geoPrecision ?? null,
            },
            _distance: s.distanceMeters,
          };
        })
        .sort((a, b) => a.price - b.price || a._distance - b._distance)
        .map(({ _distance, ...r }) => r);

      return res.json({
        data: { item, cheapest: prices[0] ?? null, prices, storesSearched: stores.length },
      });
    }

    // ---- Chain-level mode ----
    const match = { itemId: item._id, fetchedAt: { $gt: cutoff } };
    if (chain) match.chain = chain;

    const byChain = await derived
      .collection("prices")
      .aggregate([
        { $match: match },
        { $sort: { price: 1 } },
        { $group: { _id: "$chain", cheapest: { $first: "$$ROOT" }, storesCarrying: { $sum: 1 } } },
        { $sort: { "cheapest.price": 1 } },
        { $project: { _id: 0, chain: "$_id", storesCarrying: 1, cheapest: 1 } },
      ])
      .toArray();

    res.json({ data: { item, cheapest: byChain[0]?.cheapest ?? null, byChain } });
  } catch (err) {
    if (isGeoIndexError(err)) return geoUnavailable(res);
    next(err);
  }
});

export default router;