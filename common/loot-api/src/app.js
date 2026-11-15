import express from "express";
import itemsRouter from "./routes/items.js";
import storesRouter from "./routes/stores.js";
import dealsRouter from "./routes/deals.js";
import { corsMiddleware, rateLimiter, apiKeyAuth } from "./security.js";

const app = express();

// Behind a hosting proxy (Render, Fly, Tailscale Funnel...), set TRUST_PROXY=1 so rate limiting
// sees the real client IP instead of the proxy's.
const proxyHops = Number(process.env.TRUST_PROXY);
if (proxyHops > 0) app.set("trust proxy", proxyHops);

app.use(corsMiddleware());
app.use(express.json());

app.get("/health", (req, res) => res.json({ status: "ok" })); // open, for uptime checks

// Everything under /v1 is rate limited first, then requires an API key (when API_KEYS is set)
app.use("/v1", rateLimiter(), apiKeyAuth);
app.use("/v1/items", itemsRouter);
app.use("/v1/stores", storesRouter);
app.use("/v1/deals", dealsRouter);

// Unknown routes
app.use((req, res) => {
  res.status(404).json({ error: { code: "NOT_FOUND", message: "Route not found" } });
});

// Central error handler: one consistent error shape for web and Swift clients
app.use((err, req, res, next) => {
  console.error(err);
  res.status(500).json({ error: { code: "INTERNAL", message: "Something went wrong" } });
});

export default app;
