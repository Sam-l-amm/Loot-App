"""
Weekly-scrape-safe ingestion: Updates the database with 
new and changed products, without wiping the collection first.
Primarily checks for changes in price/discount, but also updates other fields like validTo and imageUrl if they change.
"""

import os
import sys
from datetime import datetime, timezone

sys.path.append(os.path.join(os.path.dirname(__file__), "..", "common"))
from mongo_import import get_db, sync_items

db = get_db("grocery_discounts")  # the real normalized DB, separate from grocery_discounts_raw

# Product identity: what makes two scraped entries "the same product".
# Does NOT include price/discount -- those are expected to change over time.
KEY_FIELDS = ["flyerId", "name", "brand"]

# Fields that get updated in place when they differ from what's stored.
UPDATE_FIELDS = ["price", "originalPrice", "discount", "validFrom", "validTo", "imageUrl"]


def normalize_item(raw: dict, flyer_id) -> dict:
    image_url = raw.get("cutout_image_url") or raw.get("clean_image_url")
    price = raw.get("price") or raw.get("current_price")
    try:
        price = float(price) if price is not None else None
    except (TypeError, ValueError):
        pass

    return {
        "flyerId": flyer_id,
        "name": raw.get("name"),
        "brand": raw.get("brand"),
        "price": price,
        "originalPrice": raw.get("original_price"),
        "discount": raw.get("discount"),
        "validFrom": raw.get("valid_from"),
        "validTo": raw.get("valid_to"),
        "imageUrl": image_url,
    }


def sync_flyer(flyer_id, items: list, merchant_id=None, chain=None, zips=None):
    """One call per flyer region, each time it's scraped."""
    docs = [normalize_item(raw, flyer_id) for raw in items]
    sync_items(db.discounts, docs, key_fields=KEY_FIELDS, update_fields=UPDATE_FIELDS)

    db.flyers.update_one(
        {"_id": flyer_id},
        {"$set": {
            "merchantId": merchant_id,
            "chain": chain,
            "zipsCovered": zips or [],
            "lastScraped": datetime.now(timezone.utc),
        }},
        upsert=True,
    )


def sync_all_regions_file(path="albertsons_all_regions.json"):
    import json
    with open(path) as f:
        data = json.load(f)
    for flyer_id_str, payload in data.items():
        sync_flyer(
            flyer_id=int(flyer_id_str),
            items=payload.get("items", []),
            merchant_id=5661,
            chain="Albertsons",
            zips=[z.split("(")[-1].rstrip(")") for z in payload.get("sample_zips", [])],
        )


if __name__ == "__main__":
    sync_all_regions_file()