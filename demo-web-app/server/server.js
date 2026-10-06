import express from 'express';
import cors from 'cors';
import { MongoClient } from 'mongodb';

const URI = process.env.MONGO_URI || 'mongodb://localhost:27017';
const DB = process.env.MONGO_DB || 'grocery_discounts_raw';
const DEFAULT_COLLECTION = process.env.MONGO_COLLECTION || 'albertsons_sep16_22_raw';

const client = new MongoClient(URI);
await client.connect();
const db = client.db(DB);
console.log(`Connected to database "${DB}"`);

// Accepts 3.99, "3.99" or "$3.99". Anything else (e.g. "2 for $5", "") returns null so it gets flagged.
function toNumber(v) {
  if (typeof v === 'number') return v;
  const m = String(v ?? '').trim().match(/^\$?(\d+(?:\.\d+)?)$/);
  return m ? parseFloat(m[1]) : null;
}

// Flyer-response documents hold many products in one list. Find that list wherever it lives.
function findItems(doc) {
  return [doc.data, doc.data?.items, doc.items, doc.data?.products, doc.products].find(Array.isArray) ?? null;
}

// Maps a raw product to the shape the page uses. Handles both field-naming styles we've seen:
//   style A: price, valid_from, cutout_image_url, ...
//   style B: current_price, original_price, merchant_name, _L1/_L2, clean_image_url, ...
// Edit here if the scraper's field names change.
function normalize(d, ctx = {}) {
  const price = toNumber(d.current_price ?? d.price);
  const originalPrice = toNumber(d.original_price);
  const computed = originalPrice && price != null && originalPrice > price
    ? Math.round((1 - price / originalPrice) * 100) : null;
  return {
    _id: d._id ?? `${ctx.docId}:${ctx.i}`,
    name: d.name ?? null,
    brand: d.brand ?? null,
    store: d.merchant_name ?? null,
    category: d._L2 ?? d._L1 ?? null,
    price,
    priceRaw: d.current_price ?? d.price ?? null,
    originalPrice,
    priceNote: d.post_price_text ?? d.sale_story ?? d.pre_price_text ?? null,
    discount: d.discount ?? computed,
    validFrom: d.valid_from ?? null,
    validTo: d.valid_to ?? null,
    image: d.clean_image_url ?? d.clipping_image_url ?? d.cutout_image_url ?? null,
    flyerId: d.flyer_id ?? ctx.flyerKey ?? null,
    zips: ctx.zips ?? null,
    raw: d,
  };
}

const app = express();
app.use(cors());

app.get('/api/collections', async (_req, res) => {
  const cols = await db.listCollections().toArray();
  res.json({ collections: cols.map((c) => c.name).sort(), default: DEFAULT_COLLECTION });
});

app.get('/api/items', async (req, res) => {
  const name = req.query.collection || DEFAULT_COLLECTION;
  const exists = (await db.listCollections({ name }).toArray()).length > 0;
  if (!exists) return res.status(404).json({ error: `Collection "${name}" not found` });
  const docs = await db.collection(name).find().limit(200).toArray();
  const rows = docs.flatMap((doc) => {
    const items = findItems(doc);
    if (!items) return [normalize(doc)]; // flat collection: the document is the product
    const ctx = { docId: String(doc._id), flyerKey: doc.key, zips: doc.data?.sample_zips };
    return items.map((item, i) => normalize(item, { ...ctx, i }));
  });
  res.json(rows.slice(0, 5000));
});

app.listen(4000, () => console.log('API on http://localhost:4000'));