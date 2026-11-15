import { Router } from "express";
import { getDb, getDerivedDb } from "../db.js";
import { parseGeo, findNearbyStores, isGeoIndexError, geoUnavailable } from "../geo.js";
import {
  staleCutoff,
  tokenize,
  buildDealsPipeline,
  shapeDeals,
  fetchItems,
  storeSummary,
} from "../pricing.js";

const router = Router();
const MAX_STORES = 25; // nearest stores considered in nearby mode
const ITEM_FILTER_CAP = 5000; // max items matched by q

const bad = (res, message) =>
  res.status(400).json({ error: { code: "BAD_REQUEST", message } });

// GET /v1/deals?lat=&lng=&radiusMiles=&chain=&minDiscount=&q=&limit=       deals near a point
// GET /v1/deals?chain=ralphs&locationId=70300185&minDiscount=&q=&limit=    deals at one store
// One entry per item per chain (the cheapest store), biggest discount first.
router.get("/", async (req, res, next) => {
  try {
    const db = getDb();
    const derived = getDerivedDb();

    const chain = req.query.chain ? String(req.query.chain).toLowerCase() : undefined;
    const locationId = req.query.locationId ? String(req.query.locationId) : undefined;
    const limit = Math.min(parseInt(req.query.limit) || 20, 100);
    const minDiscount = Math.min(Math.max(Number(req.query.minDiscount) || 1, 0), 100);

    // 1. Which stores?
    let stores;
    if (locationId) {
      if (!chain) return bad(res, "chain is required together with locationId");
      const store = await derived
        .collection("locations")
        .findOne({ _id: `${chain}:${locationId}` }, { projection: { location: 0 } });
      if (!store) {
        return res.status(404).json({ error: { code: "NOT_FOUND", message: "Store not found" } });
      }
      stores = [store];
    } else {
      const geo = parseGeo(req.query);
      if (!geo) return bad(res, "Provide lat and lng, or chain and locationId");
      stores = await findNearbyStores(derived, { ...geo, chain, limit: MAX_STORES });
    }
    const meta = { storesSearched: stores.length, minDiscount };
    if (!stores.length) return res.json({ data: [], meta });

    // 2. Optional keyword filter
    let itemIds;
    const tokens = tokenize(req.query.q);
    if (tokens.length) {
      const found = await db
        .collection("items")
        .find({ words: { $all: tokens } })
        .project({ _id: 1 })
        .limit(ITEM_FILTER_CAP)
        .toArray();
      if (!found.length) return res.json({ data: [], meta });
      itemIds = found.map((i) => i._id);
    }

    // 3. Deals
    const groups = await derived
      .collection("prices")
      .aggregate(buildDealsPipeline({ stores, cutoff: staleCutoff(), minDiscount, itemIds, limit }), {
        allowDiskUse: true,
      })
      .toArray();

    const itemMap = await fetchItems(db, [...new Set(groups.map((g) => g.best.itemId))]);
    const storeByKey = new Map(stores.map((s) => [`${s.chain}:${s.locationId}`, s]));

    res.json({ data: shapeDeals(groups, storeByKey, itemMap), meta });
  } catch (err) {
    if (isGeoIndexError(err)) return geoUnavailable(res);
    next(err);
  }
});

export default router;
