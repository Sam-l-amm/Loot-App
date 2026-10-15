**CMSI 4071** Senior Project I, Fall 2026

<br>

## Project Status Report 1 - Week 7
**Period Covered:** 10/1/26 – 10/15/26


### Accomplishments since last report:
* **Software Development Plan Completed:** Finished and submitted the full SDP, covering the plan introduction, project deliverables, hardware/software resource needs, project organization and role assignments, and a Gantt chart mapping task ownership across the remaining weeks of the semester.

* **Software Requirements Specification Completed:** Submitted the SRS two weeks prior, defining Loot's functional, performance, and environment requirements.

<br>

### Scheduled tasks to be done by next report:
* **Architecture & Data Design:** Finalize the system architecture and component interfaces — the iOS client's internal architecture (MVVM structure for the list, search, and price-comparison views), the REST API contract between the iOS client and backend, and the MongoDB schema for products, stores, and crowdsourced pricing data.

* **Backend / API Foundation:** Stand up the Python/FastAPI backend skeleton — core endpoints for product search, store lookup, and price comparison — along with the initial data models and request/response contracts the iOS client will build against.

* **iOS UI Foundation:** Begin Xcode project setup and foundational implementation — grocery list and product search screens, wired to the backend's initial endpoints.

<br>

### Noteworthy risks, concerns, or problems:
* **Risk:** Access to store pricing data itself isn't the main concern — some stores (e.g. Albertsons) already have data that's scrapable and in hand. The bigger open question is pipelining: turning that raw sourced data into something an iOS app can reliably work off of, so that when something changes on the backend (updated prices, a new store added, a schema change) it's actually reflected in the UI without the two sides drifting out of sync.

  * **Mitigation Plan:** Build the data pipeline as a proven, end-to-end path (source → backend → API → UI) with a small number of stores first, rather than trying to onboard every store at once. Keep the sync layer as its own abstraction so backend-side changes have one clear path to the client instead of needing to be hand-propagated.
