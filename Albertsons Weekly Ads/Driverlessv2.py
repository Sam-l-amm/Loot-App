import asyncio
from selenium_driverless import webdriver
import os
import time

async def main():
    options = webdriver.ChromeOptions()
    download_dir = os.path.join(os.getcwd(), "ad_downloads")
    os.makedirs(download_dir, exist_ok=True)
    
    prefs = {
        "download.default_directory": download_dir,
        "download.prompt_for_download": False
    }
    options.add_experimental_option("prefs", prefs)

    async with webdriver.Chrome(options=options) as driver:
        # 1. Force the DevTools Protocol to explicitly allow background downloads
        await driver.execute_cdp_cmd("Browser.setDownloadBehavior", {
            "behavior": "allow",
            "downloadPath": download_dir,
            "eventsEnabled": True
        })

        await driver.get('https://www.albertsons.com/weeklyad', wait_load=True)
        print("Page loaded. Waiting for ad platform to initialize...")
        
        # Take the snapshot early in case the download starts during the sleep timer
        initial_files = set(os.listdir(download_dir))
        
        # Increased to 20 seconds to give you more time if you are clicking manually
        await driver.sleep(20) 
        
        print("Download tracking initiated, waiting for completion...")
        
        timeout = 60
        start_time = time.time()
        
        # 2. Catch the silent connection drop if the page closes unexpectedly
        try:
            while True:
                current_files = set(os.listdir(download_dir))
                new_files = current_files - initial_files
                finished_files = [f for f in new_files if not f.endswith('.crdownload')]
                
                if finished_files:
                    print(f"Success! Downloaded: {finished_files[0]}")
                    break
                    
                if time.time() - start_time > timeout:
                    print("Error: Timed out waiting for the download.")
                    break
                    
                await asyncio.sleep(1)
        except Exception as e:
            print(f"The connection to the browser dropped: {e}")

if __name__ == "__main__":
    asyncio.run(main())