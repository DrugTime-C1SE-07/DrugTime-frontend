"use client";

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
  return <section className="medications-page">
    <MedicationHeader
      onOpenCreateModal={() => { setEditing(null); setIsOpen(true); }}
      onExportData={catalogExport.startExport}
      exporting={catalogExport.exporting}
      exportError={catalogExport.error}
      disabled={data.pending || data.loading || Boolean(data.error) || opening}
    />
    <MedicationFilters search={data.search} onChange={data.setSearch} />
    <MedicationStatsGrid total={data.loading || data.error ? null : data.total} />
    {data.notice && <p role="status">{data.notice}</p>}{error && <p role="alert">{error}</p>}
    {data.loading ? <p role="status">Đang tải thuốc…</p> : data.error ? <div role="alert" className="live-error">{data.error} {data.notice && "Thao tác trước đã được xác nhận; lỗi này xảy ra khi tải lại danh sách."} <button type="button" onClick={data.reload}>Thử tải lại</button></div> : <>
      {data.medications.length ? <MedicationTable medications={data.medications} onEdit={edit} onViewDetail={setSelected} onDelete={data.softDelete} disabled={data.pending || opening} /> : <p>Không có thuốc khớp tìm kiếm.</p>}
      <nav className="live-pagination" aria-label="Phân trang">
        <button type="button" disabled={data.pending || data.skip === 0} onClick={() => data.setSkip(Math.max(0, data.skip - 20))}>Trang trước</button>
        <span aria-live="polite">{data.total === 0 ? "0 bản ghi" : `${data.skip + 1}–${Math.min(data.skip + 20, data.total)} / ${data.total}`}</span>
        <button type="button" disabled={data.pending || data.skip + 20 >= data.total} onClick={() => data.setSkip(data.skip + 20)}>Trang sau</button>
      </nav>
    </>}
    <MedicationSyncBanner />
    {!data.denied && <>
      <MedicationForm isOpen={isOpen} initialData={editing} onClose={() => { if (!data.pending) setIsOpen(false); }} onSubmit={save} />
      <MedicationDetailModal key={selected?.id ?? "closed"} medication={selected} onClose={() => setSelected(null)} onEdit={edit} onError={data.handleAuthorization} />
    </>}
  </section>;
}
