**CMSI 4071** Senior Project I, Fall 2026

<br>

## Project Status Report 4 - Week 13
**Period Covered:** 11/13/26 – 11/24/26

*This report is based on the Status Update slide from the class presentation, which already counted as a written status report. It is documented here in the same format as the earlier reports so the repository stays consistent.*

<br>


### Accomplishments since last report:
* **iOS UI:** The base features are implemented, and the screens are ready and waiting on working API calls.
* **Geolocation:** Added the geolocation feature to the app.
* **Mapping:** Mapping is integrated into the app.
* **Store Locations:** Store locations now connect to the app.

<br>

### Work in progress:
* **Price Data Connection:** Linking price data from the backend to the app, and connecting stored prices to the app. The current API structure makes this hard to connect.
* **Unit Testing and API Bug Fixes:** Writing unit tests and fixing bugs in the API layer.

<br>

### Scheduled tasks to be done by next report:
* **Backend-Frontend Pipeline:** Get the pipeline working so it returns the correct store prices for the user's location.
* **Crowdsourcing Receipt Scanner:** Develop in-app scanner that uses the camera to capture receipts, then adds the item prices to the API for that store and location.
* **Sync Layer:** Build the sync abstraction so backend changes reach the client through a single path.

<br>

### Noteworthy risks, concerns, or problems:
* **Problem:** The pipeline does not yet return the correct store prices for the user's location, so prices cannot yet be shown for the exact store the user is near.

  * **Mitigation Plan:** Review how the pipeline is structured to confirm it relays the correct store and price data. Document the exact request format (endpoints, parameters, and how the location is passed) so the iOS client can call it correctly.
