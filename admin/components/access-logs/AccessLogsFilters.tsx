"use client";

import React from "react";
import { RotateCcw, Search } from "lucide-react";
import { Select } from "../ui/Select";

import {
  ACCESS_LOG_RESULT_LABELS,
  ACCESS_LOG_ROLE_LABELS,
  ACCESS_LOG_SCOPE_LABELS,
  type AccessActorRole,
  type AccessDataScope,
  type AccessLogFilterState,
  type AccessResult,
} from "../../lib/api/access-logs";

interface AccessLogsFiltersProps {
  filters: AccessLogFilterState;
  validationError: string | null;
  total: number;
  loading: boolean;
  onChange: (next: AccessLogFilterState) => void;
  onApply: () => void;
  onReset: () => void;
}

const ROLE_OPTIONS = Object.entries(ACCESS_LOG_ROLE_LABELS) as [AccessActorRole, string][];
const SCOPE_OPTIONS = Object.entries(ACCESS_LOG_SCOPE_LABELS) as [AccessDataScope, string][];
const RESULT_OPTIONS = Object.entries(ACCESS_LOG_RESULT_LABELS) as [AccessResult, string][];

export default function AccessLogsFilters({
  filters,
  validationError,
  total,
  loading,
  onChange,
  onApply,
  onReset,
}: AccessLogsFiltersProps) {
  const hasActiveFilters =
    Boolean(filters.patientId.trim()) ||
    Boolean(filters.actorId.trim()) ||
    filters.actorRole !== "all" ||
    filters.dataScope !== "all" ||
    filters.result !== "all" ||
    Boolean(filters.fromDate) ||
    Boolean(filters.toDate);

  const handleSubmit = (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    onApply();
  };

  return (
    <section className="access-logs-filters-card" aria-label="Bộ lọc nhật ký truy cập PDPL">
      <form className="access-logs-filters-form" onSubmit={handleSubmit}>
        <div className="access-logs-filters-grid">
          <label className="access-logs-field">
            <span className="access-logs-field__label">UUID người bệnh</span>
            <input
              type="text"
              className="form-control"
              value={filters.patientId}
              onChange={(e) => onChange({ ...filters, patientId: e.target.value })}
              placeholder="Ví dụ: 550e8400-e29b-41d4-a716-446655440000"
              aria-label="UUID người bệnh"
            />
          </label>

          <label className="access-logs-field">
            <span className="access-logs-field__label">UUID người thực hiện</span>
            <input
              type="text"
              className="form-control"
              value={filters.actorId}
              onChange={(e) => onChange({ ...filters, actorId: e.target.value })}
              placeholder="Lọc theo actor_id (UUID)"
              aria-label="UUID người thực hiện"
            />
          </label>

          <label className="access-logs-field">
            <span className="access-logs-field__label">Vai trò</span>
            <Select
              value={filters.actorRole}
              onChange={(value) => onChange({ ...filters, actorRole: value as AccessActorRole | "all" })}
              aria-label="Vai trò truy cập"
              options={[{ value: "all", label: "Tất cả vai trò" }, ...ROLE_OPTIONS.map(([value, label]) => ({ value, label }))]}
            />
          </label>

          <label className="access-logs-field">
            <span className="access-logs-field__label">Phạm vi dữ liệu</span>
            <Select
              value={filters.dataScope}
              onChange={(value) => onChange({ ...filters, dataScope: value as AccessDataScope | "all" })}
              aria-label="Phạm vi dữ liệu"
              options={[{ value: "all", label: "Tất cả phạm vi" }, ...SCOPE_OPTIONS.map(([value, label]) => ({ value, label }))]}
            />
          </label>

          <label className="access-logs-field">
            <span className="access-logs-field__label">Kết quả</span>
            <Select
              value={filters.result}
              onChange={(value) => onChange({ ...filters, result: value as AccessResult | "all" })}
              aria-label="Kết quả kiểm quyền"
              options={[{ value: "all", label: "Tất cả kết quả" }, ...RESULT_OPTIONS.map(([value, label]) => ({ value, label }))]}
            />
          </label>

          <label className="access-logs-field">
            <span className="access-logs-field__label">Từ ngày (UTC+7)</span>
            <input
              type="date"
              className="form-control"
              value={filters.fromDate}
              onChange={(e) => onChange({ ...filters, fromDate: e.target.value })}
              aria-label="Từ ngày"
            />
          </label>

          <label className="access-logs-field">
            <span className="access-logs-field__label">Đến ngày (UTC+7)</span>
            <input
              type="date"
              className="form-control"
              value={filters.toDate}
              onChange={(e) => onChange({ ...filters, toDate: e.target.value })}
              aria-label="Đến ngày"
            />
          </label>
        </div>

        <div className="access-logs-filters-footer">
          <div className="access-logs-filters-meta">
            {validationError ? (
              <p className="access-logs-validation-error" role="alert">
                {validationError}
              </p>
            ) : (
              <span className="access-logs-filters-count">
                Tổng <strong>{total.toLocaleString("vi-VN")}</strong> bản ghi khớp bộ lọc
              </span>
            )}
          </div>

          <div className="access-logs-filters-actions">
            {hasActiveFilters ? (
              <button
                type="button"
                className="filter-reset-btn"
                onClick={onReset}
                disabled={loading}
              >
                <RotateCcw size={15} strokeWidth={2} aria-hidden="true" />
                <span>Đặt lại</span>
              </button>
            ) : null}

            <button
              type="submit"
              className="dashboard-action dashboard-action--primary"
              disabled={loading}
            >
              <Search size={15} strokeWidth={2} aria-hidden="true" />
              <span>Áp dụng bộ lọc</span>
            </button>
          </div>
        </div>
      </form>
    </section>
  );
}
