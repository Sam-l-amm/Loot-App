import { MongoClient } from "mongodb";

const client = new MongoClient(process.env.MONGODB_URI);
let db;
let derivedDb;

export async function connectDb() {
  await client.connect();
  db = client.db(process.env.DB_NAME);
  // Data this project builds itself (prices, store coordinates). Defaults to the same database.
  derivedDb = client.db(process.env.WRITE_DB_NAME ?? process.env.DB_NAME);
  console.log(
    `Connected to MongoDB (items: ${db.databaseName}, prices/locations: ${derivedDb.databaseName})`
  );
  return db;
}

// Source data: items
export function getDb() {
  if (!db) throw new Error("Database not connected");
  return db;
}

// Built data: prices and locations (with coordinates)
export function getDerivedDb() {
  if (!derivedDb) throw new Error("Database not connected");
  return derivedDb;
}

export async function closeDb() {
  await client.close();
}
