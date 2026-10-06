// Optional: loads sample data so you can test the UI. Skip if your scraper already filled MongoDB.
import { MongoClient } from 'mongodb';
const client = new MongoClient(process.env.MONGO_URI || 'mongodb://localhost:27017');
await client.connect();
const col = client.db(process.env.MONGO_DB || 'loot').collection(process.env.MONGO_COLLECTION || 'products');
const now = new Date();
const rows = [
  ['Large Eggs 12ct', 'Dairy & Eggs', 'Ralphs', 4.99, 3.49, 0.8],
  ['Whole Milk 1 gal', 'Dairy & Eggs', 'Vons', 4.29, 3.99, 1.2],
  ['Chicken Breast (lb)', 'Meat', 'Smart & Final', 3.99, 2.49, 2.1],
  ['Bananas (lb)', 'Produce', 'Ralphs', 0.69, 0.69, 0.8],
  ['Pasta Sauce 24oz', 'Pantry', 'Vons', 3.49, 1.99, 1.2],
  ['Cheerios 18oz', 'Pantry', 'Smart & Final', 5.99, 4.5, 2.1],
  ['Avocados 4ct', 'Produce', 'Ralphs', 5.99, 3.99, 0.8],
  ['Orange Juice 52oz', 'Beverages', 'Vons', 4.99, 4.99, 1.2],
];
await col.deleteMany({ _seed: true });
await col.insertMany(rows.map(([name, category, store, originalPrice, price, distanceMiles]) => ({
  _seed: true, name, category, store, distanceMiles, price, originalPrice,
  discountPercent: Math.round((1 - price / originalPrice) * 100),
  unit: 'each', validUntil: new Date(now.getTime() + 5 * 864e5), scrapedAt: now,
})));
console.log('Seeded', rows.length, 'products');
await client.close();