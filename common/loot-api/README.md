# ShelfCheck API

Backend for the grocery-deals app: search products, compare prices across nearby stores, find deals.
The web and iOS apps call this API; they never talk to MongoDB directly.

## Quick start

    npm install
    copy .env.example .env      # then fill in the values
    npm run dev                 # http://localhost:3000

Check it: `Invoke-RestMethod http://localhost:3000/health`

## Commands

| Command | What it does |
|---|---|
| `npm run dev` | Start the API with auto-restart |
| `npm start` | Start the API (reads `.env`) |
| `npm run start:prod` | Start for hosting (reads real environment variables) |
| `npm test` | Run all tests (some need the database) |
| `npm run enrich-locations:dry` / `enrich-locations` | Preview / write store coordinates |
| `npm run build-prices:dry` / `build-prices` | Preview / write the prices collection |
| `npm run sync-atlas:dry` / `sync-atlas` | Check size / upload items, locations and prices to MongoDB Atlas |

## Layout

- `src/` the API (`routes/` has items, stores, deals)
- `scripts/` data jobs: `enrich-locations`, `build-prices`
- `data/` scraper location export and optional manual coordinates
- `tests/` unit tests (no database) and integration tests (database)
- `swift/` Swift package `ShelfCheckKit` for the iOS app, plus examples

## More

- Hosting and sharing the API: `DEPLOY.md`
- Swift client: `swift/README.md`

Never commit `.env`.
