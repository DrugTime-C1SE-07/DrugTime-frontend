"use client";

import { RefreshCw, Search } from "lucide-react";
import type { InteractionFilterState, RuleKind } from "../../lib/types/interaction";

type Props = {
  filters: InteractionFilterState;
  onChange: (value: InteractionFilterState) => void;
  onReload: () => void;
  reloadDisabled: boolean;
};

export default function InteractionFilters({ filters, onChange, onReload, reloadDisabled }: Props) {
  return <div className="live-filters catalog-filters">
    <label>Loại quy tắc<select value={filters.kind} onChange={event => onChange({ ...filters, kind: event.target.value as RuleKind, interactionType: "" })}><option value="drug_drug">Thuốc – thuốc</option><option value="drug_food">Thuốc – thực phẩm</option></select></label>
    <label className="catalog-filters__search">
      Tìm kiếm
      <span className="catalog-search">
        <Search size={16} aria-hidden="true" />
        <input type="search" maxLength={100} value={filters.search} onChange={event => onChange({ ...filters, search: event.target.value })} placeholder="Nhập hoạt chất hoặc đối tượng" />
      </span>
    </label>
    <label>Mức độ<select value={filters.severity} onChange={event => onChange({ ...filters, severity: event.target.value })}><option value="">Tất cả</option>{[1, 2, 3, 4].map(level => <option key={level} value={level}>Mức {level}</option>)}</select></label>
    {filters.kind === "drug_drug" && <label>Phân loại<select value={filters.interactionType} onChange={event => onChange({ ...filters, interactionType: event.target.value })}><option value="">Tất cả</option><option value="chong_chi_dinh">Chống chỉ định</option><option value="phu_thuoc_lieu">Phụ thuộc liều</option></select></label>}
    <button className="dashboard-action dashboard-action--secondary catalog-filters__reload" type="button" onClick={onReload} disabled={reloadDisabled}>
      <RefreshCw size={15} aria-hidden="true" /> Tải lại danh sách
    </button>
  </div>;
}
