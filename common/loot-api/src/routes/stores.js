import { Router } from "express";
import { getDb, getDerivedDb } from "../db.js";
import { parseGeo, findNearbyStores, isGeoIndexError, geoUnavailable } from "../geo.js";
import { staleCutoff, tokenize, itemSummary, joinStoreItems, storeSummary } from "../pricing.js";

const router = Router();
const CANDIDATE_CAP = 1000; // max items matched by q before looking up prices

// GET /v1/stores/nearby?lat=34.05&lng=-118.24&radiusMiles=10&chain=ralphs&limit=25
router.get("/nearby", async (req, res, next) => {
  try {
    const geo = parseGeo(req.query);
    if (!geo) {
      return res.status(400).json({
        error: { code: "BAD_REQUEST", message: "lat and lng are required valid coordinates" },
      });
    }
    const limit = Math.min(parseInt(req.query.limit) || 25, 100);
    const chain = req.query.chain ? String(req.query.chain).toLowerCase() : undefined;

    const stores = await findNearbyStores(getDerivedDb(), { ...geo, chain, limit });
    res.json({ data: stores });
  } catch (err) {
    if (isGeoIndexError(err)) return geoUnavailable(res);
    next(err);
  }
});

// GET /v1/stores/ralphs/70300001
router.get("/:chain/:locationId", async (req, res, next) => {
  try {
    const store = await getDerivedDb()
      .collection("locations")
      .findOne({ _id: `${req.params.chain.toLowerCase()}:${req.params.locationId}` });
    if (!store) {
      return res.status(404).json({ error: { code: "NOT_FOUND", message: "Store not found" } });
    }
    res.json({ data: store });
  } catch (err) {
    next(err);
  }
});

// GET /v1/stores/ralphs/70300185/items?q=milk&onSale=true&sort=price|discount|name&limit=20
// Items matching q at ONE store, with that store's prices.
router.get("/:chain/:locationId/items", async (req, res, next) => {
  try {
    const db = getDb();
    const derived = getDerivedDb();
    const chain = req.params.chain.toLowerCase();
    const locationId = req.params.locationId;

    const tokens = tokenize(req.query.q);
    if (!tokens.length) {
      return res.status(400).json({ error: { code: "BAD_REQUEST", message: "q is required" } });
    }
    const limit = Math.min(parseInt(req.query.limit) || 20, 100);
    const sort = ["price", "discount", "name"].includes(req.query.sort) ? req.query.sort : "price";
    const onSale = String(req.query.onSale) === "true";

    const store = await derived
      .collection("locations")
      .findOne({ _id: `${chain}:${locationId}` }, { projection: { location: 0 } });
    if (!store) {
      return res.status(404).json({ error: { code: "NOT_FOUND", message: "Store not found" } });
    }

    const candidates = await db
      .collection("items")
      .find({ words: { $all: tokens } })
      .project({ name: 1, brand: 1, size: 1, image: 1, upc: 1 })
      .limit(CANDIDATE_CAP)
      .toArray();

    const meta = {
      store: storeSummary(store),
      matchedItems: candidates.length,
      itemCapReached: candidates.length >= CANDIDATE_CAP, // refine q if true
    };
    if (!candidates.length) return res.json({ data: [], meta: { ...meta, totalAtStore: 0 } });

    const filter = {
      chain,
      locationKey: locationId,
      itemId: { $in: candidates.map((i) => i._id) },
      fetchedAt: { $gt: staleCutoff() },
      inStock: { $ne: false },
    };
    if (onSale) filter.onSale = true;

    const rows = await derived.collection("prices").find(filter).toArray();
    const itemMap = new Map(candidates.map((i) => [i._id, itemSummary(i)]));
    const results = joinStoreItems(rows, itemMap, sort);

    res.json({ data: results.slice(0, limit), meta: { ...meta, totalAtStore: results.length } });
  } catch (err) {
    next(err);
  }
});

export default router;
