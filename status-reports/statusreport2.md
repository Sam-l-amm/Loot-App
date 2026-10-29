**CMSI 4071** Senior Project I, Fall 2026

<br>

## Project Status Report 2 - Week 9
**Period Covered:** 10/16/26 – 10/29/26


### Accomplishments since last report:
* **Backend / API Foundation:** Stood up the Python/FastAPI backend skeleton with core endpoints for product search, store lookup, and price comparison, along with the initial data models and request/response contracts the iOS client builds against.

* **Frontend UI Foundation:** Completed Xcode and NodeJS web app project setup and foundational implementation of the grocery list and product search screens, wired to the backend's initial endpoints.

* **Multi-Store Product Data Integration:** Fully integrated product information for multiple stores, including Albertsons, Kroger, Vons, and Bristol Farms, proving out the source → backend → API → UI path with more than one store.

<br>

### Work in progress:
* **Architecture & Data Design:** Finalizing the system architecture and component interfaces, including the iOS client's internal MVVM structure for the list, search, and price-comparison views, the REST API contract between the iOS client and backend, and the MongoDB schema for products, stores, and crowdsourced pricing data.

<br>

### Scheduled tasks to be done by next report:
* **Complete Architecture & Data Design:** Finalize and document the remaining architecture, API contract, and schema decisions.

* **Price Comparison Feature:** Implement the price-comparison view on the iOS client, backed by the multi-store data.

* **Sync Layer / Data Pipeline Hardening:** Build out the sync abstraction so backend changes (updated prices, new stores, schema changes) reach the client through a single path.

<br>

### Noteworthy risks, concerns, or problems:
* **Problem:** Identifying and attaching UPC codes to product records that are missing them. The current approach uses a multi-tiered AI analysis system that verifies each product against a global product database. This is costly to run, and the matching algorithm allows too much inconsistency, which makes it slow and inaccurate. Unreliable UPCs undermine cross-store price comparison, since the same product can't be confidently matched across Albertsons, Kroger, Vons, and Bristol Farms.

  * **Mitigation Plan:**
    * **Deterministic matching first, AI last:** Resolve products in a cascade: use the store-supplied UPC when present, then exact match on normalized brand + name + size, then fuzzy matching, and send only the unresolved remainder to the AI tier. This should cut AI calls (and cost) substantially.
    * **Constrain the AI's job:** Instead of asking the model to identify a product open-endedly, retrieve a short list of candidate matches from the global database and have the model choose among them (or return "no match") using fixed, structured output and low temperature. This removes most of the run-to-run inconsistency.
    * **Confidence thresholds:** Auto-accept high-confidence matches, route mid-confidence matches to a small manual review queue, and leave low-confidence products unmatched rather than guessing.
    * **Cache every resolved match:** Store the mapping (store + store SKU → UPC) so each product is resolved only once, and re-run matching only for new or changed items.
    * **Move it out of the request path:** Run UPC resolution as an offline batch job so speed doesn't affect the app experience.
    * **Graceful fallback:** Products without a verified UPC remain searchable and comparable using normalized names and sizes, so UPC matching improves the data but doesn't block the app.