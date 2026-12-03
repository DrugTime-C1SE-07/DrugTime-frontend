"use client";

type Props = {
  onOpenCreateModal: () => void;
  onExportData: () => void;
  exporting: boolean;
  exportError: string;
  disabled?: boolean;
};

export default function InteractionHeader({ onOpenCreateModal, onExportData, exporting, exportError, disabled }: Props) {
  return <header className="dashboard-header">
    <div><h1>Quy tắc tương tác</h1><p>Quản lý theo hoạt chất và phiên bản đã lưu.</p></div>
    <div>
      <div className="live-actions">
        <button className="dashboard-action dashboard-action--secondary" type="button" onClick={onExportData} disabled={disabled || exporting}>
          <span aria-live="polite">{exporting ? "Đang xuất…" : "Xuất toàn bộ quy tắc (JSON)"}</span>
        </button>
        <button className="dashboard-action dashboard-action--primary" type="button" onClick={onOpenCreateModal} disabled={disabled}>Thêm quy tắc</button>
      </div>
      <div aria-live="polite">
        {exportError && <p className="live-error">{exportError}</p>}
      </div>
    </div>
  </header>;
}
