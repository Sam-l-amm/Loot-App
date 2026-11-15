// Shared helpers for price queries. Nothing in here touches the database directly,
// so it can be unit-tested on its own.

// Ignore price rows older than this many days. Override with PRICE_MAX_AGE_DAYS in .env
// (e.g. 60 while developing against an older scrape).
const configuredAge = Number(process.env.PRICE_MAX_AGE_DAYS);
export const STALE_DAYS = configuredAge > 0 ? configuredAge : 7;
export const staleCutoff = () => new Date(Date.now() - STALE_DAYS * 24 * 3600 * 1000);

export const tokenize = (q) =>
  String(q ?? "")
    .toLowerCase()
    .split(/\s+/)
    .filter(Boolean);

// Percent off regularPrice (rounded). 0 when there is no usable regular price.
export const DISCOUNT_PCT = {
  $cond: [
    { $gt: ["$regularPrice", 0] },
    {
      $round: [
        { $multiply: [{ $divide: [{ $subtract: ["$regularPrice", "$price"] }, "$regularPrice"] }, 100] },
        0,
      ],
    },
    0,
  ],
};

export function discountOf(row) {
  if (!(row.regularPrice > 0)) return 0;
  return Math.round(((row.regularPrice - row.price) / row.regularPrice) * 100);
}

export const itemSummary = (i) =>
  i && {
    _id: i._id,
    name: i.name,
    brand: i.brand ?? null,
    size: i.size ?? null,
    image: i.image ?? null,
    upc: i.upc ?? null,
  };

export const storeSummary = (s) => ({
  chain: s.chain,
  locationId: s.locationId,
  name: s.name ?? null,
  address: s.address ?? null,
  distanceMiles: s.distanceMiles ?? null,
  geoPrecision: s.geoPrecision ?? null,
});

// Map of items._id -> item summary, read from the source database.
export async function fetchItems(db, ids) {
  if (!ids.length) return new Map();
  const items = await db
    .collection("items")
    .find({ _id: { $in: ids } })
    .project({ name: 1, brand: 1, size: 1, image: 1, upc: 1 })
    .toArray();
  return new Map(items.map((i) => [i._id, itemSummary(i)]));
}

// Deals across a set of stores: one entry per (item, chain), keeping the cheapest store,
// biggest discounts first. Rows for stores/items that are stale, out of stock or not on sale are excluded.
export function buildDealsPipeline({ stores, cutoff, minDiscount = 1, itemIds, limit = 20 }) {
  const match = {
    onSale: true,
    fetchedAt: { $gt: cutoff },
    inStock: { $ne: false }, // null (unknown) is allowed
    $or: stores.map((s) => ({ chain: s.chain, locationKey: s.locationId })),
  };
  if (itemIds) match.itemId = { $in: itemIds };

  return [
    { $match: match },
    { $addFields: { discountPct: DISCOUNT_PCT } },
    { $match: { discountPct: { $gte: minDiscount } } },
    { $sort: { price: 1 } },
    {
      $group: {
        _id: { itemId: "$itemId", chain: "$chain" },
        best: { $first: "$$ROOT" },
        stores: { $push: { locationKey: "$locationKey", price: "$price" } },
      },
    },
    { $sort: { "best.discountPct": -1, "best.price": 1 } },
    { $limit: limit },
  ];
}

// Turns grouped rows into API deals. Among stores tied for the best price, picks the nearest.
export function shapeDeals(groups, storeByKey, itemMap) {
  return groups
    .map((g) => {
      const b = g.best;
      const item = itemMap.get(b.itemId);
      if (!item) return null;

      const nearest = g.stores
        .filter((s) => s.price === b.price)
        .map((s) => storeByKey.get(`${b.chain}:${s.locationKey}`))
        .filter(Boolean)
        .sort((x, y) => (x.distanceMeters ?? 0) - (y.distanceMeters ?? 0))[0];

      return {
        item,
        chain: b.chain,
        price: b.price,
        regularPrice: b.regularPrice,
        discountPct: b.discountPct,
        savings: Math.round((b.regularPrice - b.price) * 100) / 100,
        promoLabels: b.promoLabels ?? [],
        size: b.size ?? null,
        soldBy: b.soldBy ?? "UNIT",
        store: nearest ? storeSummary(nearest) : null,
        storesWithDeal: g.stores.length,
        fetchedAt: b.fetchedAt,
      };
    })
    .filter(Boolean);
}

// Joins price rows at ONE store with item info and sorts them.
export function joinStoreItems(rows, itemMap, sort = "price") {
  const out = rows
    .map((r) => {
      const item = itemMap.get(r.itemId);
      if (!item) return null;
      return {
        item,
        price: r.price,
        regularPrice: r.regularPrice,
        onSale: Boolean(r.onSale),
        discountPct: discountOf(r),
        loyaltyPrice: r.loyaltyPrice ?? null,
        promoLabels: r.promoLabels ?? [],
        size: r.size ?? null,
        soldBy: r.soldBy ?? "UNIT",
        inStock: r.inStock ?? null,
        fetchedAt: r.fetchedAt,
      };
    })
    .filter(Boolean);

  const byPrice = (a, b) => a.price - b.price;
  const sorters = {
    price: byPrice,
    discount: (a, b) => b.discountPct - a.discountPct || byPrice(a, b),
    name: (a, b) => String(a.item.name ?? "").localeCompare(String(b.item.name ?? "")),
  };
  return out.sort(sorters[sort] ?? byPrice);
}
