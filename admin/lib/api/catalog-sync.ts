import { apiFetchWithSession } from "./client";
import type { SyncPage, SyncRun } from "./catalog-sync-client";

export {
  REVIEW_REASON_MAX,
  SYNC_SOURCES,
  SYNC_STATUSES,
  formatTopbarSyncStatus,
  pendingRemovals,
  reviewReason,
  syncTime,
  type SyncPage,
  type SyncRun,
  type TopbarSyncSummary,
  type TopbarSyncTone,
} from "./catalog-sync-client";

export function fetchSyncRuns(query: URLSearchParams): Promise<SyncPage> {
  return apiFetchWithSession<SyncPage>(`/admin/catalog/sync-runs?${query}`, { method: "GET" });
}

export function approveSyncRun(id: number): Promise<SyncRun> {
  return apiFetchWithSession<SyncRun>(`/admin/catalog/sync-runs/${id}/approve`, { method: "POST" });
}

export function rejectSyncRun(id: number, reason: string): Promise<SyncRun> {
  return apiFetchWithSession<SyncRun>(`/admin/catalog/sync-runs/${id}/reject`, { method: "POST", body: { reason } });
}
