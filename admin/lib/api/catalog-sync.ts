import { apiFetchWithSession } from "./client";

export const SYNC_SOURCES = { dav_drugbank: "DAV DrugBank", duoc_thu_qg: "Dược thư Quốc gia" } as const;
export const SYNC_STATUSES = { dang_chay: "Đang chạy", thanh_cong: "Thành công", that_bai: "Thất bại" } as const;

export type SyncRun = {
  id: number;
  source: keyof typeof SYNC_SOURCES;
  status: keyof typeof SYNC_STATUSES;
  started_at: string;
  finished_at: string | null;
  records_inserted: number;
  records_updated: number;
  records_failed: number;
};

export type SyncPage = { items: SyncRun[]; total: number; limit: number; offset: number };

export function fetchSyncRuns(query: URLSearchParams): Promise<SyncPage> {
  return apiFetchWithSession<SyncPage>(`/admin/catalog/sync-runs?${query}`, { method: "GET" });
}

export function syncTime(value: string | null): string {
  return value ? new Date(value).toLocaleString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh" }) : "—";
}
