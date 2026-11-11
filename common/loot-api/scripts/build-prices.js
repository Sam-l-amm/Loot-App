// build-prices.js
// Normalizes each chain's raw listings (Loot DB) into one shelfcheck.prices collection.
// Usage:  node --env-file=.env build-prices.js            (all chains)
//         node --env-file=.env build-prices.js ralphs     (one or more chains)
import { MongoClient } from "mongodb";

const client = new MongoClient(process.env.MONGODB_URI);
const BATCH = 1000;

// "$4.60" | "4.6" | 4.6 -> 4.6 ; null/garbage/0 -> null
const money = (v) => {
  if (v == null) return null;
  const n = typeof v === "number" ? v : Number(String(v).replace(/[^0-9.]/g, ""));
  return Number.isFinite(n) && n > 0 ? n : null;
};

// ---- Adapters: one per raw format. Each returns the common shape, or null to skip. ----

// Ralphs: { locationId, productId, upc, items: [{ size, soldBy, price: { regular, promo } }] }
function ralphs(d) {
  const it = d.items?.[0];
  const regular = money(it?.price?.regular);
  if (regular == null) return null;
  const promo = money(it.price.promo);
  const onSale = promo != null && promo < regular;
  return {
    chainProductId: d.productId,
    locationKey: d.locationId,
    postalCode: null,
    price: onSale ? promo : regular,
    regularPrice: regular,
    onSale,
    loyaltyPrice: null,
    promoLabels: [],
    size: it.size ?? null,
    soldBy: it.soldBy ?? "UNIT", // "WEIGHT" means price is per size unit (e.g. per lb)
    inStock: null,
  };
}

// Vons / Pavilions / Bristol Farms share one format:
// { shopId, postalCode, productId, regular_price, loyalty_price, on_sale,
//   original_price_if_on_sale, promotions: [{ offerLabelString }], in_stock, unit_pricing }
// ASSUMPTION: regular_price is the CURRENT shelf price (in the samples it is lower than
// original_price_if_on_sale whenever on_sale is true). Verify against the live store site.
function instacartStyle(d) {
  const current = money(d.regular_price) ?? money(d.loyalty_price);
  if (current == null) return null;
  const original = d.on_sale ? money(d.original_price_if_on_sale) : null;
  return {
    chainProductId: d.productId,
    locationKey: d.shopId,
    postalCode: d.postalCode ?? null,
    price: current,
    regularPrice: original ?? current,
    onSale: Boolean(d.on_sale) && original != null && original > current,
    loyaltyPrice: money(d.loyalty_price),
    // Labels like "Spend $35, save $5" are basket-level, so they are shown but never used for ranking.
    promoLabels: (d.promotions ?? []).map((p) => p.offerLabelString).filter(Boolean),
    size: d.unit_pricing ?? null,
    soldBy: "UNIT",
    inStock: d.in_stock ?? null,
  };
}

// Keys must match the "chain" values used in shelfcheck.items.sources[].chain
const CHAINS = {
  ralphs: { collection: "ralphs_listings", adapt: ralphs },
  vons: { collection: "Vons_listings", adapt: instacartStyle },
  pavilions: { collection: "Pavilions_listings", adapt: instacartStyle },
  bristol_farms: { collection: "Bristol_farms_listings", adapt: instacartStyle }, // check spelling in items.chains
};

await client.connect();
const loot = client.db("Loot");
const shelf = client.db("shelfcheck");
const prices = shelf.collection("prices");

// Map "chain:chainProductId" -> items._id, built from items.sources
const idMap = new Map();
for await (const it of shelf.collection("items").find({}, { projection: { sources: 1 } })) {
  for (const s of it.sources ?? []) idMap.set(`${s.chain}:${s.productId}`, it._id);
}
console.log(`Loaded ${idMap.size} source mappings from items`);

await prices.createIndex({ itemId: 1, price: 1 });
await prices.createIndex({ chain: 1, locationKey: 1 });
await prices.createIndex({ fetchedAt: 1 });

const wanted = process.argv.slice(2);

for (const [chain, cfg] of Object.entries(CHAINS)) {
  if (wanted.length && !wanted.includes(chain)) continue;

  const stats = { read: 0, written: 0, unmatched: 0, skipped: 0 };
  let ops = [];
  const flush = async () => {
    if (!ops.length) return;
    await prices.bulkWrite(ops, { ordered: false });
    stats.written += ops.length;
    ops = [];
  };

  for await (const d of loot.collection(cfg.collection).find()) {
    stats.read++;
    const n = cfg.adapt(d);
    if (!n) { stats.skipped++; continue; }

    const itemId = idMap.get(`${chain}:${n.chainProductId}`);
    if (!itemId) { stats.unmatched++; continue; }

    ops.push({
      replaceOne: {
        filter: { _id: `${chain}:${n.locationKey}:${n.chainProductId}` },
        replacement: { ...n, itemId, chain, fetchedAt: d.lastFetchedAt, firstSeenAt: d.firstSeenAt },
        upsert: true,
      },
    });
    if (ops.length >= BATCH) await flush();
  }
  await flush();
  console.log(chain, stats);
}

await client.close();