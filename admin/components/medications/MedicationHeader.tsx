"use client";

type Props = {
  onOpenCreateModal: () => void;
  onExportData: () => void;
  exporting: boolean;
  exportError: string;
  disabled?: boolean;
};

export default function MedicationHeader({ onOpenCreateModal, onExportData, exporting, exportError, disabled }: Props) {
  return <header className="dashboard-header">
    <div><h1>Danh mục thuốc</h1><p>Quản lý dữ liệu thuốc đã lưu trên máy chủ.</p></div>
    <div>
      <div className="live-actions">
        <button className="dashboard-action dashboard-action--secondary" type="button" onClick={onExportData} disabled={disabled || exporting}>
          <span aria-live="polite">{exporting ? "Đang xuất…" : "Xuất toàn bộ thuốc (JSON)"}</span>
        </button>
        <button className="dashboard-action dashboard-action--primary" type="button" onClick={onOpenCreateModal} disabled={disabled}>Thêm thuốc</button>
      </div>
      <div aria-live="polite">
        {exportError && <p className="live-error">{exportError}</p>}
      </div>
    </div>
  </header>;
}
