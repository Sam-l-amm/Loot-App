// sync-to-atlas.js
// Uploads the data the API reads (items, locations, prices) from your current MongoDB to MongoDB Atlas.
//
//   Reads from:  MONGODB_URI  (your current server)
//   Writes to:   ATLAS_URI    (Atlas, a user with write access) - same database names as the source
//
// Usage:
//   node --env-file=.env scripts/sync-to-atlas.js --dry-run     check sizes and connectivity, writes NOTHING
//   node --env-file=.env scripts/sync-to-atlas.js               upload items, locations and prices
//   node --env-file=.env scripts/sync-to-atlas.js prices        upload only the named collection(s)
// Options:
//   --dry-run          report only
//   --chains=a,b       prices only: upload just these chains (e.g. --chains=ralphs,vons)
//   --slim             prices only: leave out fields the API doesn't use (smaller copy)
//   --force            continue even if the estimated size exceeds ATLAS_LIMIT_MB
// Re-running is safe: documents are matched by _id, and rows that no longer exist in the source are
// removed at the end of a complete run.
import { MongoClient } from "mongodb";
import { INDEXES } from "./lib/indexes.js";
import {
  parseArgs,
  describeUri,
  describeUser,
  sameServer,
  sizeMB,
  newRunId,
  hintFor,
  syncCollection,
} from "./lib/sync.js";

const fail = (message) => {
  console.error(message);
  process.exit(1);
};

const args = parseArgs(process.argv.slice(2));
const SOURCE_URI = process.env.MONGODB_URI;
const ATLAS_URI = process.env.ATLAS_URI;
const SOURCE_DB = process.env.DB_NAME ?? "shelfcheck";
const WRITE_DB = process.env.WRITE_DB_NAME ?? SOURCE_DB;
const LIMIT_MB = Number(process.env.ATLAS_LIMIT_MB) > 0 ? Number(process.env.ATLAS_LIMIT_MB) : 512;

if (!SOURCE_URI || !ATLAS_URI) {
  fail("Set MONGODB_URI (your current server) and ATLAS_URI (Atlas, with write access) in .env");
}
if (sameServer(SOURCE_URI, ATLAS_URI)) {
  fail("ATLAS_URI points at the same server as MONGODB_URI. Refusing to continue.");
}
for (const name of [SOURCE_DB, WRITE_DB]) {
  if (["Loot", "admin", "local", "config"].includes(name)) fail(`Refusing to use database "${name}".`);
}

// Where each collection lives (items in DB_NAME; prices and locations in WRITE_DB_NAME)
const COLLECTIONS = {
  items: { db: SOURCE_DB },
  locations: { db: WRITE_DB },
  prices: { db: WRITE_DB },
};
const PRICE_SLIM = { builtBy: 0, builtAt: 0, firstSeenAt: 0, postalCode: 0, chainProductId: 0 };

const selected = args.names.length ? args.names : Object.keys(COLLECTIONS);
for (const name of selected) {
  if (!COLLECTIONS[name]) fail(`Unknown collection "${name}". Choose from: ${Object.keys(COLLECTIONS).join(", ")}`);
}

async function collStats(coll) {
  try {
    const [row] = await coll.aggregate([{ $collStats: { storageStats: {} } }]).toArray();
    return row.storageStats;
  } catch (err) {
    console.warn(`  (could not read size stats for ${coll.collectionName}: ${err.message})`);
    return null;
  }
}

const countOf = (coll, filter) =>
  Object.keys(filter).length ? coll.countDocuments(filter) : coll.estimatedDocumentCount();

// Connects AND runs a command, because wrong credentials are only detected on the first command.
// Errors say which connection failed, plus its host and username (never the password).
async function verifyConnection(label, client, uri) {
  try {
    await client.connect();
    await client.db("admin").command({ ping: 1 });
  } catch (err) {
    throw new Error(
      `${label} connection failed (${describeUri(uri)}, user "${describeUser(uri)}"): ${err.message}`
    );
  }
}

const source = new MongoClient(SOURCE_URI);
const target = new MongoClient(ATLAS_URI);

try {
  await verifyConnection("Source (MONGODB_URI)", source, SOURCE_URI);
  await verifyConnection("Atlas (ATLAS_URI)", target, ATLAS_URI);
  console.log(
    `Source: ${describeUri(SOURCE_URI)} | Atlas: ${describeUri(ATLAS_URI)} | ` +
      (args.dryRun ? "DRY RUN (no writes)" : "WRITE")
  );

  // ---- Plan: how much data, and will it fit? ----
  const plan = [];
  for (const name of selected) {
    const cfg = COLLECTIONS[name];
    const src = source.db(cfg.db).collection(name);
    const filter = name === "prices" && args.chains.length ? { chain: { $in: args.chains } } : {};
    const total = await countOf(src, {});
    const docs = Object.keys(filter).length ? await countOf(src, filter) : total;
    const stats = await collStats(src);
    const estMB = stats ? sizeMB(stats) * (total ? docs / total : 1) : null;
    plan.push({ name, cfg, src, filter, docs, estMB });
  }
  console.table(
    plan.map((p) => ({
      collection: `${p.cfg.db}.${p.name}`,
      docs: p.docs,
      "est. MB": p.estMB == null ? "?" : Math.round(p.estMB),
    }))
  );

  const totalMB = plan.reduce((sum, p) => sum + (p.estMB ?? 0), 0);
  console.log(`Estimated Atlas storage needed: about ${Math.round(totalMB)} MB (limit: ${LIMIT_MB} MB).`);
  console.log("(An upper estimate: it counts the source's indexes and ignores --slim.)");
  if (totalMB > LIMIT_MB * 0.9) {
    const message =
      `This is close to or over the ${LIMIT_MB} MB limit. Try --chains=... or --slim, ` +
      `or use a larger Atlas tier and set ATLAS_LIMIT_MB.`;
    if (args.dryRun || args.force) console.warn(message);
    else throw new Error(`Estimated size exceeds the limit. ${message} (Use --force to try anyway.)`);
  }

  if (args.dryRun) {
    console.log("Dry run complete: nothing was written.");
  } else {
    // ---- Upload ----
    const runId = newRunId();
    const summary = [];
    for (const p of plan) {
      const startedAt = Date.now();
      const tgt = target.db(p.cfg.db).collection(p.name);
      console.log(`Uploading ${p.cfg.db}.${p.name} (${p.docs} documents)...`);

      const stats = await syncCollection({
        source: p.src,
        target: tgt,
        filter: p.filter,
        projection: args.slim && p.name === "prices" ? PRICE_SLIM : undefined,
        staleScope: p.filter,
        runId,
        log: (s) =>
          console.log(`  ${s.read.toLocaleString()} read (${Math.round(s.read / ((Date.now() - startedAt) / 1000))}/s)`),
      });

      for (const key of INDEXES[p.name]) await tgt.createIndex(key);

      const atlasCount = await countOf(tgt, p.filter);
      summary.push({ collection: `${p.cfg.db}.${p.name}`, ...stats, "now in Atlas": atlasCount, "source": p.docs });
    }
    console.table(summary);
    console.log("Done. Point the hosted API's MONGODB_URI at Atlas (a read-only user).");
  }
} catch (err) {
  console.error(`\nSync failed: ${err.message}`);
  const hint = hintFor(err.message);
  if (hint) console.error(hint);
  process.exitCode = 1;
} finally {
  await source.close();
  await target.close();
}