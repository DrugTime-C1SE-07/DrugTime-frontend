import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { afterEach, test } from "node:test";

// Next resolves extensionless TypeScript imports. Match that for these Node tests.
registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier === "./browser-client" && context.parentURL?.includes("/lib/api/")) {
      return nextResolve("./browser-client.ts", context);
    }
    return nextResolve(specifier, context);
  },
});

const { canRestore, isRemovalReason, removedQuery, restoreMedication, REMOVAL_REASONS } = await import(
  "../lib/api/medications.ts"
);
const { formatSyncNotification, formatTopbarSyncStatus, reviewReason, SYNC_STATUSES } = await import(
  "../lib/api/catalog-sync-client.ts"
);
const { summarizeOutcomes } = await import("../lib/dashboard/metrics.ts");

const originalFetch = globalThis.fetch;
afterEach(() => {
  globalThis.fetch = originalFetch;
});

const run = {
  id: 7,
  source: "dav_drugbank",
  status: "cho_duyet",
  started_at: "2026-12-10T01:00:00Z",
  finished_at: "2026-12-10T01:05:00Z",
  records_inserted: 2,
  records_updated: 3,
  records_failed: 0,
  pending_removal_count: 1234,
};

test("sync statuses include review states with Vietnamese labels", () => {
  assert.equal(SYNC_STATUSES.cho_duyet, "Chờ duyệt");
  assert.equal(SYNC_STATUSES.bi_tu_choi, "Bị từ chối");
});

test("pending review run is a warning in the topbar and names the removal count", () => {
  const summary = formatTopbarSyncStatus(run);
  assert.equal(summary.tone, "warning");
  assert.equal(summary.notificationCount, 1);
  assert.match(summary.notificationMessage, /1\.234 thuốc/);
  assert.match(formatSyncNotification(run).details, /^Chờ duyệt gỡ 1\.234 thuốc\./);

  const rejected = formatTopbarSyncStatus({ ...run, status: "bi_tu_choi" });
  assert.equal(rejected.tone, "warning");
  assert.equal(rejected.notificationCount, 0);
});

test("missing pending_removal_count reads as zero", () => {
  const { pending_removal_count: _ignored, ...older } = run;
  assert.match(formatTopbarSyncStatus(older).notificationMessage, /gỡ 0 thuốc/);
});

test("reject reason is trimmed and limited to 1..500 characters", () => {
  assert.equal(reviewReason("  sai nguồn  "), "sai nguồn");
  assert.equal(reviewReason("x".repeat(500)), "x".repeat(500));
  assert.equal(reviewReason("x".repeat(501)), null);
  assert.equal(reviewReason("   "), null);
  assert.equal(reviewReason(null), null);
});

test("review states count as other outcomes, never dropped", () => {
  assert.deepEqual(summarizeOutcomes([{ status: "cho_duyet" }, { status: "bi_tu_choi" }, { status: "thanh_cong" }]), {
    success: 1, running: 0, failed: 0, other: 2, total: 3,
  });
});

test("removed list query keeps only known reasons", () => {
  assert.equal(removedQuery("", 0), "skip=0&limit=20");
  assert.equal(removedQuery("admin_go", 40), "skip=40&limit=20&catalog_status=admin_go");
  assert.equal(removedQuery("active", 0), "skip=0&limit=20");
  assert.equal(removedQuery("__proto__", 0), "skip=0&limit=20");
  assert.equal(isRemovalReason("rut_so_dang_ky"), true);
  assert.equal(isRemovalReason("active"), false);
  assert.deepEqual(Object.keys(REMOVAL_REASONS).sort(), ["admin_go", "khong_con_trong_nguon", "rut_so_dang_ky"]);
});

test("withdrawn registration cannot be restored", () => {
  assert.equal(canRestore({ catalog_status: "rut_so_dang_ky" }), false);
  assert.equal(canRestore({ catalog_status: "khong_con_trong_nguon" }), true);
  assert.equal(canRestore({ catalog_status: "admin_go" }), true);
});

test("restore posts JSON to the session proxy and surfaces 409", async () => {
  const calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push([url, init.method, init.headers["Content-Type"]]);
    return new Response(JSON.stringify({ error: "request_failed" }), { status: 409 });
  };
  await assert.rejects(restoreMedication(12), (error) => error.status === 409);
  assert.deepEqual(calls, [["/api/session/medications/12/restore", "POST", "application/json"]]);
});
