"use client";

import { useRef, useState } from "react";
import type { Interaction } from "../../lib/types/interaction";
import { ruleKey, ruleNames } from "../../lib/api/interactions";
import { Modal } from "../ui/Modal";

export default function InteractionTable({ items, disabled, onSelect, onDelete }: { items: Interaction[]; disabled?: boolean; onSelect: (rule: Interaction) => void; onDelete: (rule: Interaction) => Promise<void> }) {
  const [target, setTarget] = useState<Interaction | null>(null);
  const [error, setError] = useState(""); const [saving, setSaving] = useState(false); const busy = useRef(false);
  const close = () => { if (!busy.current) { setTarget(null); setError(""); } };
  const remove = async () => {
    if (!target || busy.current) return;
    busy.current = true; setSaving(true); setError("");
    try { await onDelete(target); setTarget(null); }
    catch (reason) { setError(reason instanceof Error ? reason.message : "Không thể xóa quy tắc."); }
    finally { busy.current = false; setSaving(false); }
  };
  return <>
    <div className="catalog-table-wrap" role="region" aria-label="Bảng quy tắc tương tác" tabIndex={0}>
      <table className="live-table catalog-table catalog-table--interactions" aria-label="Quy tắc tương tác">
        <colgroup><col /><col /><col /><col /><col /><col /></colgroup>
        <thead><tr><th scope="col">ID</th><th scope="col">Hoạt chất / đối tượng</th><th scope="col">Mức độ</th><th scope="col">Nội dung</th><th scope="col">Phiên bản</th><th scope="col">Thao tác</th></tr></thead>
        <tbody>
          {items.map(rule => (
            <tr key={ruleKey(rule)}>
              <td className="catalog-table__number">{rule.id}</td>
              <th scope="row" className="catalog-table__name">{ruleNames(rule).join(" ↔ ")}</th>
              <td><span className="catalog-chip" data-level={rule.severity_level}>Mức {rule.severity_level}</span></td>
              <td className="catalog-table__description">
                <span className="catalog-table__preview">{rule.kind === "drug_drug" ? rule.description : rule.reason}</span>
              </td>
              <td className="catalog-table__number">{rule.version}</td>
              <td>
                <div className="catalog-row-actions">
                  <button type="button" onClick={() => onSelect(rule)} disabled={disabled}>Chi tiết / sửa</button>
                  <button className="catalog-row-actions__danger" type="button" onClick={() => { setTarget(rule); setError(""); }} disabled={disabled}>Xóa</button>
                </div>
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
    <Modal isOpen={target !== null} onClose={close} title="Xóa mềm quy tắc" footer={<><button type="button" onClick={close} disabled={saving}>Hủy</button><button type="button" onClick={remove} disabled={saving}>{saving ? "Đang xóa…" : "Xác nhận xóa"}</button></>}>
    <p>{target && ruleNames(target).join(" ↔ ")} — phiên bản {target?.version}.</p>{error && <p role="alert" className="live-error">{error} Đóng cửa sổ và tải lại danh sách nếu phiên bản đã thay đổi.</p>}
  </Modal></>;
}
