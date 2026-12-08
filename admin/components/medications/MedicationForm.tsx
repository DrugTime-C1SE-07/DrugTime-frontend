"use client";

import { useEffect, useRef, useState } from "react";
import { BookMarked, Factory, Pill, type LucideIcon } from "lucide-react";
import { Modal } from "../ui/Modal";
import type { Medication, MedicationInput, MedicationSource } from "../../lib/types/medication";
import { Select } from "../ui/Select";

const empty: MedicationInput = { name: "", raw_active_ingredient: null, strength_text: null, dosage_form: null, manufacturer_name: null, manufacturer_country: null, packaging_spec: null, source: null, source_ref: null };
type TextField = "name" | "raw_active_ingredient" | "strength_text" | "dosage_form" | "manufacturer_name" | "manufacturer_country" | "packaging_spec";
type FieldSpec = { field: TextField; label: string; max: number; placeholder: string; wide?: boolean };
const sections: { id: string; title: string; hint: string; icon: LucideIcon; fields: FieldSpec[] }[] = [
  { id: "info", title: "Thông tin thuốc", hint: "Tên và thành phần hiển thị trong danh mục.", icon: Pill, fields: [
    { field: "name", label: "Tên thuốc", max: 255, placeholder: "VD: Panadol Extra", wide: true },
    { field: "raw_active_ingredient", label: "Hoạt chất ghi trên thuốc", max: 500, placeholder: "VD: Paracetamol 500mg; Cafein 65mg", wide: true },
    { field: "strength_text", label: "Hàm lượng", max: 100, placeholder: "VD: 500mg" },
    { field: "dosage_form", label: "Dạng bào chế", max: 100, placeholder: "VD: Viên nén bao phim" },
  ] },
  { id: "maker", title: "Sản xuất và đóng gói", hint: "Thông tin nhà sản xuất in trên bao bì.", icon: Factory, fields: [
    { field: "manufacturer_name", label: "Nhà sản xuất", max: 255, placeholder: "VD: Bayer AG" },
    { field: "manufacturer_country", label: "Quốc gia sản xuất", max: 100, placeholder: "VD: Germany" },
    { field: "packaging_spec", label: "Quy cách đóng gói", max: 255, placeholder: "VD: Hộp 2 vỉ x 14 viên", wide: true },
  ] },
];
const sourceOptions = [
  { value: "", label: "Không có nguồn tham chiếu" }, { value: "dav_drugbank", label: "DAV / DrugBank" },
  { value: "qd_5948", label: "Quyết định 5948" }, { value: "duoc_thu_qg", label: "Dược thư Quốc gia" },
];
type Props = { isOpen: boolean; initialData: Medication | null; onClose: () => void; onSubmit: (input: MedicationInput) => Promise<void> };

export default function MedicationForm({ isOpen, initialData, onClose, onSubmit }: Props) {
  const [values, setValues] = useState<MedicationInput>(empty);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const busy = useRef(false);
  useEffect(() => { setValues(initialData ? { ...initialData } : { ...empty }); setError(""); }, [initialData, isOpen]);
  const close = () => { if (!busy.current) onClose(); };
  const submit = async (event: React.FormEvent) => {
    event.preventDefault();
    if (busy.current) return;
    if (!values.name.trim()) { setError("Vui lòng nhập tên thuốc."); return; }
    if (Boolean(values.source) !== Boolean(values.source_ref?.trim())) { setError("Nguồn và mã tham chiếu phải cùng có giá trị hoặc cùng để trống."); return; }
    busy.current = true; setSaving(true); setError("");
    try { await onSubmit({ ...values, name: values.name.trim(), source_ref: values.source_ref?.trim() || null }); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "Không thể lưu thuốc."); }
    finally { busy.current = false; setSaving(false); }
  };
  return <Modal isOpen={isOpen} onClose={close} title={initialData ? "Sửa thuốc" : "Thêm thuốc"} subtitle={initialData ? `ID ${initialData.id} · ${initialData.name}` : "Thêm một thuốc mới vào danh mục dùng chung."} icon={Pill} size="lg" footer={<>
    <span className="modal-footer__hint"><span className="field-required" aria-hidden="true">*</span> Bắt buộc</span>
    <button type="button" className="dashboard-action dashboard-action--secondary" onClick={close} disabled={saving}>Hủy</button>
    <button type="submit" form="medication-editor" className="dashboard-action dashboard-action--primary" disabled={saving}>{saving ? "Đang lưu…" : "Lưu thuốc"}</button>
  </>}><form id="medication-editor" onSubmit={submit}>
    {error && <p className="live-error" role="alert">{error}</p>}
    <fieldset disabled={saving} className="form-sections">
      {sections.map(({ id, title, hint, icon: Icon, fields }) => <section key={id} className="form-section" aria-labelledby={`medication-section-${id}`}>
        <div className="form-section__head"><span className="form-section__icon" aria-hidden="true"><Icon size={16} strokeWidth={2.2} /></span><div><h3 id={`medication-section-${id}`}>{title}</h3><p>{hint}</p></div></div>
        <div className="live-form">
          {fields.map(({ field, label, max, placeholder, wide }) => <label key={field} className={wide ? "live-form__wide" : undefined}>
            <span>{label}{field === "name" && <span className="field-required" aria-hidden="true">*</span>}</span>
            <input required={field === "name"} maxLength={max} placeholder={placeholder} value={values[field] ?? ""} onChange={event => setValues(previous => ({ ...previous, [field]: field === "name" ? event.target.value : event.target.value || null }))} />
          </label>)}
        </div>
      </section>)}
      <section className="form-section" aria-labelledby="medication-section-source">
        <div className="form-section__head"><span className="form-section__icon" aria-hidden="true"><BookMarked size={16} strokeWidth={2.2} /></span><div><h3 id="medication-section-source">Nguồn tham chiếu</h3><p>Nguồn và mã tham chiếu cùng điền hoặc cùng để trống.</p></div></div>
        <div className="live-form">
          <label>Nguồn<Select value={values.source ?? ""} onChange={value => setValues(previous => ({ ...previous, source: value as MedicationSource || null }))} options={sourceOptions} disabled={saving} /></label>
          <label>Mã tham chiếu nguồn<input maxLength={255} placeholder="VD: 400110202126" value={values.source_ref ?? ""} onChange={event => setValues(previous => ({ ...previous, source_ref: event.target.value || null }))} /></label>
        </div>
      </section>
    </fieldset>
  </form></Modal>;
}
