// No database needed: the app is imported with a fake Mongo URI and never connects.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";

process.env.MONGODB_URI = "mongodb://127.0.0.1:1";
process.env.API_KEYS = "key-one, key-two";
process.env.RATE_LIMIT_PER_MIN = "1000";
process.env.CORS_ORIGINS = "https://app.example.com";
const { default: app } = await import("../src/app.js");

let server;
let base;
before(async () => {
  await new Promise((resolve) => { server = app.listen(0, resolve); });
  base = `http://localhost:${server.address().port}`;
});
after(() => new Promise((resolve) => server.close(resolve)));

const get = (path, headers = {}) => fetch(base + path, { headers });

test("/health is open", async () => {
  const res = await get("/health");
  assert.equal(res.status, 200);
});

test("/v1 without a key is rejected", async () => {
  const res = await get("/v1/stores/nearby");
  assert.equal(res.status, 401);
  assert.equal((await res.json()).error.code, "UNAUTHORIZED");
});

test("/v1 with a wrong key is rejected", async () => {
  const res = await get("/v1/stores/nearby", { "x-api-key": "nope" });
  assert.equal(res.status, 401);
});

test("every configured key is accepted (the route then validates its input)", async () => {
  for (const key of ["key-one", "key-two"]) {
    const res = await get("/v1/stores/nearby", { "x-api-key": key });
    assert.equal(res.status, 400); // got past auth and reached the route
  }
});

test("CORS preflight for the key header succeeds without a key", async () => {
  const res = await fetch(base + "/v1/deals", {
    method: "OPTIONS",
    headers: {
      Origin: "https://app.example.com",
      "Access-Control-Request-Method": "GET",
      "Access-Control-Request-Headers": "x-api-key",
    },
  });
  assert.equal(res.status, 204);
  assert.equal(res.headers.get("access-control-allow-origin"), "https://app.example.com");
  assert.match(res.headers.get("access-control-allow-headers") ?? "", /x-api-key/i);
});

test("other origins get no CORS permission", async () => {
  const res = await get("/health", { Origin: "https://evil.example" });
  assert.equal(res.headers.get("access-control-allow-origin"), null);
});
