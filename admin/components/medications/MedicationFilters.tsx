"use client";

import { Search } from "lucide-react";

export default function MedicationFilters({ search, onChange }: { search: string; onChange: (value: string) => void }) {
  return <div className="live-filters catalog-filters">
    <label className="catalog-filters__search">
      Tìm theo tên thuốc
      <span className="catalog-search">
        <Search size={16} aria-hidden="true" />
        <input type="search" value={search} maxLength={100} onChange={event => onChange(event.target.value)} placeholder="Nhập tên thuốc" />
      </span>
    </label>
    <button className="dashboard-action dashboard-action--secondary" type="button" onClick={() => onChange("")} disabled={!search}>Xóa tìm kiếm</button>
  </div>;
}
