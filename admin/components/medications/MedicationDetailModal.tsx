"use client";

import { useEffect, useState } from "react";
import type { Medication } from "../../lib/types/medication";
import type { Interaction, RuleKind } from "../../lib/types/interaction";
import { getMedication } from "../../lib/api/medications";
import { listInteractions, ruleKey, ruleNames } from "../../lib/api/interactions";
import { Pencil, Pill } from "lucide-react";
import { Modal } from "../ui/Modal";
import { StateBlock } from "../ui/StateBlock";
import { Select } from "../ui/Select";

export default function MedicationDetailModal({ medication, onClose, onEdit, onError }: {
  medication: Medication | null;
  onClose: () => void;
  onEdit: (item: Medication) => void;
  onError: (reason: unknown) => void;
}) {
  const [detail, setDetail] = useState<Medication | null>(null);
  const [rules, setRules] = useState<Interaction[]>([]);
  const [kind, setKind] = useState<RuleKind>("drug_drug");
  const [skip, setSkip] = useState(0);
  const [total, setTotal] = useState(0);
  const [error, setError] = useState("");
  const [ruleError, setRuleError] = useState("");
  const [loading, setLoading] = useState(false);
  const [revision, setRevision] = useState(0);
  const id = medication?.id;
  useEffect(() => { setSkip(0); setKind("drug_drug"); }, [id]);
  useEffect(() => {
    if (id === undefined) return;
    const controller = new AbortController(); setDetail(null); setError("");
    getMedication(id, controller.signal).then(value => {
      if (!controller.signal.aborted) setDetail(value);
    }).catch(reason => {
      if (controller.signal.aborted) return;
      onError(reason);
      setError(reason instanceof Error ? reason.message : "Không tải được chi tiết thuốc.");
    });
    return () => controller.abort();
  }, [id, revision, onError]);
  useEffect(() => {
    if (id === undefined) return;
    const controller = new AbortController(); setLoading(true); setRules([]); setRuleError("");
    listInteractions({ kind, search: "", severity: "", interactionType: "" }, skip, controller.signal, id).then(page => {
      if (!controller.signal.aborted) { setRules(page.items); setTotal(page.total); }
    }).catch(reason => {
      if (controller.signal.aborted) return;
      onError(reason);
      setRuleError(reason instanceof Error ? reason.message : "Không tải được quy tắc liên quan.");
    }).finally(() => { if (!controller.signal.aborted) setLoading(false); });
    return () => controller.abort();
  }, [id, kind, skip, revision, onError]);
  return <Modal isOpen={medication !== null} onClose={onClose} title="Chi tiết thuốc" subtitle={detail ? `${detail.name} · ID ${detail.id}` : medication ? medication.name : undefined} icon={Pill} size="lg" footer={detail ? <button type="button" className="dashboard-action dashboard-action--primary" onClick={() => onEdit(detail)}><Pencil size={15} aria-hidden="true" /> Sửa thuốc</button> : undefined}>
    {error ? <StateBlock compact tone="error" title={error} action={<button type="button" onClick={() => setRevision(value => value + 1)}>Thử lại</button>} /> : !detail ? <StateBlock compact tone="loading" title="Đang tải chi tiết…" /> : <dl className="live-details">
      <dt>ID</dt><dd>{detail.id}</dd><dt>Tên</dt><dd>{detail.name}</dd><dt>Hoạt chất</dt><dd>{detail.raw_active_ingredient ?? "—"}</dd><dt>Hàm lượng</dt><dd>{detail.strength_text ?? "—"}</dd><dt>Dạng bào chế</dt><dd>{detail.dosage_form ?? "—"}</dd><dt>Nhà sản xuất</dt><dd>{detail.manufacturer_name ?? "—"}</dd><dt>Quốc gia</dt><dd>{detail.manufacturer_country ?? "—"}</dd><dt>Đóng gói</dt><dd>{detail.packaging_spec ?? "—"}</dd><dt>Nguồn</dt><dd>{detail.source ?? "—"}</dd><dt>Mã nguồn</dt><dd>{detail.source_ref ?? "—"}</dd>
    </dl>}
    <div className="modal-section-head"><h3>Quy tắc tương tác liên quan</h3><Select className="ui-select--compact" aria-label="Loại tương tác" value={kind} onChange={value => { setKind(value as RuleKind); setSkip(0); }} options={[{ value: "drug_drug", label: "Thuốc – thuốc" }, { value: "drug_food", label: "Thuốc – thực phẩm" }]} /></div>
    {loading ? <StateBlock compact tone="loading" title="Đang tải tương tác…" /> : ruleError ? <StateBlock compact tone="error" title={ruleError} action={<button type="button" onClick={() => setRevision(value => value + 1)}>Thử lại</button>} /> : <>
      {rules.length === 0 ? <StateBlock compact tone="empty" title="Chưa có quy tắc liên quan trong danh mục." description="Đây không phải kết luận an toàn khi phối hợp thuốc." /> : <ul className="modal-rule-list">{rules.map(rule => <li key={ruleKey(rule)}><div className="modal-rule-list__head"><strong>{ruleNames(rule).join(" ↔ ")}</strong><span className="catalog-chip" data-level={rule.severity_level}>Mức {rule.severity_level}</span></div><p>{rule.kind === "drug_drug" ? rule.description : rule.reason}</p></li>)}</ul>}
      <nav className="live-pagination" aria-label="Phân trang">
        <button type="button" disabled={skip === 0} onClick={() => setSkip(Math.max(0, skip - 20))}>Trang trước</button>
        <span aria-live="polite">{total === 0 ? "0 bản ghi" : `${skip + 1}–${Math.min(skip + 20, total)} / ${total}`}</span>
        <button type="button" disabled={skip + 20 >= total} onClick={() => setSkip(skip + 20)}>Trang sau</button>
      </nav>
    </>}
  </Modal>;
}
