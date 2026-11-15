// No database needed. Separate file so its tiny limit doesn't affect other tests.
import { test, before, after } from "node:test";
import assert from "node:assert/strict";

process.env.MONGODB_URI = "mongodb://127.0.0.1:1";
process.env.API_KEYS = "k";
process.env.RATE_LIMIT_PER_MIN = "3";
const { default: app } = await import("../src/app.js");

let server;
let base;
before(async () => {
  await new Promise((resolve) => { server = app.listen(0, resolve); });
  base = `http://localhost:${server.address().port}`;
});
after(() => new Promise((resolve) => server.close(resolve)));

test("requests over the limit get 429, but /health is never limited", async () => {
  const headers = { "x-api-key": "k" };
  for (let i = 0; i < 3; i++) {
    const res = await fetch(base + "/v1/stores/nearby", { headers });
    assert.equal(res.status, 400); // allowed through to the route
  }

  const limited = await fetch(base + "/v1/stores/nearby", { headers });
  assert.equal(limited.status, 429);
  assert.equal((await limited.json()).error.code, "RATE_LIMITED");

  for (let i = 0; i < 5; i++) assert.equal((await fetch(base + "/health")).status, 200);
});
