import Link from "next/link";

export default function DashboardHeader() {
  return (
    <header className="dashboard-header">
      <h1>Tổng quan dữ liệu</h1>
      <Link href="/dashboard/scraper-logs" className="dashboard-action dashboard-action--secondary">
        Xem nhật ký đồng bộ
      </Link>
    </header>
  );
}
