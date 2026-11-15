import { createHash, timingSafeEqual } from "node:crypto";
import cors from "cors";
import rateLimit from "express-rate-limit";

const error = (code, message) => ({ error: { code, message } });
const list = (value) =>
  String(value ?? "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean);
const digest = (s) => createHash("sha256").update(s).digest();

// Read on every call so tests (and restarts) always see the current environment.
export const apiKeys = () => list(process.env.API_KEYS);

// Requires header  x-api-key: <one of API_KEYS>.  If API_KEYS is empty, auth is off (local development).
export function apiKeyAuth(req, res, next) {
  const keys = apiKeys();
  if (keys.length === 0) return next();

  const given = digest(req.get("x-api-key") ?? "");
  const ok = keys.some((key) => timingSafeEqual(digest(key), given)); // constant-time compare
  if (!ok) {
    return res.status(401).json(error("UNAUTHORIZED", "Missing or invalid API key"));
  }
  next();
}

// CORS only matters for browsers (the web app). Mobile apps ignore it.
// CORS_ORIGINS="https://a.com,https://b.com" restricts it; empty allows any origin (development).
export function corsMiddleware() {
  const origins = list(process.env.CORS_ORIGINS);
  return cors({ origin: origins.length ? origins : true });
}

// Per-IP limit on /v1 requests. RATE_LIMIT_PER_MIN defaults to 120.
export function rateLimiter() {
  const configured = Number(process.env.RATE_LIMIT_PER_MIN);
  return rateLimit({
    windowMs: 60_000,
    limit: configured > 0 ? configured : 120,
    standardHeaders: true,
    legacyHeaders: false,
    skip: (req) => req.method === "OPTIONS", // CORS preflights don't count
    handler: (req, res) =>
      res.status(429).json(error("RATE_LIMITED", "Too many requests, try again shortly")),
  });
}
