import assert from "node:assert/strict";
import { test } from "node:test";

import { summarizeOutcomes, summarizeSync, syncQuery, syncSeries } from "../lib/dashboard/metrics.ts";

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

test("outcome counts cover every status and keep unknown statuses visible", () => {
  assert.deepEqual(summarizeOutcomes([]), { success: 0, running: 0, failed: 0, other: 0, total: 0 });
  assert.deepEqual(
    summarizeOutcomes([
      { status: "thanh_cong" }, { status: "thanh_cong" }, { status: "dang_chay" },
      { status: "that_bai" }, { status: "tam_dung" },
    ]),
    { success: 2, running: 1, failed: 1, other: 1, total: 5 },
  );
});

test("sync series runs oldest to newest without mutating the input", () => {
  const runs = [
    { id: 3, started_at: "2026-12-08T03:00:00Z", records_inserted: 4, records_updated: 1, records_failed: 2 },
    { id: 1, started_at: "2026-12-06T03:00:00Z", records_inserted: 0, records_updated: 0, records_failed: 0 },
    { id: 2, started_at: "2026-12-06T03:00:00Z", records_inserted: 7, records_updated: 3, records_failed: 1 },
  ];
  const before = runs.map((run) => run.id);
  assert.deepEqual(syncSeries(runs).map((point) => [point.id, point.changed, point.failed]), [
    [1, 0, 0], [2, 10, 1], [3, 5, 2],
  ]);
  assert.deepEqual(runs.map((run) => run.id), before);
  assert.deepEqual(syncSeries([]), []);
});
