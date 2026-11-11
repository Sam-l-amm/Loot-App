import { MongoClient } from "mongodb";

const client = new MongoClient(process.env.MONGODB_URI);
let db;

export async function connectDb() {
  await client.connect();
  db = client.db(process.env.DB_NAME);
  console.log(`Connected to MongoDB (${process.env.DB_NAME})`);
  return db;
}

export function getDb() {
  if (!db) throw new Error("Database not connected");
  return db;
}

export async function closeDb() {
  await client.close();
}