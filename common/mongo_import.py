
import os
import json
from dotenv import load_dotenv, find_dotenv             # pip install pymongo python-dotenv as a prerequisite
from pymongo import MongoClient
 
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
 