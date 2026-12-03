import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import { test } from "node:test";

// Next resolves extensionless TypeScript imports. Match that for these Node tests.
registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier === "./browser-client" && context.parentURL?.includes("/lib/api/")) {
      return nextResolve("./browser-client.ts", context);
    }
    if (context.parentURL?.endsWith("/lib/catalog-export.ts") &&
        (specifier === "./api/medications" || specifier === "./api/interactions")) {
      return nextResolve(`${specifier}.ts`, context);
    }
    return nextResolve(specifier, context);
  },
});

const { browserRequest, isAuthorizationError } = await import("../lib/api/browser-client.ts");
const { formatTopbarSyncStatus, formatSyncNotification, triggerCatalogSync, fetchLatestSyncRunClient, fetchRecentSyncRunsClient } = await import(
  "../lib/api/catalog-sync-client.ts"
);
const { listMedications, medicationQuery, medicationPayload } = await import("../lib/api/medications.ts");
const { listInteractions, ruleEndpoint, rulePayload, ruleQuery } = await import("../lib/api/interactions.ts");
const { exportMedicationCatalog, exportInteractionCatalog } = await import("../lib/catalog-export.ts");

test("admin notification history requests the five most recent runs in API order", async (context) => {
  const rows = [{ id: 8 }, { id: 3 }];
  const signal = new AbortController().signal;
  const fetchMock = context.mock.method(globalThis, "fetch", async () => Response.json({
    items: rows, total: 7, limit: 5, offset: 0,
  }));
  assert.deepEqual((await fetchRecentSyncRunsClient(signal)).items, rows);
  const [url, options] = fetchMock.mock.calls[0].arguments;
  assert.equal(url, "/api/session/catalog-sync?limit=5&offset=0");
  assert.equal(options.signal, signal);
  assert.equal(options.cache, "no-store");
});

test("admin notifications use real counts and timestamps for running, successful and failed syncs", () => {
  const run = {
    id: 8, source: "dav_drugbank", started_at: "2026-12-03T03:00:00Z",
    status: "dang_chay", finished_at: null, records_inserted: 1, records_updated: 2, records_failed: 3,
  };
  const running = formatSyncNotification(run);
  assert.equal(running.source, "DAV DrugBank");
  assert.equal(running.status, "Đang chạy");
  assert.equal(running.time, run.started_at);
  assert.match(running.timeLabel, /10:00:00/);
  assert.match(running.details, /Đang xử lý/);

  const finished_at = "2026-12-03T03:15:00Z";
  const success = formatSyncNotification({ ...run, status: "thanh_cong", finished_at });
  assert.equal(success.status, "Thành công");
  assert.equal(success.time, finished_at);
  assert.equal(success.details, "1 thêm mới · 2 cập nhật · 3 lỗi");

  const failure = formatSyncNotification({ ...run, status: "that_bai", finished_at });
  assert.equal(failure.status, "Thất bại");
  assert.match(failure.details, /3 lỗi/);
});

test("admin notification history preserves empty data, denied sessions, server failures and cancellation", async (context) => {
  const fetchMock = context.mock.method(globalThis, "fetch", async () => Response.json({
    items: [], total: 0, limit: 5, offset: 0,
  }));
  assert.deepEqual((await fetchRecentSyncRunsClient(new AbortController().signal)).items, []);
  for (const status of [401, 403, 503]) {
    fetchMock.mock.mockImplementation(async () => new Response(null, { status }));
    await assert.rejects(fetchRecentSyncRunsClient(new AbortController().signal), { status });
  }
  const controller = new AbortController();
  fetchMock.mock.mockImplementation(async () => {
    controller.abort();
    return Response.json({ items: [] });
  });
  await assert.rejects(fetchRecentSyncRunsClient(controller.signal), { name: "AbortError" });
});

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

test("catalog list clients accept a larger export page and preserve existing detail queries", async (context) => {
  const fetchMock = context.mock.method(globalThis, "fetch", async () => Response.json({ items: [], total: 0 }));
  const filters = { kind: "drug_food", search: "", severity: "", interactionType: "" };

  await listMedications("", 100, undefined, 100);
  await listInteractions(filters, 100, undefined, undefined, 100);
  await listInteractions(filters, 20, undefined, 13);

  assert.deepEqual(fetchMock.mock.calls.map(({ arguments: [url] }) => url), [
    "/api/session/medications?skip=100&limit=100",
    "/api/session/drug-food-interactions?skip=100&limit=100",
    "/api/session/drug-food-interactions?skip=20&limit=20&medication_id=13",
  ]);
});

function captureCatalogDownloads(context) {
  const downloads = [];
  let blob;
  context.mock.method(URL, "createObjectURL", (value) => {
    blob = value;
    return "blob:test-catalog";
  });
  const previousDocument = globalThis.document;
  globalThis.document = {
    body: { append() {} },
    createElement() {
      return {
        click() { downloads.push({ filename: this.download, blob }); },
        remove() {},
      };
    },
  };
  context.after(() => {
    if (previousDocument === undefined) delete globalThis.document;
    else globalThis.document = previousDocument;
  });
  return downloads;
}

test("catalog export reads every medication page and stops at a full final page", async (context) => {
  const downloads = captureCatalogDownloads(context);
  const medications = Array.from({ length: 200 }, (_, index) => ({ id: index + 1 }));
  const fetchMock = context.mock.method(globalThis, "fetch", async (path) => {
    const query = new URL(path, "https://example.test").searchParams;
    const skip = Number(query.get("skip"));
    assert.equal(query.get("limit"), "100");
    assert.equal(query.has("q"), false);
    return Response.json({ items: medications.slice(skip, skip + 100), total: medications.length });
  });

  await exportMedicationCatalog(new AbortController().signal);

  assert.equal(fetchMock.mock.callCount(), 2);
  assert.equal(downloads.length, 1);
  assert.equal(downloads[0].filename, "drugtime-medications.json");
  assert.equal(downloads[0].blob.type, "application/json");
  assert.deepEqual(JSON.parse(await downloads[0].blob.text()), medications);
});

test("catalog export combines all rule pages and keeps equal IDs from different groups", async (context) => {
  const downloads = captureCatalogDownloads(context);
  const drugRules = Array.from({ length: 101 }, (_, index) => ({ id: index + 1, updated_by: { id: "admin" } }));
  const foodRules = [{ id: 1, updated_by: { id: "admin" } }];
  const fetchMock = context.mock.method(globalThis, "fetch", async (path) => {
    const url = new URL(path, "https://example.test");
    const data = url.pathname.endsWith("/drug-interactions") ? drugRules : foodRules;
    const skip = Number(url.searchParams.get("skip"));
    return Response.json({ items: data.slice(skip, skip + 100), total: data.length });
  });

  await exportInteractionCatalog(new AbortController().signal);

  assert.deepEqual(fetchMock.mock.calls.map(({ arguments: [url] }) => url), [
    "/api/session/drug-interactions?skip=0&limit=100",
    "/api/session/drug-interactions?skip=100&limit=100",
    "/api/session/drug-food-interactions?skip=0&limit=100",
  ]);
  assert.equal(downloads.length, 1);
  assert.equal(downloads[0].filename, "drugtime-interactions.json");
  const exported = JSON.parse(await downloads[0].blob.text());
  assert.deepEqual(exported, [
    ...drugRules.map(({ id }) => ({ id, kind: "drug_drug" })),
    { id: 1, kind: "drug_food" },
  ]);
});

test("catalog export supports an empty catalog and an empty interaction group", async (context) => {
  const downloads = captureCatalogDownloads(context);
  context.mock.method(globalThis, "fetch", async (path) => {
    const items = path.includes("/drug-food-interactions?") ? [{ id: 9 }] : [];
    return Response.json({ items, total: items.length });
  });
  const signal = new AbortController().signal;

  await exportMedicationCatalog(signal);
  await exportInteractionCatalog(signal);

  assert.deepEqual(JSON.parse(await downloads[0].blob.text()), []);
  assert.deepEqual(JSON.parse(await downloads[1].blob.text()), [{ id: 9, kind: "drug_food" }]);
});

test("catalog export rejects changed or incomplete pagination without downloading", async (context) => {
  const downloads = captureCatalogDownloads(context);
  const fetchMock = context.mock.method(globalThis, "fetch", async () => Response.json({ items: [], total: 0 }));
  const signal = new AbortController().signal;
  const cases = [
    { items: [{ id: 2 }], total: 3 },
    { items: [{ id: 1 }], total: 2 },
    { items: [], total: 2 },
    { items: [{ id: 2 }, { id: 3 }], total: 2 },
  ];

  for (const secondPage of cases) {
    const offsets = [];
    fetchMock.mock.mockImplementation(async (path) => {
      const skip = Number(new URL(path, "https://example.test").searchParams.get("skip"));
      offsets.push(skip);
      return Response.json(skip === 0 ? { items: [{ id: 1 }], total: 2 } : secondPage);
    });
    await assert.rejects(exportMedicationCatalog(signal), /Danh mục đã thay đổi/);
    assert.deepEqual(offsets, [0, 1]);
  }
  assert.equal(downloads.length, 0);
});

test("catalog export preserves authorization and network errors and can retry the entire download", async (context) => {
  const downloads = captureCatalogDownloads(context);
  const signal = new AbortController().signal;
  let failure = 401;
  context.mock.method(globalThis, "fetch", async (path) => {
    if (path.includes("/drug-interactions?")) return Response.json({ items: [{ id: 1 }], total: 1 });
    if (failure === 0) throw new Error("network failure");
    if (failure) return new Response(null, { status: failure });
    return Response.json({ items: [{ id: 2 }], total: 1 });
  });

  for (const status of [401, 403, 0]) {
    failure = status;
    await assert.rejects(exportInteractionCatalog(signal), { status });
  }
  assert.equal(downloads.length, 0);

  failure = undefined;
  await exportInteractionCatalog(signal);
  assert.deepEqual(JSON.parse(await downloads[0].blob.text()), [
    { id: 1, kind: "drug_drug" },
    { id: 2, kind: "drug_food" },
  ]);
});

test("catalog export does not download if the request is aborted before the final response", async (context) => {
  const downloads = captureCatalogDownloads(context);
  const controller = new AbortController();
  const fetchMock = context.mock.method(globalThis, "fetch", async (path) => {
    if (path.includes("skip=0")) return Response.json({ items: [{ id: 1 }], total: 2 });
    controller.abort();
    return Response.json({ items: [{ id: 2 }], total: 2 });
  });

  await assert.rejects(exportMedicationCatalog(controller.signal), { name: "AbortError" });
  assert.equal(fetchMock.mock.callCount(), 2);
  assert.equal(downloads.length, 0);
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
