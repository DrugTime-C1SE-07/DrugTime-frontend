/** Khung xương của bảng khi đang tải. Nhãn trạng thái đặt ở vùng ẩn để trình đọc màn hình vẫn nghe "Đang tải…". */
export function TableSkeleton({ label, rows = 6, columns = 5 }: { label: string; rows?: number; columns?: number }) {
  return (
    <div className="table-skeleton" role="status" aria-live="polite">
      <span className="visually-hidden">{label}</span>
      <div className="table-skeleton__head" aria-hidden="true">
        {Array.from({ length: columns }, (_, column) => (
          <span key={column} className="skeleton skeleton--head" />
        ))}
      </div>
      {Array.from({ length: rows }, (_, row) => (
        <div key={row} className="table-skeleton__row" aria-hidden="true" style={{ animationDelay: `${Math.min(row, 8) * 45}ms` }}>
          {Array.from({ length: columns }, (_, column) => (
            <span
              key={column}
              className="skeleton"
              style={{ width: `${column === 1 ? 82 : 46 + ((row * 7 + column * 13) % 40)}%` }}
            />
          ))}
        </div>
      ))}
    </div>
  );
}
