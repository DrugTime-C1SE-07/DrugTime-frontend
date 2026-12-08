"use client";

import { useRef, useState } from "react";
import { Eye, Pencil, Trash2, TriangleAlert } from "lucide-react";
import type { Medication, MedicationSource } from "../../lib/types/medication";
import { Modal } from "../ui/Modal";

const sourceLabels: Record<MedicationSource, string> = {
  dav_drugbank: "DAV DrugBank",
  qd_5948: "QĐ 5948",
  duoc_thu_qg: "Dược thư Quốc gia",
};

type Props = { medications: Medication[]; disabled?: boolean; onEdit: (item: Medication) => void; onViewDetail: (item: Medication) => void; onDelete: (item: Medication) => Promise<void> };
export default function MedicationTable({ medications, disabled, onEdit, onViewDetail, onDelete }: Props) {
  const [target, setTarget] = useState<Medication | null>(null);
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const busy = useRef(false);
  const close = () => { if (!busy.current) { setTarget(null); setError(""); } };
  const remove = async () => {
    if (!target || busy.current) return;
    busy.current = true; setSaving(true); setError("");
    try { await onDelete(target); setTarget(null); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "Không thể xóa thuốc."); }
    finally { busy.current = false; setSaving(false); }
  };
  return <>
    <div className="catalog-table-wrap" role="region" aria-label="Bảng danh mục thuốc" tabIndex={0}>
      <table className="live-table catalog-table catalog-table--medications" aria-label="Danh mục thuốc">
        <colgroup><col /><col /><col /><col /><col /><col /></colgroup>
        <thead><tr><th scope="col">ID</th><th scope="col">Tên thuốc</th><th scope="col">Hoạt chất</th><th scope="col">Hàm lượng</th><th scope="col">Nguồn</th><th scope="col">Thao tác</th></tr></thead>
        <tbody>
          {medications.map(item => (
            <tr key={item.id}>
              <td className="catalog-table__number">{item.id}</td>
              <th scope="row" className="catalog-table__name">{item.name}</th>
              <td><span className="catalog-table__preview">{item.raw_active_ingredient ?? "—"}</span></td>
              <td>{item.strength_text ?? "—"}</td>
              <td>{item.source ? <span className="catalog-chip">{sourceLabels[item.source] ?? item.source}</span> : "—"}</td>
              <td>
                <div className="catalog-row-actions">
                  <button className="catalog-row-actions__view" type="button" title="Chi tiết" aria-label={`Chi tiết ${item.name}`} onClick={() => onViewDetail(item)} disabled={disabled}><Eye size={16} strokeWidth={2} aria-hidden="true" /></button>
                  <button className="catalog-row-actions__edit" type="button" title="Sửa" aria-label={`Sửa ${item.name}`} onClick={() => onEdit(item)} disabled={disabled}><Pencil size={16} strokeWidth={2} aria-hidden="true" /></button>
                  <button className="catalog-row-actions__danger" type="button" title="Xóa" aria-label={`Xóa ${item.name}`} onClick={() => { setTarget(item); setError(""); }} disabled={disabled}><Trash2 size={16} strokeWidth={2} aria-hidden="true" /></button>
                </div>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
    <Modal isOpen={target !== null} onClose={close} title="Xóa thuốc khỏi danh mục?" subtitle="Xóa mềm: bản ghi được giữ trên máy chủ để truy vết." size="sm" tone="danger" icon={TriangleAlert} footer={<><button type="button" className="dashboard-action dashboard-action--secondary" onClick={close} disabled={saving}>Hủy</button><button type="button" className="dashboard-action dashboard-action--danger" onClick={remove} disabled={saving}>{saving ? "Đang xóa…" : "Xóa thuốc"}</button></>}>
    <div className="modal-confirm"><span className="modal-confirm__label">Thuốc</span><strong>{target?.name}</strong>{target?.strength_text ? <span className="modal-confirm__meta">{target.strength_text}</span> : null}<span className="modal-confirm__meta mono">ID {target?.id}</span></div>
    <p>Thuốc sẽ không còn xuất hiện trong danh mục đang sử dụng.</p>{error && <p role="alert" className="live-error">{error}</p>}
  </Modal></>;
}
