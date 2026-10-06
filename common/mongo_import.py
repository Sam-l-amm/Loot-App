
import os
import json
from dotenv import load_dotenv, find_dotenv             # pip install pymongo python-dotenv as a prerequisite
from pymongo import MongoClient, UpdateOne
 
# Walks up from wherever this file lives until it finds PROJ/.env,
# so it works no matter which chain folder calls it from.
load_dotenv(find_dotenv())
 
MONGO_URI = os.environ["MONGO_URI"]
 
 
def get_db(db_name="grocery_discounts_raw"):
    client = MongoClient(MONGO_URI)
    return client[db_name]
 
 
def import_files(files: dict, prefix: str, db_name="grocery_discounts_raw"):
    """
    files: {filename: base_collection_name}, paths relative to the caller's folder.
    prefix: chain name, prepended to each collection so chains never collide,
            e.g. prefix="costco" + base_name="all_regions" -> collection "costco_all_regions".
    """
    db = get_db(db_name)
 
    for filename, base_name in files.items():
        if not os.path.exists(filename):
            print(f"skip: {filename} not found")
            continue
 
        with open(filename, encoding="utf-8") as f:
            data = json.load(f)
 
        collection_name = f"{prefix}_{base_name}"
        collection = db[collection_name]
        collection.delete_many({})
 
        if isinstance(data, list):
            if data:
                collection.insert_many(data)
            count = len(data)
        elif isinstance(data, dict):
            docs = [{"key": k, "data": v} for k, v in data.items()]
            if docs:
                collection.insert_many(docs)
            count = len(docs)
        else:
            print(f"skip: {filename} has unexpected top-level type {type(data)}")
            continue
 
        print(f"{filename} -> db.{collection_name}: inserted {count} document(s)")

    def sync_items(collection, items: list, key_fields: list, update_fields: list):
        """
        Upserts items without wiping the collection first:
        - a product not already in the collection (by key_fields) is inserted as new
        - a product that already exists but has a different value in any of
            update_fields (price, discount, etc.) gets those fields updated
        - a product that already exists with no changes is left untouched

        key_fields MUST uniquely identify a product and must NOT include a field
        that changes over time (like price) -- if price were part of the key,
        a price change would look like a new product instead of an update.
        Good key: ["flyerId", "name", "brand"]. Good update fields: ["price",
        "originalPrice", "discount", "validTo", "imageUrl"].

        Returns counts so you can see what a scrape actually changed.
        """
        ops = []
        for item in items:
            filter_doc = {k: item.get(k) for k in key_fields}
            update_doc = {k: item.get(k) for k in update_fields}
            ops.append(UpdateOne(filter_doc, {"$set": update_doc}, upsert=True))

        if not ops:
            return {"new": 0, "updated": 0, "unchanged": 0}

        result = collection.bulk_write(ops, ordered=False)
        new = result.upserted_count
        updated = result.modified_count
        unchanged = result.matched_count - result.modified_count

        print(f"sync: {new} new, {updated} updated, {unchanged} unchanged "
            f"(of {len(items)} scraped)")
        return {"new": new, "updated": updated, "unchanged": unchanged}