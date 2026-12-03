import { apiFetchWithSession } from "./client";
import type { SyncPage } from "./catalog-sync-client";

export {
  SYNC_SOURCES,
  SYNC_STATUSES,
  formatTopbarSyncStatus,
  syncTime,
  type SyncPage,
  type SyncRun,
  type TopbarSyncSummary,
  type TopbarSyncTone,
} from "./catalog-sync-client";

export function fetchSyncRuns(query: URLSearchParams): Promise<SyncPage> {
  return apiFetchWithSession<SyncPage>(`/admin/catalog/sync-runs?${query}`, { method: "GET" });
}
