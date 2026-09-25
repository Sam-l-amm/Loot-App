import sys
import os
 
# Reference the shared common/ folder one level up from this chain's folder.
sys.path.append(os.path.join(os.path.dirname(__file__), "..", "common"))
from mongo_import import import_files
 
FILES = {
    "albertsons_all_regions.json": "all_regions",
    "albertsons_sep16_22.json": "sep16_22",
    "albertsons_sep16_22_raw.json": "sep16_22_raw",
    "flipp_responses.json": "flipp_responses",
    "zipcodes.json": "zipcodes",
}
 
if __name__ == "__main__":
    import_files(FILES, prefix="albertsons")
 