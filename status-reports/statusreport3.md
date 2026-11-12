**CMSI 4071** Senior Project I, Fall 2026

<br>

## Project Status Report 3 - Week 11
**Period Covered:** 10/30/26 – 11/12/26


### Accomplishments since last report:
* **iOS Home Screen:** Set up the home screen in the Xcode project, giving the app its main layout and navigation to the grocery list and product search screens.

<br>

### Work in progress:
* **Architecture & Data Design:** The MongoDB schema for products, stores, and crowdsourced pricing data is still being finalized. The iOS client depends on this schema before the list and search screens can be finished.

<br>

### Scheduled tasks to be done by next report:
* **Grocery List and Product Search Screens:** Build out both screens using the sample data from the seed script, so the layouts are ready before live data is available.

* **iOS-to-Backend Connection:** Agree on how the iOS client will request data from the API, and set up the first test request from Xcode.

* **Sync Layer:** Build out the sync abstraction so backend changes (updated prices, new stores, schema changes) reach the client through a single path.

<br>

### Noteworthy risks, concerns, or problems:
* **Problem:** The iOS UI depends on backend data that is not finished. Until the schema is final and the scraped data is loaded, the screens cannot be tested against real product records. We also have not yet settled how the app will pull data from the API, and missing or inconsistent scraped fields could surface as errors in the app.

  * **Mitigation Plan:** Build the screens against sample data from the seed script, and keep the data models flexible so they can be adjusted once the response format is confirmed. Agree on the request and response format before writing the connection code.
