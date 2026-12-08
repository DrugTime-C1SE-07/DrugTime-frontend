import type { SyncRun } from "../api/catalog-sync";

const PAGE_SIZE = 20;

export function syncQuery(source = "", status = "", offset = 0): URLSearchParams {
  const query = new URLSearchParams({ offset: String(offset), limit: String(PAGE_SIZE) });
  if (source) query.set("source", source);
  if (status) query.set("status", status);
  return query;
}

export function summarizeSync(runs: readonly SyncRun[]) {
  const totals = { inserted: 0, updated: 0, failed: 0 };
  for (const run of runs) {
    totals.inserted += run.records_inserted;
    totals.updated += run.records_updated;
    totals.failed += run.records_failed;
  }
  return totals;
}

export type SyncOutcomes = { success: number; running: number; failed: number; other: number; total: number };

/** Đếm kết quả của các lần chạy đã tải; trạng thái lạ (backend thêm mới) đếm vào "other", không bị bỏ. */
export function summarizeOutcomes(runs: readonly Pick<SyncRun, "status">[]): SyncOutcomes {
  const counts: SyncOutcomes = { success: 0, running: 0, failed: 0, other: 0, total: runs.length };
  for (const run of runs) {
    if (run.status === "thanh_cong") counts.success += 1;
    else if (run.status === "dang_chay") counts.running += 1;
    else if (run.status === "that_bai") counts.failed += 1;
    else counts.other += 1;
  }
  return counts;
}

export type SyncSeriesPoint = { id: number; startedAt: string; changed: number; failed: number };

/** Chuỗi theo thời gian cho biểu đồ: cũ → mới (API trả mới nhất trước). Không đổi mảng đầu vào. */
export function syncSeries(
  runs: readonly Pick<SyncRun, "id" | "started_at" | "records_inserted" | "records_updated" | "records_failed">[],
): SyncSeriesPoint[] {
  return [...runs]
    .sort((a, b) => Date.parse(a.started_at) - Date.parse(b.started_at) || a.id - b.id)
    .map((run) => ({
      id: run.id,
      startedAt: run.started_at,
      changed: run.records_inserted + run.records_updated,
      failed: run.records_failed,
    }));
}
