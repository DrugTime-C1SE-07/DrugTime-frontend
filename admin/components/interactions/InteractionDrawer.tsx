"use client";

import { useEffect, useRef, useState } from "react";
import type { DrugInput, FoodInput, HandlingType, Ingredient, Interaction, InteractionType, RuleKind, Threshold } from "../../lib/types/interaction";
import { listIngredients, ruleNames, thresholdInput } from "../../lib/api/interactions";
import { FileText, Gauge, History, Link2, ShieldPlus, type LucideIcon } from "lucide-react";
import { Modal } from "../ui/Modal";
import { Select } from "../ui/Select";

function IngredientPicker({ label, value, onChange, onError }: {
  label: string;
  value: Ingredient | null;
  onChange: (item: Ingredient | null) => void;
  onError: (reason: unknown) => void;
}) {
  const [search, setSearch] = useState(""); const [skip, setSkip] = useState(0);
  const [items, setItems] = useState<Ingredient[]>([]); const [total, setTotal] = useState(0);
  const [error, setError] = useState(""); const [loading, setLoading] = useState(true); const [revision, setRevision] = useState(0);
  useEffect(() => {
    const controller = new AbortController(); setLoading(true); setError("");
    listIngredients(search, skip, controller.signal).then(page => { if (!controller.signal.aborted) { setItems(page.items); setTotal(page.total); } })
      .catch(reason => {
        if (controller.signal.aborted) return;
        onError(reason);
        setError(reason instanceof Error ? reason.message : "Không tải được hoạt chất.");
      })
      .finally(() => { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [search, skip, revision, onError]);
  return <div className="live-picker"><label>{label}<input type="search" value={search} maxLength={100} placeholder="Tìm hoạt chất" onChange={event => { setSearch(event.target.value); setSkip(0); onChange(null); }} /></label>
    <p>{value ? `Đã chọn: ${value.standard_name} (ID ${value.id})` : "Chưa chọn hoạt chất"}</p>
    {loading ? <p role="status">Đang tìm…</p> : error ? <p role="alert">{error} <button type="button" onClick={() => setRevision(n => n + 1)}>Thử lại</button></p> : <>
      {items.length ? <ul>{items.map(item => <li key={item.id}><button type="button" aria-pressed={value?.id === item.id} onClick={() => onChange(item)}>{item.standard_name} — ID {item.id}</button></li>)}</ul> : <p>Không có hoạt chất khớp.</p>}
      <nav className="live-pagination" aria-label="Phân trang">
        <button type="button" disabled={skip === 0} onClick={() => setSkip(Math.max(0, skip - 20))}>Trang trước</button>
        <span aria-live="polite">{total === 0 ? "0 bản ghi" : `${skip + 1}–${Math.min(skip + 20, total)} / ${total}`}</span>
        <button type="button" disabled={skip + 20 >= total} onClick={() => setSkip(skip + 20)}>Trang sau</button>
      </nav>
    </>}
  </div>;
}

function FormSection({ id, title, hint, icon: Icon, children }: { id: string; title: string; hint: string; icon: LucideIcon; children: React.ReactNode }) {
  return <section className="form-section" aria-labelledby={`interaction-section-${id}`}>
    <div className="form-section__head"><span className="form-section__icon" aria-hidden="true"><Icon size={16} strokeWidth={2.2} /></span><div><h3 id={`interaction-section-${id}`}>{title}</h3><p>{hint}</p></div></div>
    <div className="live-form">{children}</div>
  </section>;
}

const req = <span className="field-required" aria-hidden="true">*</span>;

type Props = { isOpen: boolean; kind: RuleKind; interaction: Interaction | null; onClose: () => void; onSave: (input: DrugInput | FoodInput) => Promise<void>; onReload: () => Promise<void>; onError: (reason: unknown) => void };
export default function InteractionDrawer({ isOpen, kind, interaction, onClose, onSave, onReload, onError }: Props) {
  const [a, setA] = useState<Ingredient | null>(null); const [b, setB] = useState<Ingredient | null>(null);
  const [bMode, setBMode] = useState("catalog"); const [external, setExternal] = useState("");
  const [food, setFood] = useState(""); const [source, setSource] = useState(""); const [description, setDescription] = useState("");
  const [severity, setSeverity] = useState(4); const [interactionType, setInteractionType] = useState<InteractionType>("chong_chi_dinh");
  const [handling, setHandling] = useState<HandlingType>("tranh_phoi_hop"); const [interval, setInterval] = useState("");
  const [thresholds, setThresholds] = useState<Threshold[]>([]);
  const [saving, setSaving] = useState(false); const [error, setError] = useState(""); const busy = useRef(false);
  useEffect(() => {
    if (!isOpen) return;
    setError(""); setSource(interaction?.source ?? ""); setSeverity(interaction?.severity_level ?? 4);
    setA(interaction ? interaction.kind === "drug_drug" ? interaction.ingredient_a : interaction.ingredient : null);
    if (interaction?.kind === "drug_drug") {
      setB(interaction.ingredient_b); setBMode(interaction.ingredient_b ? "catalog" : "external"); setExternal(interaction.ingredient_b_external_name ?? "");
      setInteractionType(interaction.interaction_type); setHandling(interaction.handling_type); setInterval(interaction.min_interval_hours === null ? "" : String(interaction.min_interval_hours));
      setDescription(interaction.description); setThresholds(interaction.dose_thresholds.map(thresholdInput)); setFood("");
    } else {
      setB(null); setBMode("catalog"); setExternal(""); setInteractionType("chong_chi_dinh"); setHandling("tranh_phoi_hop"); setInterval(""); setThresholds([]);
      setDescription(interaction?.reason ?? ""); setFood(interaction?.food_to_avoid ?? "");
    }
  }, [interaction, isOpen]);
  const close = () => { if (!busy.current) onClose(); };
  const submit = async (event: React.FormEvent) => {
    event.preventDefault(); if (busy.current) return;
    if (!a || !description.trim() || !source.trim()) { setError("Chọn hoạt chất, nhập nội dung và nguồn chứng cứ."); return; }
    if (kind === "drug_drug" && (bMode === "catalog" ? !b : !external.trim())) { setError("Chọn hoạt chất B hoặc nhập tên ngoài danh mục."); return; }
    if (kind === "drug_food" && !food.trim()) { setError("Nhập thực phẩm cần tránh."); return; }
    const input: DrugInput | FoodInput = kind === "drug_drug" ? {
      ingredient_a_id: a.id,
      ...(bMode === "catalog" && b ? { ingredient_b_id: b.id } : { ingredient_b_external_name: external.trim() }),
      interaction_type: interactionType, severity_level: severity, handling_type: handling,
      min_interval_hours: interval === "" ? null : Number(interval), description: description.trim(), source: source.trim(), dose_thresholds: thresholds,
    } : { ingredient_id: a.id, food_to_avoid: food.trim(), severity_level: severity, reason: description.trim(), source: source.trim() };
    busy.current = true; setSaving(true); setError("");
    try { await onSave(input); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "Không thể lưu quy tắc."); }
    finally { busy.current = false; setSaving(false); }
  };
  const reload = async () => {
    if (busy.current) return; busy.current = true; setSaving(true); setError("");
    try { await onReload(); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "Không tải được phiên bản mới."); }
    finally { busy.current = false; setSaving(false); }
  };
  const changeThreshold = (index: number, patch: Partial<Threshold>) => setThresholds(previous => previous.map((item, position) => position === index ? { ...item, ...patch } : item));
  return <Modal isOpen={isOpen} onClose={close} title={interaction ? `Quy tắc #${interaction.id} — phiên bản ${interaction.version}` : kind === "drug_drug" ? "Thêm tương tác thuốc – thuốc" : "Thêm tương tác thuốc – thực phẩm"} subtitle={interaction ? undefined : "Quy tắc mới có hiệu lực ngay sau khi lưu."} icon={ShieldPlus} size="xl" footer={<>
    <span className="modal-footer__hint">{req} Bắt buộc</span><button type="button" className="dashboard-action dashboard-action--secondary" onClick={close} disabled={saving}>Hủy</button><button type="submit" form="interaction-editor" className="dashboard-action dashboard-action--primary" disabled={saving}>{saving ? "Đang xử lý…" : "Lưu quy tắc"}</button>
  </>}>
    {interaction && <div className="modal-meta"><div className="modal-meta__main"><strong>{ruleNames(interaction).join(" ↔ ")}</strong><span className="catalog-chip" data-level={interaction.severity_level}>Mức {interaction.severity_level}</span></div><p>Cặp hoạt chất không đổi khi sửa. Người cập nhật: {interaction.updated_by?.email ?? "Chưa có thông tin"}</p><button type="button" className="dashboard-action dashboard-action--secondary" disabled={saving} onClick={reload}><History size={15} aria-hidden="true" /> Tải bản hiện tại, bỏ thay đổi chưa lưu</button></div>}
    <form id="interaction-editor" onSubmit={submit}>{error && <p role="alert" className="live-error">{error}</p>}
      <fieldset disabled={saving} className="form-sections">
        {(!interaction || kind === "drug_food") && <FormSection id="target" title="Đối tượng tương tác" hint={kind === "drug_drug" ? "Chọn hai hoạt chất, hoặc một hoạt chất và tên ngoài danh mục." : "Hoạt chất và thực phẩm cần tránh dùng cùng."} icon={Link2}>
          {isOpen && !interaction && <IngredientPicker label="Hoạt chất A *" value={a} onChange={setA} onError={onError} />}
          {!interaction && kind === "drug_drug" && <><label className="live-form__wide">Đối tượng B<Select value={bMode} onChange={setBMode} disabled={saving} options={[{ value: "catalog", label: "Hoạt chất trong danh mục" }, { value: "external", label: "Tên ngoài danh mục" }]} /></label>
            {bMode === "catalog" ? isOpen && <IngredientPicker label="Hoạt chất B *" value={b} onChange={setB} onError={onError} /> : <label className="live-form__wide"><span>Tên đối tượng B{req}</span><input required maxLength={200} placeholder="VD: Thuốc cản quang chứa iod" value={external} onChange={event => setExternal(event.target.value)} /></label>}
          </>}
          {kind === "drug_food" && <label className="live-form__wide"><span>Thực phẩm cần tránh{req}</span><input required maxLength={200} placeholder="VD: Bưởi chùm" value={food} onChange={event => setFood(event.target.value)} /></label>}
        </FormSection>}
        <FormSection id="severity" title="Mức độ và xử trí" hint="Mức 4 là chống chỉ định; mức càng cao cảnh báo càng mạnh." icon={Gauge}>
          <fieldset className="severity-picker live-form__wide"><legend>Mức độ{req}</legend>
            <div className="severity-picker__options">{[1, 2, 3, 4].map(level => <label key={level} className="severity-picker__option" data-level={level}><input type="radio" name="interaction-severity" value={level} checked={severity === level} onChange={() => setSeverity(level)} />Mức {level}</label>)}</div>
          </fieldset>
          {kind === "drug_drug" && <><label>Phân loại<Select value={interactionType} onChange={value => setInteractionType(value as InteractionType)} disabled={saving} options={[{ value: "chong_chi_dinh", label: "Chống chỉ định" }, { value: "phu_thuoc_lieu", label: "Phụ thuộc liều" }]} /></label>
            <label>Cách xử trí<Select value={handling} onChange={value => setHandling(value as HandlingType)} disabled={saving} options={[{ value: "tranh_phoi_hop", label: "Tránh phối hợp" }, { value: "can_theo_doi", label: "Cần theo dõi" }, { value: "cach_gio", label: "Cách giờ" }, { value: "giam_lieu", label: "Giảm liều" }]} /></label>
            <label className="live-form__wide">Khoảng cách giờ<span className="field-hint">Chỉ điền khi cách xử trí là cách giờ (0–168).</span><input type="number" min={0} max={168} step="any" value={interval} onChange={event => setInterval(event.target.value)} /></label>
          </>}
        </FormSection>
        <FormSection id="content" title="Nội dung và chứng cứ" hint="Nội dung hiển thị cho người bệnh và nguồn để đối chiếu." icon={FileText}>
          <label className="live-form__wide"><span>{kind === "drug_drug" ? "Mô tả tương tác" : "Lý do cần tránh"}{req}</span><textarea required maxLength={4000} rows={5} value={description} onChange={event => setDescription(event.target.value)} /></label>
          <label className="live-form__wide"><span>Nguồn chứng cứ{req}</span><textarea required maxLength={500} placeholder="VD: Dược thư Quốc gia Việt Nam 2022" value={source} onChange={event => setSource(event.target.value)} /></label>
        </FormSection>
        {kind === "drug_drug" && <section className="live-thresholds"><h3>Ngưỡng liều</h3><p>Chống chỉ định không có ngưỡng liều; mức độ phải là 4. Mỗi ngưỡng có ít nhất một giới hạn.</p>
          {thresholds.map((threshold, index) => <fieldset key={index}><legend>Ngưỡng {index + 1}</legend>
            <label>Hoạt chất<Select value={threshold.ingredient_ref} onChange={value => changeThreshold(index, { ingredient_ref: value as "A" | "B" })} disabled={saving} options={bMode === "catalog" ? [{ value: "A", label: "A" }, { value: "B", label: "B" }] : [{ value: "A", label: "A" }]} /></label>
            <label>Liều tối thiểu<input type="number" min={0} step="any" value={threshold.min_dose ?? ""} onChange={event => changeThreshold(index, { min_dose: event.target.value === "" ? null : Number(event.target.value) })} /></label>
            <label>Liều tối đa<input type="number" min={0} step="any" value={threshold.max_dose ?? ""} onChange={event => changeThreshold(index, { max_dose: event.target.value === "" ? null : Number(event.target.value) })} /></label>
            <label>Đơn vị *<input required maxLength={50} value={threshold.dose_unit} onChange={event => changeThreshold(index, { dose_unit: event.target.value })} /></label>
            <label>Mức độ ngưỡng *<input required type="number" min={1} max={4} step={1} value={threshold.severity_level} onChange={event => changeThreshold(index, { severity_level: Number(event.target.value) })} /></label>
            <label>Cảnh báo *<textarea required maxLength={1000} value={threshold.warning_text} onChange={event => changeThreshold(index, { warning_text: event.target.value })} /></label>
            <button type="button" onClick={() => setThresholds(previous => previous.filter((_, position) => position !== index))}>Bỏ ngưỡng {index + 1}</button>
          </fieldset>)}
          <button type="button" disabled={thresholds.length >= 20} onClick={() => setThresholds(previous => [...previous, { ingredient_ref: "A", min_dose: null, max_dose: null, dose_unit: "", severity_level: 1, warning_text: "" }])}>Thêm ngưỡng</button>
        </section>}
      </fieldset>
    </form>
  </Modal>;
}
