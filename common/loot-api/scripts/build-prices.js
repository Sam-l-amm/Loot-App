// build-prices.js
// Normalizes each chain's raw listings (Loot DB) into one shelfcheck.prices collection.
//
// Reads:   Loot.*_listings and <DB_NAME>.items
// Writes:  ONLY the target collection (default "prices") in <WRITE_DB_NAME>, and only documents it builds itself.
//          WRITE_DB_NAME defaults to DB_NAME. Set it in .env to write into a different database.
//
// Usage:
//   node --env-file=.env scripts/build-prices.js --dry-run            preview, writes NOTHING
//   node --env-file=.env scripts/build-prices.js ralphs               build one chain
//   node --env-file=.env scripts/build-prices.js                      build all chains
// Options:
//   --dry-run               read-only: uses MONGODB_URI, reports what would be created/replaced
//   --collection=NAME       write to another collection (e.g. prices_staging)
//   --db=NAME               write to another database (overrides WRITE_DB_NAME)
//   --force                 skip the "foreign documents" safety check (not recommended)
import { MongoClient } from "mongodb";

const args = process.argv.slice(2);
const flags = args.filter((a) => a.startsWith("--"));
const wanted = args.filter((a) => !a.startsWith("--"));

const DRY_RUN = flags.includes("--dry-run");
const FORCE = flags.includes("--force");
const TARGET = flags.find((f) => f.startsWith("--collection="))?.split("=")[1] ?? "prices";
const SOURCE_DB = process.env.DB_NAME ?? "shelfcheck";
const WRITE_DB =
  flags.find((f) => f.startsWith("--db="))?.split("=")[1] ?? process.env.WRITE_DB_NAME ?? SOURCE_DB;
const FORBIDDEN_DBS = new Set(["Loot", "admin", "local", "config"]); // never write here
const TAG = "build-prices"; // stamped on every document this script writes
const PROTECTED = new Set(["items", "catalog", "locations", "meta"]);
const BATCH = 1000;

if (FORBIDDEN_DBS.has(WRITE_DB) || !/^[A-Za-z0-9_-]+$/.test(WRITE_DB)) {
  console.error(`Refusing to write to database "${WRITE_DB}".`);
  process.exit(1);
}
if (!/^[A-Za-z0-9_]+$/.test(TARGET) || PROTECTED.has(TARGET)) {
  console.error(`Refusing to use "${TARGET}" as the target collection.`);
  process.exit(1);
}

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

// Dry run connects with the regular (read-only) URI, so it cannot write even by accident.
const uri = DRY_RUN
  ? process.env.MONGODB_URI
  : process.env.MONGODB_WRITE_URI ?? process.env.MONGODB_URI;
const client = new MongoClient(uri);
await client.connect();

const loot = client.db("Loot");
const source = client.db(SOURCE_DB);
const prices = client.db(WRITE_DB).collection(TARGET);

console.log(
  `Mode: ${DRY_RUN ? "DRY RUN (no writes)" : "WRITE"} | reading items from: ${SOURCE_DB} | target: ${WRITE_DB}.${TARGET}`
);

// Safety check: the target must be empty or contain only documents this script built.
const existingCount = await prices.estimatedDocumentCount();
const foreign = await prices.findOne({ builtBy: { $ne: TAG } }, { projection: { _id: 1 } });
console.log(`Target currently has ~${existingCount} documents${foreign ? " (includes documents NOT built by this script)" : ""}`);

if (foreign && !FORCE) {
  if (DRY_RUN) {
    console.warn("A real run would be REFUSED: the target contains documents this script did not create.");
  } else {
    console.error(
      `Aborting: ${TARGET} contains documents this script did not create.\n` +
        `Use --collection=<new name> to write somewhere else, or --force if you are certain.`
    );
    await client.close();
    process.exit(1);
  }
}

// Map "chain:chainProductId" -> items._id, built from items.sources
const idMap = new Map();
for await (const it of source.collection("items").find({}, { projection: { sources: 1 } })) {
  for (const s of it.sources ?? []) idMap.set(`${s.chain}:${s.productId}`, it._id);
}
console.log(`Loaded ${idMap.size} source mappings from items`);

if (!DRY_RUN) {
  // Indexes only add lookup structures; they never change document data.
  await prices.createIndex({ itemId: 1, price: 1 });
  await prices.createIndex({ chain: 1, locationKey: 1, itemId: 1 }); // item lookup at one store
  await prices.createIndex({ onSale: 1, chain: 1, locationKey: 1 }); // deals feed
  await prices.createIndex({ fetchedAt: 1 });
}

const builtAt = new Date();

for (const [chain, cfg] of Object.entries(CHAINS)) {
  if (wanted.length && !wanted.includes(chain)) continue;

  const stats = DRY_RUN
    ? { read: 0, skipped: 0, unmatched: 0, wouldCreate: 0, wouldReplace: 0 }
    : { read: 0, skipped: 0, unmatched: 0, created: 0, replaced: 0 };
  const samples = [];
  let ops = [];

  const flush = async () => {
    if (!ops.length) return;
    if (DRY_RUN) {
      const ids = ops.map((o) => o.replaceOne.filter._id);
      const existing = await prices.countDocuments({ _id: { $in: ids } });
      stats.wouldReplace += existing;
      stats.wouldCreate += ids.length - existing;
      if (samples.length < 2) samples.push(ops[0].replaceOne.replacement);
    } else {
      const r = await prices.bulkWrite(ops, { ordered: false });
      stats.created += r.upsertedCount;
      stats.replaced += r.matchedCount;
    }
    ops = [];
  };

  for await (const d of loot.collection(cfg.collection).find()) {
    stats.read++;
    const n = cfg.adapt(d);
    if (!n) { stats.skipped++; continue; }

    const itemId = idMap.get(`${chain}:${n.chainProductId}`);
    if (!itemId) { stats.unmatched++; continue; }

    const _id = `${chain}:${n.locationKey}:${n.chainProductId}`;
    ops.push({
      replaceOne: {
        filter: { _id },
        replacement: {
          ...n,
          itemId,
          chain,
          fetchedAt: d.lastFetchedAt,
          firstSeenAt: d.firstSeenAt,
          builtBy: TAG,
          builtAt,
        },
        upsert: true,
      },
    });
    if (ops.length >= BATCH) await flush();
  }
  await flush();

  console.log(chain, stats);
  if (DRY_RUN && samples.length) console.log("  sample rows:", JSON.stringify(samples, null, 2));
}

await client.close();
