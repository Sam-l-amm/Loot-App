import requests
import json
import time

def scan_zipcodes():
    # 1. Load the zipcode data from your JSON file
    try:
        with open('zipcodes.json', 'r', encoding='utf-8') as f:
            zipcode_data = json.load(f)
    except FileNotFoundError:
        print("Error: Please save your JSON data into a file named 'zipcodes.json'.")
        return

    # 2. Extract unique zipcodes (using a set prevents redundant API calls for the same zip)
    unique_zipcodes = set()
    for state, locations in zipcode_data.items():
        for location in locations:
            if "Zip" in location:
                unique_zipcodes.add(location["Zip"])

    print(f"Found {len(unique_zipcodes)} unique zipcodes. Starting scan...")

    # Dictionary to store responses, keyed by the zipcode
    all_responses = {}

    # 3. Iterate through all unique zipcodes and make the API request
    for zip_code in unique_zipcodes:
        print(f"Fetching data for zipcode: {zip_code}...")
        try:
            resp = requests.get(
                "https://backflipp.wishabi.com/flipp/items/search",
                params={"q": "milk", "postal_code": zip_code, "locale": "en-us"},
                timeout=15  # Added timeout to prevent hanging requests
            )
            resp.raise_for_status()
            data = resp.json()
            
            # Save the items for this zipcode
            all_responses[zip_code] = data.get("items", [])
            
        except requests.exceptions.RequestException as e:
            print(f"Error fetching data for {zip_code}: {e}")
            all_responses[zip_code] = {"error": str(e)}

        # 4. Rate limiting delay to avoid triggering anti-bot blocks (like Error 15)
        time.sleep(1.5)

    # 5. Save the collected responses to a new JSON file
    output_filename = "flipp_responses.json"
    with open(output_filename, 'w', encoding='utf-8') as out_file:
        json.dump(all_responses, out_file, indent=2)

    print(f"Finished! Responses successfully saved to {output_filename}")

if __name__ == "__main__":
    scan_zipcodes()