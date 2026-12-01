// Red/unit tests for Admin Access Logs helpers, Sidebar link preservation, and BFF isolation.
// Tags: TC-AL-19, TC-AL-20, TC-AL-21.

import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

import * as accessLogsApi from "../lib/api/access-logs.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");

describe("access-logs API client helpers (TC-AL-19, TC-AL-20)", () => {
  it("exports query builder, filter validator, and Vietnamese labels", () => {
    assert.equal(typeof accessLogsApi.buildAccessLogsQuery, "function");
    assert.equal(typeof accessLogsApi.validateAccessLogsFilters, "function");
    assert.ok(accessLogsApi.ACCESS_LOG_ROLE_LABELS);
    assert.ok(accessLogsApi.ACCESS_LOG_SCOPE_LABELS);
    assert.ok(accessLogsApi.ACCESS_LOG_RESULT_LABELS);
  });

  it("buildAccessLogsQuery omits empty/all filters and converts dates to +07:00", () => {
    const qs = accessLogsApi.buildAccessLogsQuery({
      patientId: "550e8400-e29b-41d4-a716-446655440000",
      actorId: "",
      actorRole: "all",
      dataScope: "danh_sach_thuoc",
      result: "denied",
      fromDate: "2026-11-01",
      toDate: "2026-11-30",
      skip: 20,
      limit: 20,
    });
    const params = new URLSearchParams(qs);
    assert.equal(params.get("patient_id"), "550e8400-e29b-41d4-a716-446655440000");
    assert.equal(params.get("actor_id"), null);
    assert.equal(params.get("actor_role"), null);
    assert.equal(params.get("data_scope"), "danh_sach_thuoc");
    assert.equal(params.get("result"), "denied");
    assert.equal(params.get("from"), "2026-11-01T00:00:00+07:00");
    assert.equal(params.get("to"), "2026-11-30T23:59:59.999999+07:00");
    assert.equal(params.get("skip"), "20");
    assert.equal(params.get("limit"), "20");
  });

  it("validateAccessLogsFilters rejects malformed UUID and reversed date range", () => {
    const badPatientUuid = accessLogsApi.validateAccessLogsFilters({
      patientId: "invalid-uuid",
      actorId: "",
      actorRole: "all",
      dataScope: "all",
      result: "all",
      fromDate: "",
      toDate: "",
    });
    assert.ok(typeof badPatientUuid === "string" && badPatientUuid.length > 0);

    const badActorUuid = accessLogsApi.validateAccessLogsFilters({
      patientId: "",
      actorId: "not-a-uuid",
      actorRole: "all",
      dataScope: "all",
      result: "all",
      fromDate: "",
      toDate: "",
    });
    assert.ok(typeof badActorUuid === "string" && badActorUuid.length > 0);

    const badRange = accessLogsApi.validateAccessLogsFilters({
      patientId: "",
      actorId: "",
      actorRole: "all",
      dataScope: "all",
      result: "all",
      fromDate: "2026-11-30",
      toDate: "2026-11-01",
    });
    assert.ok(typeof badRange === "string" && badRange.length > 0);

    const ok = accessLogsApi.validateAccessLogsFilters({
      patientId: "550e8400-e29b-41d4-a716-446655440000",
      actorId: "6ba7b810-9dad-11d1-80b4-00c04fd430c8",
      actorRole: "all",
      dataScope: "all",
      result: "all",
      fromDate: "2026-11-01",
      toDate: "2026-11-30",
    });
    assert.equal(ok, null);
  });
});

describe("admin access-logs route, BFF proxy, and Sidebar preservation (TC-AL-21)", () => {
  it("Sidebar preserves scraper-logs and links /dashboard/access-logs", () => {
    const sidebar = readFileSync(join(ROOT, "components/layout/Sidebar.tsx"), "utf8");
    assert.match(sidebar, /href:\s*["']\/dashboard\/scraper-logs["']/);
    assert.match(sidebar, /href:\s*["']\/dashboard\/access-logs["']/);
  });

  it("BFF route /api/access-logs and page /dashboard/access-logs exist without Supabase", () => {
    const routePath = join(ROOT, "app/api/access-logs/route.ts");
    const pagePath = join(ROOT, "app/dashboard/access-logs/page.tsx");
    assert.ok(existsSync(routePath), "Missing app/api/access-logs/route.ts");
    assert.ok(existsSync(pagePath), "Missing app/dashboard/access-logs/page.tsx");
    const routeSrc = readFileSync(routePath, "utf8");
    const pageSrc = readFileSync(pagePath, "utf8");
    assert.match(routeSrc, /apiFetchWithSession/);
    assert.match(routeSrc, /toBrowserError/);
    assert.match(routeSrc, /no-store/);
    assert.match(routeSrc, /force-dynamic/);
    assert.doesNotMatch(routeSrc + pageSrc, /supabase/i);
  });
});
