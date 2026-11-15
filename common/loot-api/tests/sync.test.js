// No database needed: an in-memory fake stands in for MongoDB collections.
import { test } from "node:test";
import assert from "node:assert/strict";
import {
  describeUri,
  describeUser,
  sameServer,
  parseArgs,
  sizeMB,
  hintFor,
  syncCollection,
} from "../scripts/lib/sync.js";

// Only supports equality, $in and $ne, which is all the sync code uses.
function matches(doc, filter) {
  return Object.entries(filter).every(([key, cond]) => {
    if (cond && typeof cond === "object" && !Array.isArray(cond)) {
      if ("$in" in cond && !cond.$in.includes(doc[key])) return false;
      if ("$ne" in cond && doc[key] === cond.$ne) return false;
      return true;
    }
    return doc[key] === cond;
  });
}

function fakeCollection(initial = []) {
  const docs = new Map(initial.map((d) => [d._id, structuredClone(d)]));
  const calls = { bulkWrite: 0, deleteMany: 0 };
  return {
    docs,
    calls,
    find(filter = {}, options = {}) {
      const exclude = Object.keys(options.projection ?? {});
      const rows = [...docs.values()]
        .filter((d) => matches(d, filter))
        .map((d) => {
          const copy = structuredClone(d);
          for (const f of exclude) delete copy[f];
          return copy;
        });
      return {
        batchSize() { return this; },
        async *[Symbol.asyncIterator]() { for (const r of rows) yield r; },
      };
    },
    async bulkWrite(ops) {
      calls.bulkWrite++;
      for (const { replaceOne } of ops) docs.set(replaceOne.filter._id, structuredClone(replaceOne.replacement));
    },
    async deleteMany(filter) {
      calls.deleteMany++;
      let deletedCount = 0;
      for (const [id, d] of docs) if (matches(d, filter)) { docs.delete(id); deletedCount++; }
      return { deletedCount };
    },
  };
}

test("copies every document and stamps the run id", async () => {
  const source = fakeCollection([{ _id: "a", price: 1 }, { _id: "b", price: 2 }]);
  const target = fakeCollection();
  const stats = await syncCollection({ source, target, runId: "r1" });
  assert.deepEqual(stats, { read: 2, written: 2, deleted: 0 });
  assert.equal(target.docs.get("a")._syncRun, "r1");
  assert.equal(target.docs.get("b").price, 2);
});

test("a refresh updates changed rows and removes rows that disappeared", async () => {
  const source = fakeCollection([{ _id: "a", price: 5 }]);
  const target = fakeCollection([
    { _id: "a", price: 1, _syncRun: "old" },
    { _id: "gone", price: 9, _syncRun: "old" },
  ]);
  const stats = await syncCollection({ source, target, runId: "r2" });
  assert.equal(stats.deleted, 1);
  assert.equal(target.docs.get("a").price, 5);
  assert.equal(target.docs.has("gone"), false);
});

test("an empty source never wipes the target", async () => {
  const target = fakeCollection([{ _id: "keep", _syncRun: "old" }]);
  const stats = await syncCollection({ source: fakeCollection(), target, runId: "r3" });
  assert.equal(stats.deleted, 0);
  assert.equal(target.docs.has("keep"), true);
  assert.equal(target.calls.deleteMany, 0);
});

test("stale deletion can be limited to a scope (e.g. some chains)", async () => {
  const source = fakeCollection([
    { _id: "r1", chain: "ralphs" },
    { _id: "v1", chain: "vons" },
  ]);
  const target = fakeCollection([
    { _id: "r-old", chain: "ralphs", _syncRun: "old" },
    { _id: "v-old", chain: "vons", _syncRun: "old" },
  ]);
  const filter = { chain: { $in: ["ralphs"] } };
  await syncCollection({ source, target, filter, staleScope: filter, runId: "r4" });
  assert.equal(target.docs.has("r1"), true);
  assert.equal(target.docs.has("v1"), false); // filtered out of the copy
  assert.equal(target.docs.has("r-old"), false); // in scope, stale
  assert.equal(target.docs.has("v-old"), true); // out of scope, untouched
});

test("a projection leaves fields out of the copy", async () => {
  const source = fakeCollection([{ _id: "a", price: 1, builtBy: "x", builtAt: "y" }]);
  const target = fakeCollection();
  await syncCollection({ source, target, projection: { builtBy: 0, builtAt: 0 }, runId: "r5" });
  assert.deepEqual(Object.keys(target.docs.get("a")).sort(), ["_id", "_syncRun", "price"]);
});

test("a dry run reads but writes and deletes nothing", async () => {
  const source = fakeCollection([{ _id: "a" }, { _id: "b" }]);
  const target = fakeCollection([{ _id: "z", _syncRun: "old" }]);
  const stats = await syncCollection({ source, target, runId: "r6", dryRun: true });
  assert.equal(stats.read, 2);
  assert.equal(target.calls.bulkWrite, 0);
  assert.equal(target.calls.deleteMany, 0);
  assert.equal(target.docs.size, 1);
});

test("writes in batches", async () => {
  const source = fakeCollection(Array.from({ length: 2500 }, (_, i) => ({ _id: `d${i}` })));
  const target = fakeCollection();
  await syncCollection({ source, target, runId: "r7", batchSize: 1000 });
  assert.equal(target.calls.bulkWrite, 3); // 1000 + 1000 + 500
  assert.equal(target.docs.size, 2500);
});

test("describeUri never exposes credentials", () => {
  const uri = "mongodb+srv://user:s3cret@cluster0.abcde.mongodb.net/?retryWrites=true";
  assert.equal(describeUri(uri), "cluster0.abcde.mongodb.net");
  assert.ok(!describeUri(uri).includes("s3cret"));
  assert.equal(describeUri("not a uri"), "(unparseable URI)");
});

test("sameServer detects the source and target being the same", () => {
  assert.equal(sameServer("mongodb://a:1@host:27017/", "mongodb://b:2@host:27017/x"), true);
  assert.equal(sameServer("mongodb://a@h1:27017/", "mongodb+srv://b@cluster.mongodb.net/"), false);
});

test("parseArgs reads names and flags", () => {
  assert.deepEqual(parseArgs(["prices", "--dry-run", "--slim", "--chains=Ralphs, vons"]), {
    names: ["prices"], dryRun: true, slim: true, force: false, chains: ["ralphs", "vons"],
  });
  assert.deepEqual(parseArgs([]), { names: [], dryRun: false, slim: false, force: false, chains: [] });
});

test("sizeMB adds data and index size", () => {
  assert.equal(sizeMB({ storageSize: 3 * 1024 * 1024, totalIndexSize: 1024 * 1024 }), 4);
});

test("hintFor suggests the likely fix", () => {
  assert.match(hintFor("you are over your space quota"), /doesn't fit/);
  assert.match(hintFor("bad auth : authentication failed"), /password/);
  assert.match(hintFor("Server selection timed out after 30000 ms"), /Network Access/);
  assert.equal(hintFor("something else"), "");
});

test("describeUser shows the username but never the password", () => {
  assert.equal(describeUser("mongodb+srv://shelfcheck_sync:s3cret@cluster0.abcde.mongodb.net/"), "shelfcheck_sync");
  assert.equal(describeUser("mongodb://100.115.87.14:27017/"), "(none)");
  assert.equal(describeUser("garbage"), "(unknown)");
});