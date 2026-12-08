"use client";

import { RefreshCw, Search } from "lucide-react";
import type { InteractionFilterState, RuleKind } from "../../lib/types/interaction";
import { Select } from "../ui/Select";

const kindOptions = [{ value: "drug_drug", label: "Thuốc – thuốc" }, { value: "drug_food", label: "Thuốc – thực phẩm" }];
const severityOptions = [{ value: "", label: "Tất cả" }, ...[1, 2, 3, 4].map(level => ({ value: String(level), label: `Mức ${level}` }))];
const typeOptions = [{ value: "", label: "Tất cả" }, { value: "chong_chi_dinh", label: "Chống chỉ định" }, { value: "phu_thuoc_lieu", label: "Phụ thuộc liều" }];

type Props = {
  filters: InteractionFilterState;
  onChange: (value: InteractionFilterState) => void;
  onReload: () => void;
  reloadDisabled: boolean;
};

export default function InteractionFilters({ filters, onChange, onReload, reloadDisabled }: Props) {
  return <div className="live-filters catalog-filters">
    <label>Loại quy tắc<Select value={filters.kind} onChange={value => onChange({ ...filters, kind: value as RuleKind, interactionType: "" })} options={kindOptions} /></label>
    <label className="catalog-filters__search">
      Tìm kiếm
      <span className="catalog-search">
        <Search size={16} aria-hidden="true" />
        <input type="search" maxLength={100} value={filters.search} onChange={event => onChange({ ...filters, search: event.target.value })} placeholder="Nhập hoạt chất hoặc đối tượng" />
      </span>
    </label>
    <label>Mức độ<Select value={filters.severity} onChange={value => onChange({ ...filters, severity: value })} options={severityOptions} /></label>
    {filters.kind === "drug_drug" && <label>Phân loại<Select value={filters.interactionType} onChange={value => onChange({ ...filters, interactionType: value })} options={typeOptions} /></label>}
    <button className="dashboard-action dashboard-action--secondary catalog-filters__reload" type="button" onClick={onReload} disabled={reloadDisabled}>
      <RefreshCw size={15} aria-hidden="true" /> Tải lại danh sách
    </button>
  </div>;
}
