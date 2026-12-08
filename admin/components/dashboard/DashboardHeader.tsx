import Link from "next/link";

export default function DashboardHeader() {
  return (
    <header className="dashboard-header">
      <div>
        <h1>Tổng quan dữ liệu</h1>
        <p>Danh mục thuốc và tình trạng đồng bộ, cập nhật mỗi lần tải trang.</p>
      </div>
      <Link href="/dashboard/scraper-logs" className="dashboard-action dashboard-action--secondary">
        Xem nhật ký đồng bộ
      </Link>
    </header>
  );
}
