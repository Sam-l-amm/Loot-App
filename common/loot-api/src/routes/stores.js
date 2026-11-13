import { Router } from "express";
import { getDerivedDb } from "../db.js";
import { parseGeo, findNearbyStores, isGeoIndexError, geoUnavailable } from "../geo.js";

const router = Router();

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

export default router;