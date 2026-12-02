import assert from "node:assert/strict";
import { test } from "node:test";

import { summarizeSync, syncQuery } from "../lib/dashboard/metrics.ts";

test("sync filters preserve pagination and omit missing filters", () => {
  assert.deepEqual(Object.fromEntries(syncQuery()), { offset: "0", limit: "20" });
  assert.deepEqual(Object.fromEntries(syncQuery("dav_drugbank", "that_bai", 20)), {
    offset: "20", limit: "20", source: "dav_drugbank", status: "that_bai",
  });
});

test("sync totals use the supplied runs and preserve empty and zero counts", () => {
  const run = { records_inserted: 5, records_updated: 2, records_failed: 0 };
  assert.deepEqual(summarizeSync([]), { inserted: 0, updated: 0, failed: 0 });
  assert.deepEqual(summarizeSync([run]), { inserted: 5, updated: 2, failed: 0 });
  assert.deepEqual(summarizeSync([run, { records_inserted: 0, records_updated: 1, records_failed: 3 }]), {
    inserted: 5, updated: 3, failed: 3,
  });
});
