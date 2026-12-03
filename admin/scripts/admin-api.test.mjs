import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { test } from "node:test";

// Next resolves extensionless TypeScript imports. Match that for these Node tests.
registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier === "./browser-client" && context.parentURL?.includes("/lib/api/")) {
      return nextResolve("./browser-client.ts", context);
    }
    return nextResolve(specifier, context);
  },
});

const { browserRequest, isAuthorizationError } = await import("../lib/api/browser-client.ts");
const { formatTopbarSyncStatus, triggerCatalogSync, fetchLatestSyncRunClient } = await import(
  "../lib/api/catalog-sync-client.ts"
);
const { medicationQuery, medicationPayload } = await import("../lib/api/medications.ts");
const { ruleEndpoint, rulePayload, ruleQuery } = await import("../lib/api/interactions.ts");

test("medication query keeps search and pagination in the API's query parameters", () => {
  const query = new URLSearchParams(medicationQuery("  A&B + C  ", 20));
  assert.deepEqual(Object.fromEntries(query), { skip: "20", limit: "20", q: "A&B + C" });
  assert.equal(new URLSearchParams(medicationQuery(" ", 0)).has("q"), false);
});

test("medication updates keep the source and source reference together", () => {
  const original = { name: "Example", source: "dav_drugbank", source_ref: "001" };
  assert.deepEqual(medicationPayload({ ...original, source_ref: "002" }, original), {
    source: "dav_drugbank", source_ref: "002",
  });
  assert.deepEqual(medicationPayload(original, original), {});
});

test("food rules omit drug-only filters and use their own endpoint", () => {
  const filters = { kind: "drug_food", search: " grapefruit ", severity: "4", interactionType: "chong_chi_dinh" };
  const query = Object.fromEntries(new URLSearchParams(ruleQuery(filters, 0, 13)));
  assert.deepEqual(query, { skip: "0", limit: "20", q: "grapefruit", severity_level: "4", medication_id: "13" });
  assert.equal(ruleEndpoint(filters.kind), "/api/session/drug-food-interactions");
});

test("rule patches send the expected version without changing the ingredient", () => {
  const original = { kind: "drug_food", version: 3, food_to_avoid: "Food A", severity_level: 2, reason: "Original", source: "Source" };
  const input = { ingredient_id: 10, food_to_avoid: "Food A", severity_level: 2, reason: "Updated", source: "Source" };
  assert.deepEqual(rulePayload("drug_food", input, original), { reason: "Updated", expected_version: 3 });
  assert.throws(() => rulePayload("drug_drug", {
    ingredient_a_id: 1, ingredient_b_id: 1, dose_thresholds: [],
  }), /khác nhau/);
});

test("browser requests handle 204 without JSON and normalize authorization errors", async (context) => {
  const fetchMock = context.mock.method(globalThis, "fetch", async () => new Response(null, { status: 204 }));
  assert.equal(await browserRequest("/api/session/medications/12", { method: "DELETE" }), undefined);
  assert.equal(fetchMock.mock.calls[0].arguments[1].cache, "no-store");

  for (const status of [401, 403, 409, 422, 503]) {
    fetchMock.mock.mockImplementation(async () => new Response("backend-only detail", { status }));
    await assert.rejects(browserRequest("/api/session/medications"), (error) => {
      assert.equal(error.status, status);
      assert.equal(isAuthorizationError(error), status === 401 || status === 403);
      assert.doesNotMatch(error.message, /backend-only detail/);
      return true;
    });
  }
});

test("formatTopbarSyncStatus formats real run states in Asia/Ho_Chi_Minh without placeholders", () => {
  const empty = formatTopbarSyncStatus(null, false);
  assert.equal(empty.label, "Chưa có dữ liệu đồng bộ");
  assert.equal(empty.tone, "idle");
  assert.equal(empty.notificationCount, 0);

  const unavailable = formatTopbarSyncStatus(null, true);
  assert.equal(unavailable.label, "Không rõ trạng thái sync");
  assert.equal(unavailable.tone, "warning");

  const success = formatTopbarSyncStatus({
    id: 10,
    source: "dav_drugbank",
    status: "thanh_cong",
    started_at: "2026-12-03T00:00:00Z",
    finished_at: "2026-12-03T00:05:00Z",
    records_inserted: 15,
    records_updated: 3,
    records_failed: 0,
  });
  assert.equal(success.tone, "success");
  assert.match(success.label, /^Sync: /);
  assert.doesNotMatch(success.label, /2 phút trước/);
  assert.match(success.notificationMessage, /\+15 mới, 3 cập nhật/);
  assert.doesNotMatch(success.notificationMessage, /142 bản ghi mới/);

  const running = formatTopbarSyncStatus({
    id: 11,
    source: "dav_drugbank",
    status: "dang_chay",
    started_at: "2026-12-03T00:10:00Z",
    finished_at: null,
    records_inserted: 0,
    records_updated: 0,
    records_failed: 0,
  });
  assert.equal(running.tone, "running");
  assert.equal(running.label, "Đang đồng bộ danh mục...");

  const failed = formatTopbarSyncStatus({
    id: 12,
    source: "dav_drugbank",
    status: "that_bai",
    started_at: "2026-12-03T00:10:00Z",
    finished_at: "2026-12-03T00:11:00Z",
    records_inserted: 0,
    records_updated: 0,
    records_failed: 4,
  });
  assert.equal(failed.tone, "error");
  assert.match(failed.label, /^Sync lỗi: /);
  assert.match(failed.notificationMessage, /4 bản ghi lỗi/);
});

test("triggerCatalogSync and fetchLatestSyncRunClient call /api/session/catalog-sync and handle 202/409/503", async (context) => {
  const fetchMock = context.mock.method(globalThis, "fetch", async () =>
    new Response(JSON.stringify({ job_id: "job-1", source: "dav_drugbank", status: "queued" }), { status: 202 }),
  );
  const queued = await triggerCatalogSync();
  assert.deepEqual(queued, { job_id: "job-1", source: "dav_drugbank", status: "queued" });
  assert.equal(fetchMock.mock.calls[0].arguments[0], "/api/session/catalog-sync");
  assert.equal(fetchMock.mock.calls[0].arguments[1].method, "POST");
  assert.equal(fetchMock.mock.calls[0].arguments[1].body, JSON.stringify({ source: "dav_drugbank" }));

  fetchMock.mock.mockImplementation(async () => new Response(JSON.stringify({ error: "request_failed" }), { status: 409 }));
  await assert.rejects(triggerCatalogSync(), (error) => error.status === 409);

  fetchMock.mock.mockImplementation(async () => new Response(JSON.stringify({ error: "request_failed" }), { status: 503 }));
  await assert.rejects(triggerCatalogSync(), (error) => error.status === 503);

  fetchMock.mock.mockImplementation(async () =>
    new Response(JSON.stringify({ items: [], total: 0, limit: 1, offset: 0 }), { status: 200 }),
  );
  const page = await fetchLatestSyncRunClient();
  assert.equal(page.limit, 1);
  assert.equal(fetchMock.mock.calls[3].arguments[0], "/api/session/catalog-sync?limit=1&offset=0");
});
