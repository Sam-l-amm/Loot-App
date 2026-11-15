// Helpers for scripts/sync-to-atlas.js. They only use a few collection methods
// (find, bulkWrite, deleteMany), so they can be unit-tested with an in-memory fake.

export const MB = 1024 * 1024;

// Host part of a connection string, with credentials removed. Safe to print.
export function describeUri(uri) {
  try {
    return new URL(uri).host || "(no host)";
  } catch {
    return "(unparseable URI)";
  }
}

// Username in a connection string (not the password). Safe to print; helps spot typos.
export function describeUser(uri) {
  try {
    return decodeURIComponent(new URL(uri).username) || "(none)";
  } catch {
    return "(unknown)";
  }
}

// True if both URIs clearly point at the same server (used to stop the source being overwritten).
export function sameServer(a, b) {
  const da = describeUri(a);
  const db = describeUri(b);
  if (da.startsWith("(") || db.startsWith("(")) return a === b;
  return da === db;
}

export function parseArgs(argv) {
  const has = (flag) => argv.includes(flag);
  const chainsArg = argv.find((a) => a.startsWith("--chains="));
  return {
    names: argv.filter((a) => !a.startsWith("--")),
    dryRun: has("--dry-run"),
    slim: has("--slim"),
    force: has("--force"),
    chains: chainsArg
      ? chainsArg.split("=")[1].split(",").map((s) => s.trim().toLowerCase()).filter(Boolean)
      : [],
  };
}

// Approximate on-disk size in MB from $collStats storageStats (data + indexes).
export const sizeMB = (stats) => ((stats.storageSize ?? 0) + (stats.totalIndexSize ?? 0)) / MB;

export const newRunId = () => `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;

export function hintFor(message = "") {
  if (/quota|storage|no space/i.test(message)) {
    return "Atlas ran out of storage: the data doesn't fit this cluster. Try --chains / --slim, or use a larger cluster tier (and set ATLAS_LIMIT_MB).";
  }
  if (/bad auth|authentication failed|not authorized|requires authentication/i.test(message)) {
    return "Check the username, password and authSource in the connection string, and that the user has the permissions it needs.";
  }
  if (/ENOTFOUND|ECONNREFUSED|timed out|server selection|whitelist|IP address/i.test(message)) {
    return "Check the connection string and, for Atlas, that your current IP address is in Network Access.";
  }
  return "";
}

// Copies documents from source to target by _id (upsert), stamping each with this run's id.
// After a COMPLETE copy, documents in target that were not part of this run are deleted, so removed
// rows disappear. Nothing is deleted if the copy read zero documents, or if anything threw.
// staleScope narrows that deletion (e.g. only some chains).
export async function syncCollection({
  source,
  target,
  filter = {},
  projection,
  staleScope = {},
  runId,
  batchSize = 1000,
  dryRun = false,
  log = () => {},
  progressEvery = 50000,
}) {
  const stats = { read: 0, written: 0, deleted: 0 };
  const cursor = source.find(filter, projection ? { projection } : {}).batchSize(batchSize);

  let ops = [];
  const flush = async () => {
    if (!ops.length) return;
    if (!dryRun) await target.bulkWrite(ops, { ordered: false });
    stats.written += ops.length; // in a dry run: documents that WOULD be written
    ops = [];
  };

  for await (const doc of cursor) {
    stats.read++;
    ops.push({
      replaceOne: {
        filter: { _id: doc._id },
        replacement: { ...doc, _syncRun: runId },
        upsert: true,
      },
    });
    if (ops.length >= batchSize) await flush();
    if (stats.read % progressEvery === 0) log({ ...stats });
  }
  await flush();

  if (!dryRun && stats.read > 0) {
    const res = await target.deleteMany({ ...staleScope, _syncRun: { $ne: runId } });
    stats.deleted = res.deletedCount ?? 0;
  }
  return stats;
}