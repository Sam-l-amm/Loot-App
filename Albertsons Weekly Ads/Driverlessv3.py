import numpy as np

_orig_cross = np.cross
def _cross_safe(a, b, *args, **kwargs):
    a, b = np.asarray(a), np.asarray(b)
    if not args and not kwargs and a.shape[-1] == 2 and b.shape[-1] == 2:
        return a[..., 0] * b[..., 1] - a[..., 1] * b[..., 0]
    return _orig_cross(a, b, *args, **kwargs)
np.cross = _cross_safe

import os
import glob
import time
import pymupdf
import json
import re
from selenium_driverless import webdriver
from selenium_driverless.types.by import By
import asyncio
import requests
import base64


def process_pdfs_to_json(download_dir):
    """Reads all PDFs in the directory, extracts text, and finds prices/products."""
    print("Processing downloaded PDFs...")
    pdf_files = glob.glob(os.path.join(download_dir, "*.pdf"))
    
    if not pdf_files:
        print("No PDFs found to process.")
        return

    all_products = []
    
    # Regex to find prices like $1.99, 2/$5, or 99¢
    price_pattern = re.compile(r'(\$\d+\.\d{2}|\d+\/\$\d+|\d+¢)')

    for pdf_path in pdf_files:
        doc = pymupdf.open(pdf_path)
        for page_num, page in enumerate(doc):
            text = page.get_text("text")
            lines = text.split('\n')
            
            # Basic parsing: When we find a price, we assume the lines right before/after it are the product name/details
            for i, line in enumerate(lines):
                match = price_pattern.search(line)
                if match:
                    price = match.group(1)
                    # Grab surrounding text for context (usually contains the product name)
                    product_name = lines[i-1].strip() if i > 0 else "Unknown Product"
                    details = lines[i+1].strip() if i < len(lines)-1 else ""
                    
                    all_products.append({
                        "product": product_name,
                        "price": price,
                        "details": details,
                        "source_file": os.path.basename(pdf_path),
                        "page": page_num + 1
                    })
        doc.close()

    # Save to JSON
    output_file = "albertsons_products.json"
    with open(output_file, "w", encoding="utf-8") as f:
        json.dump(all_products, f, indent=4)
        
    print(f"Success! Extracted {len(all_products)} items to {output_file}")


async def main():
    options = webdriver.ChromeOptions()
    download_dir = os.path.join(os.getcwd(), "ad_downloads")
    os.makedirs(download_dir, exist_ok=True)

    async with webdriver.Chrome(options=options) as driver:
        await driver.execute_cdp_cmd("Browser.setDownloadBehavior", {
            "behavior": "allow",
            "downloadPath": download_dir,
            "eventsEnabled": True
        })

        await driver.get('https://www.albertsons.com/weeklyad', wait_load=True)
        print("Page loaded. Waiting for ad platform to initialize...")
        await driver.sleep(10)

        try:
            print("Looking for the print/download button...")
            download_btn = await driver.find_element(By.XPATH, '//*[@id="printAdBtn"]', timeout=10)
            await driver.execute_script("arguments[0].click();", download_btn)
            await driver.sleep(2)

            items = await driver.find_elements(By.XPATH, '//*[@id="printDropdownMenu"]//li/a')
            print(f"Found {len(items)} items to download.")

            for i, item in enumerate(items):
                label = (await item.get_attribute('textContent') or '').strip()
                print(f"Item {i+1}: {label!r}")

                await driver.execute_script("arguments[0].click();", item)
                await driver.sleep(2)  # let whatever the click changes (page swap/render) settle

                result = await driver.execute_cdp_cmd("Page.printToPDF", {
                    "printBackground": True,
                    "landscape": False,
                })
                pdf_bytes = base64.b64decode(result["data"])
                out_path = os.path.join(download_dir, f"ad_{i+1}.pdf")
                with open(out_path, "wb") as f:
                    f.write(pdf_bytes)
                print(f"Saved {out_path}")

        except Exception as e:
            print(f"Could not interact with download menu: {e}")

    process_pdfs_to_json(download_dir)

asyncio.run(main())