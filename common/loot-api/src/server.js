import app from "./app.js";
import { connectDb, closeDb } from "./db.js";
import { apiKeys } from "./security.js";

// A public deployment must never run without API keys.
if (process.env.NODE_ENV === "production" && apiKeys().length === 0) {
  console.error("Refusing to start: set API_KEYS when NODE_ENV=production");
  process.exit(1);
}

await connectDb();

const port = process.env.PORT || 3000;
app.listen(PORT, '0.0.0.0', () => {
  console.log(`Server running on port ${PORT}`);
});

const server = app.listen(port, () =>
  console.log(
    `API running on port ${port} (${apiKeys().length ? "API key required" : "NO API key: development mode"})`
  )
);

// Hosting platforms stop containers with SIGTERM; close cleanly
const shutdown = () => server.close(async () => { await closeDb(); process.exit(0); });
process.on("SIGTERM", shutdown);
process.on("SIGINT", shutdown);
