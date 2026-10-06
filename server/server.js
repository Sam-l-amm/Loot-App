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

// Accepts 3.99, "3.99" or "$3.99". Anything else (e.g. "2 for $5") returns null so it gets flagged.
function toNumber(v) {
  if (typeof v === 'number') return v;
  const m = String(v ?? '').trim().match(/^\$?(\d+(?:\.\d+)?)$/);
  return m ? parseFloat(m[1]) : null;
}

// Maps a raw flyer document to the shape the page uses. Edit here if field names change.
function normalize(d) {
  return {
    _id: d._id,
    name: d.name ?? null,
    brand: d.brand ?? null,
    price: toNumber(d.price),
    priceRaw: d.price ?? null,
    discount: d.discount ?? null,
    validFrom: d.valid_from ?? null,
    validTo: d.valid_to ?? null,
    image: d.cutout_image_url ?? null,
    flyerId: d.flyer_id ?? null,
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
  const docs = await db.collection(name).find().limit(1000).toArray();
  res.json(docs.map(normalize));
});

app.listen(4000, () => console.log('API on http://localhost:4000'));