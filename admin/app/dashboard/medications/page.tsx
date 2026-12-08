"use client";

import { ChevronLeft, ChevronRight } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import MedicationHeader from "../../../components/medications/MedicationHeader";
import MedicationStatsGrid from "../../../components/medications/MedicationStatsGrid";
import MedicationFilters from "../../../components/medications/MedicationFilters";
import MedicationTable from "../../../components/medications/MedicationTable";
import MedicationForm from "../../../components/medications/MedicationForm";
import MedicationDetailModal from "../../../components/medications/MedicationDetailModal";
import MedicationSyncBanner from "../../../components/medications/MedicationSyncBanner";
import { useCatalogExport } from "../../../hooks/useCatalogExport";
import { useMedications } from "../../../hooks/useMedications";
import { getMedication } from "../../../lib/api/medications";
import { exportMedicationCatalog } from "../../../lib/catalog-export";
import type { Medication, MedicationInput } from "../../../lib/types/medication";
import { TableSkeleton } from "../../../components/ui/Skeleton";
import { StateBlock } from "../../../components/ui/StateBlock";

const pageSize = 20;

export default function MedicationsPage() {
  const data = useMedications();
  const catalogExport = useCatalogExport(exportMedicationCatalog, data.handleAuthorization);
  const [isOpen, setIsOpen] = useState(false);
  const [editing, setEditing] = useState<Medication | null>(null);
  const [selected, setSelected] = useState<Medication | null>(null);
  const [error, setError] = useState("");
  const [opening, setOpening] = useState(false);
  const request = useRef(0);
  useEffect(() => {
    if (!data.denied) return;
    request.current++;
    setOpening(false);
    setIsOpen(false);
    setEditing(null);
    setSelected(null);
  }, [data.denied]);
  const edit = async (item: Medication) => {
    const sequence = ++request.current; setError(""); setOpening(true);
    try { const current = await getMedication(item.id); if (request.current === sequence) { setSelected(null); setEditing(current); setIsOpen(true); } }
    catch (reason) {
      if (request.current === sequence) {
        data.handleAuthorization(reason);
        setError(reason instanceof Error ? reason.message : "Không tải được thuốc.");
      }
    }
    finally { if (request.current === sequence) setOpening(false); }
  };
  const save = async (input: MedicationInput) => { await data.save(input, editing ?? undefined); setIsOpen(false); setEditing(null); };
  return <section className="medications-page catalog-admin">
    <MedicationHeader
      onOpenCreateModal={() => { setEditing(null); setIsOpen(true); }}
      onExportData={catalogExport.startExport}
      exporting={catalogExport.exporting}
      exportError={catalogExport.error}
      disabled={data.pending || data.loading || Boolean(data.error) || opening}
    />
    <div className="catalog-panel">
    <div className="catalog-toolbar">
      <MedicationFilters search={data.search} onChange={data.setSearch} />
      <MedicationStatsGrid total={data.loading || data.error ? null : data.total} />
    </div>
    {data.notice && <p className="catalog-notice" role="status">{data.notice}</p>}{error && <p className="live-error" role="alert">{error}</p>}
    {data.loading ? <TableSkeleton label="Đang tải thuốc…" columns={6} /> : data.error ? <StateBlock tone="error" title={data.error} description={data.notice ? "Thao tác trước đã được xác nhận; lỗi này xảy ra khi tải lại danh sách." : undefined} action={<button type="button" className="dashboard-action dashboard-action--secondary" onClick={data.reload}>Thử tải lại</button>} /> : <>
      {data.medications.length ? <MedicationTable medications={data.medications} onEdit={edit} onViewDetail={setSelected} onDelete={data.softDelete} disabled={data.pending || opening} /> : <StateBlock tone={data.search ? "no-match" : "empty"} title={data.search ? "Không có thuốc khớp tìm kiếm." : "Danh mục chưa có thuốc."} description={data.search ? "Thử tên khác hoặc xóa từ khóa tìm kiếm." : undefined} />}
    </>}
    {data.total > 0 && !data.error && (
      <nav className="catalog-pagination" aria-label="Phân trang danh mục thuốc" aria-busy={data.loading}>
        <p className="catalog-pagination__range" aria-live="polite">
          Hiển thị <strong>{(data.skip + 1).toLocaleString("vi-VN")}–{Math.min(data.skip + pageSize, data.total).toLocaleString("vi-VN")}</strong>
          {" / "}{data.total.toLocaleString("vi-VN")}
        </p>
        <div className="catalog-pagination__controls">
          <button type="button" title="Trang trước" aria-label="Trang trước" disabled={data.loading || data.pending || data.skip === 0} onClick={() => data.setSkip(Math.max(0, data.skip - pageSize))}>
            <ChevronLeft size={18} aria-hidden="true" />
          </button>
          <span className="catalog-pagination__current" aria-current="page">
            Trang <strong>{(Math.floor(data.skip / pageSize) + 1).toLocaleString("vi-VN")}</strong>
            {" / "}{Math.ceil(data.total / pageSize).toLocaleString("vi-VN")}
          </span>
          <button type="button" title="Trang sau" aria-label="Trang sau" disabled={data.loading || data.pending || data.skip + pageSize >= data.total} onClick={() => data.setSkip(data.skip + pageSize)}>
            <ChevronRight size={18} aria-hidden="true" />
          </button>
        </div>
      </nav>
    )}
    </div>
    <MedicationSyncBanner />
    {!data.denied && <>
      <MedicationForm isOpen={isOpen} initialData={editing} onClose={() => { if (!data.pending) setIsOpen(false); }} onSubmit={save} />
      <MedicationDetailModal key={selected?.id ?? "closed"} medication={selected} onClose={() => setSelected(null)} onEdit={edit} onError={data.handleAuthorization} />
    </>}
  </section>;
}
