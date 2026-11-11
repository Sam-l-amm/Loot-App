import express from "express";
import cors from "cors";
import itemsRouter from "./routes/items.js";
import storesRouter from "./routes/stores.js";

const app = express();
app.use(cors());
app.use(express.json());

app.get("/health", (req, res) => res.json({ status: "ok" }));
app.use("/v1/items", itemsRouter);
app.use("/v1/stores", storesRouter);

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