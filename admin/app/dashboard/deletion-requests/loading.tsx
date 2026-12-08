import { TableSkeleton } from "../../../components/ui/Skeleton";

export default function DeletionRequestsLoading() {
  return (
    <section className="deletion-queue" aria-busy="true">
      <header className="medications-header">
        <div>
          <h1>Yêu cầu xóa dữ liệu</h1>
          <p>Các yêu cầu đang chờ duyệt, yêu cầu cũ nhất ở trên cùng.</p>
        </div>
      </header>
      <div className="medication-table-card deletion-queue__card">
        <TableSkeleton label="Đang tải hàng chờ…" columns={4} rows={5} />
      </div>
    </section>
  );
}
