"use client";

import { Bell, CircleHelp, RefreshCw, UserRound } from "lucide-react";
import { useRouter } from "next/navigation";
import { useEffect, useState } from "react";

import { BrowserApiError } from "../../lib/api/browser-client";
import {
  fetchLatestSyncRunClient,
  formatTopbarSyncStatus,
  triggerCatalogSync,
  type SyncRun,
} from "../../lib/api/catalog-sync-client";
import LogoutButton from "../auth/LogoutButton";
import { useToast } from "../ui/Toast";

type TopbarProps = {
  initialLatestRun?: SyncRun | null;
  initialSyncUnavailable?: boolean;
};

export default function Topbar({
  initialLatestRun = null,
  initialSyncUnavailable = false,
}: TopbarProps) {
  const router = useRouter();
  const { showToast } = useToast();
  const [latestRun, setLatestRun] = useState<SyncRun | null>(initialLatestRun);
  const [syncUnavailable, setSyncUnavailable] = useState(initialSyncUnavailable);
  const [isTriggering, setIsTriggering] = useState(false);

  useEffect(() => {
    setLatestRun(initialLatestRun);
    setSyncUnavailable(initialSyncUnavailable);
  }, [initialLatestRun, initialSyncUnavailable]);

  const summary = formatTopbarSyncStatus(latestRun, syncUnavailable);
  const syncRunning = latestRun?.status === "dang_chay";

  async function refreshLatestRun() {
    try {
      const page = await fetchLatestSyncRunClient();
      setLatestRun(page.items[0] ?? null);
      setSyncUnavailable(false);
    } catch {
      // Giữ trạng thái hiện tại nếu làm mới nền thất bại; toast chính đã báo kết quả trigger.
    }
  }

  async function handleTriggerSync() {
    if (isTriggering || syncRunning) return;
    setIsTriggering(true);
    try {
      const queued = await triggerCatalogSync("dav_drugbank");
      showToast({
        type: "success",
        title: "Đã xếp hàng đồng bộ",
        message: `Đã gửi yêu cầu đồng bộ DAV DrugBank (mã tác vụ: ${queued.job_id}).`,
      });
      await refreshLatestRun();
      router.refresh();
    } catch (error) {
      if (error instanceof BrowserApiError && error.status === 409) {
        showToast({
          type: "warning",
          title: "Đồng bộ đang chạy",
          message: "Nguồn DAV DrugBank đang có lượt đồng bộ đang chạy. Vui lòng chờ hoàn tất.",
        });
        await refreshLatestRun();
        router.refresh();
      } else if (error instanceof BrowserApiError && (error.status === 401 || error.status === 403)) {
        showToast({
          type: "error",
          title: "Không có quyền thực hiện",
          message: error.message,
        });
      } else {
        showToast({
          type: "error",
          title: "Không kích hoạt được đồng bộ",
          message: "Hàng đợi đồng bộ hoặc máy chủ tạm thời không khả dụng. Vui lòng thử lại sau.",
        });
      }
    } finally {
      setIsTriggering(false);
    }
  }

  return (
    <header className="admin-topbar" aria-label="Thanh công cụ quản trị">
      <div className="admin-topbar__actions">
        <div className="admin-topbar__sync" aria-label={summary.label}>
          <span
            className={`admin-topbar__sync-dot admin-topbar__sync-dot--${summary.tone}`}
            aria-hidden="true"
          />
          <strong>{summary.label}</strong>
        </div>

        <button
          className="admin-topbar__sync-button"
          type="button"
          onClick={handleTriggerSync}
          disabled={isTriggering || syncRunning}
          aria-busy={isTriggering}
          aria-label="Đồng bộ danh mục DAV ngay"
          title={syncRunning ? "Đang có lượt đồng bộ chạy" : "Kích hoạt đồng bộ danh mục DAV"}
        >
          <RefreshCw size={15} strokeWidth={2.2} aria-hidden="true" />
          <span>{isTriggering ? "Đang gửi…" : syncRunning ? "Đang chạy" : "Đồng bộ"}</span>
        </button>

        <button
          className="admin-topbar__icon-button"
          type="button"
          aria-label="Trợ giúp"
          title="Trợ giúp nghiệp vụ Dược lâm sàng"
          onClick={() => {
            showToast({
              type: "info",
              title: "Tài liệu Dược Lâm Sàng",
              message: "Căn cứ Quyết định 5948/QĐ-BYT ban hành hướng dẫn kiểm tra tương tác thuốc.",
            });
          }}
        >
          <CircleHelp size={18} strokeWidth={2} />
        </button>

        <button
          className="admin-topbar__icon-button"
          type="button"
          aria-label="Thông báo"
          title={
            summary.notificationCount > 0
              ? `${summary.notificationCount} thông báo đồng bộ mới`
              : "Không có thông báo mới"
          }
          onClick={() => {
            showToast({
              type: summary.tone === "error" ? "error" : "info",
              title: summary.notificationTitle,
              message: summary.notificationMessage,
            });
          }}
        >
          <Bell size={18} strokeWidth={2} />
          {summary.notificationCount > 0 ? (
            <span
              className="admin-topbar__notification-dot"
              aria-label={`${summary.notificationCount} thông báo mới`}
            />
          ) : null}
        </button>

        <button className="admin-topbar__profile" type="button" aria-label="Tài khoản quản trị">
          <UserRound size={18} strokeWidth={2.2} />
        </button>

        <LogoutButton iconSize={18} />
      </div>
    </header>
  );
}
