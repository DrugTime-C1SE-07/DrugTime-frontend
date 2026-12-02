import { AlertTriangle, ClipboardCheck, Database } from "lucide-react";

import DashboardHeader from "../../components/dashboard/DashboardHeader";
import KpiCard from "../../components/dashboard/KpiCard";
import SyncStatusPanel from "../../components/dashboard/SyncStatusPanel";
import { fetchSyncRuns } from "../../lib/api/catalog-sync";
import { ApiError, apiFetchWithSession } from "../../lib/api/client";
import { summarizeSync, syncQuery } from "../../lib/dashboard/metrics";

export const dynamic = "force-dynamic";

export default async function DashboardPage() {
  const [medications, sync] = await Promise.allSettled([
    apiFetchWithSession<{ total: number }>("/admin/medications?skip=0&limit=1", { method: "GET" }),
    fetchSyncRuns(syncQuery()),
  ]);
  const denied = [medications, sync].find((result) => result.status === "rejected"
    && result.reason instanceof ApiError && (result.reason.status === 401 || result.reason.status === 403));
  if (denied?.status === "rejected") {
    return (
      <section className="dashboard-page">
        <DashboardHeader />
        <p role="alert">{denied.reason.status === 401 ? "Phiên đăng nhập đã hết hạn." : "Bạn không có quyền xem tổng quan."}</p>
      </section>
    );
  }
  const syncPage = sync.status === "fulfilled" ? sync.value : null;
  const metrics = syncPage ? summarizeSync(syncPage.items) : null;
  const scope = syncPage ? `${syncPage.items.length} lần chạy gần đây` : "Không tải được lịch sử đồng bộ";
  const format = (value: number | undefined) => value === undefined ? "—" : value.toLocaleString("vi-VN");

  return (
    <section className="dashboard-page">
      <DashboardHeader />
      <div className="dashboard-kpi-grid">
        <KpiCard tone="accent" featured icon={Database} eyebrow="Danh mục"
          title="Tổng số thuốc" value={format(medications.status === "fulfilled" ? medications.value.total : undefined)}
          unit="thuốc" footerPrimary={medications.status === "fulfilled" ? "Danh mục thuốc hiện tại" : "Không tải được tổng số thuốc"}
          footerSecondary="Danh mục thuốc" />
        <KpiCard tone="warning" icon={ClipboardCheck} eyebrow="Đồng bộ"
          title="Bản ghi thêm hoặc cập nhật" value={format(metrics ? metrics.inserted + metrics.updated : undefined)}
          unit="bản ghi" footerPrimary={scope} footerSecondary="Nhật ký đồng bộ" />
        <KpiCard tone="danger" icon={AlertTriangle} eyebrow="Đồng bộ"
          title="Bản ghi lỗi" value={format(metrics?.failed)} unit="bản ghi"
          footerPrimary={scope} footerSecondary="Nhật ký đồng bộ" />
      </div>
      <SyncStatusPanel runs={syncPage?.items ?? null} limit={syncPage?.limit ?? 20} />
    </section>
  );
}
