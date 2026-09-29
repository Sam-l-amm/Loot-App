import requests, time, json

MERCHANT_ID = 5661  # Albertsons banner specifically
BASE = "https://backflipp.wishabi.com/flipp"

candidate_zips = {
    "Los Angeles, CA": "90045", "San Diego, CA": "92101", "Sacramento, CA": "95814",
    "Las Vegas, NV": "89101", "Phoenix, AZ": "85001", "Tucson, AZ": "85701",
    "Denver, CO": "80202", "Salt Lake City, UT": "84101", "Boise, ID": "83702",
    "Pocatello, ID": "83201", "Billings, MT": "59101", "Cheyenne, WY": "82001",
    "Albuquerque, NM": "87101", "El Paso, TX": "79901", "Portland, OR": "97201",
    "Seattle, WA": "98112", "Spokane, WA": "99201", "New Orleans, LA": "70112",
    "Baton Rouge, LA": "70801", "Anchorage, AK": "99501",
}

# Step 1: discover distinct flyer regions
regions = {}
for label, zip_code in candidate_zips.items():
    try:
        data = requests.get(f"{BASE}/flyers", params={"postal_code": zip_code}, timeout=10).json()
        matches = [f for f in data.get("flyers", []) if f.get("merchant_id") == MERCHANT_ID and f.get("name") == "Weekly Ad"]
        if matches:
            f = matches[0]
            regions.setdefault(f["id"], []).append(f"{label} ({zip_code})")
            print(f"{label:22s} -> flyer {f['id']}")
        else:
            print(f"{label:22s} -> no Albertsons flyer nearby")
    except Exception as e:
        print(f"{label:22s} -> ERROR {e}")
    time.sleep(0.5)  # be polite to an undocumented public endpoint

print(f"\nFound {len(regions)} distinct region(s)")

# Step 2: pull full item list for each distinct region
all_items = {}
for flyer_id, zips in regions.items():
    resp = requests.get(f"{BASE}/flyers/{flyer_id}", timeout=10).json()
    items = resp.get("items", [])
    all_items[flyer_id] = {"sample_zips": zips, "item_count": len(items), "items": items}
    print(f"flyer {flyer_id}: {len(items)} items ({zips[0]})")
    time.sleep(0.5)

with open("albertsons_all_regions.json", "w") as f:
    json.dump(all_items, f, indent=2)

print("\nSaved to albertsons_all_regions.json")