import { browserRequest, jsonOptions } from "./browser-client";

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

export type SyncTriggerResponse = {
  job_id: string;
  source: "dav_drugbank";
  status: "queued";
};

export type TopbarSyncTone = "success" | "running" | "error" | "warning" | "idle";

export type TopbarSyncSummary = {
  label: string;
  tone: TopbarSyncTone;
  notificationCount: number;
  notificationTitle: string;
  notificationMessage: string;
};

export function formatSyncNotification(run: SyncRun) {
  const time = run.finished_at ?? run.started_at;
  const stats = [
    `${run.records_inserted.toLocaleString("vi-VN")} thêm mới`,
    `${run.records_updated.toLocaleString("vi-VN")} cập nhật`,
    `${run.records_failed.toLocaleString("vi-VN")} lỗi`,
  ].join(" · ");
  return {
    source: SYNC_SOURCES[run.source] ?? run.source,
    status: SYNC_STATUSES[run.status],
    time,
    timeLabel: syncTime(time),
    details: run.status === "dang_chay" ? "Đang xử lý danh mục." : stats,
  };
}

export function syncTime(value: string | null): string {
  return value ? new Date(value).toLocaleString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh" }) : "—";
}

export function formatTopbarSyncStatus(run: SyncRun | null, unavailable = false): TopbarSyncSummary {
  if (unavailable) {
    return {
      label: "Không rõ trạng thái sync",
      tone: "warning",
      notificationCount: 0,
      notificationTitle: "Trạng thái đồng bộ",
      notificationMessage: "Không tải được lịch sử đồng bộ danh mục.",
    };
  }
  if (!run) {
    return {
      label: "Chưa có dữ liệu đồng bộ",
      tone: "idle",
      notificationCount: 0,
      notificationTitle: "Thông báo hệ thống",
      notificationMessage: "Chưa ghi nhận lượt đồng bộ danh mục nào.",
    };
  }
  const sourceLabel = SYNC_SOURCES[run.source] ?? run.source;
  const at = syncTime(run.finished_at ?? run.started_at);
  if (run.status === "dang_chay") {
    return {
      label: "Đang đồng bộ danh mục...",
      tone: "running",
      notificationCount: 1,
      notificationTitle: "Đang đồng bộ danh mục",
      notificationMessage: `Nguồn ${sourceLabel} bắt đầu lúc ${syncTime(run.started_at)}.`,
    };
  }
  if (run.status === "that_bai") {
    return {
      label: `Sync lỗi: ${at}`,
      tone: "error",
      notificationCount: 1,
      notificationTitle: "Đồng bộ danh mục thất bại",
      notificationMessage: `Lượt đồng bộ ${sourceLabel} lúc ${at} thất bại (${run.records_failed.toLocaleString("vi-VN")} bản ghi lỗi).`,
    };
  }
  const failedSuffix =
    run.records_failed > 0 ? `, ${run.records_failed.toLocaleString("vi-VN")} lỗi` : "";
  return {
    label: `Sync: ${at}`,
    tone: "success",
    notificationCount: 1,
    notificationTitle: "Thông báo đồng bộ danh mục",
    notificationMessage: `${sourceLabel} (${at}): +${run.records_inserted.toLocaleString("vi-VN")} mới, ${run.records_updated.toLocaleString("vi-VN")} cập nhật${failedSuffix}.`,
  };
}

export function triggerCatalogSync(source: "dav_drugbank" = "dav_drugbank"): Promise<SyncTriggerResponse> {
  return browserRequest<SyncTriggerResponse>("/api/session/catalog-sync", jsonOptions("POST", { source }));
}

export function fetchLatestSyncRunClient(): Promise<SyncPage> {
  return browserRequest<SyncPage>("/api/session/catalog-sync?limit=1&offset=0");
}

export function fetchRecentSyncRunsClient(signal: AbortSignal): Promise<SyncPage> {
  return browserRequest<SyncPage>("/api/session/catalog-sync?limit=5&offset=0", { signal });
}
