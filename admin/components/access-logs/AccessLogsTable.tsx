"use client";

import React from "react";
import {
  AlertTriangle,
  ChevronLeft,
  ChevronRight,
  ChevronsLeft,
  ChevronsRight,
  RefreshCw,
  ShieldAlert,
  ShieldCheck,
} from "lucide-react";

import {
  ACCESS_LOG_REASON_LABELS,
  ACCESS_LOG_RESULT_LABELS,
  ACCESS_LOG_ROLE_LABELS,
  ACCESS_LOG_SCOPE_LABELS,
  formatAccessTimestamp,
  type AccessLogEntry,
} from "../../lib/api/access-logs";

interface AccessLogsTableProps {
  items: AccessLogEntry[];
  total: number;
  skip: number;
  limit: number;
  loading: boolean;
  errorStatus: number | null;
  errorMessage: string | null;
  onPageChange: (nextSkip: number) => void;
  onLimitChange: (nextLimit: number) => void;
  onRetry: () => void;
  onResetFilters: () => void;
}

function getPageNumbers(currentPage: number, totalPages: number): (number | string)[] {
  const pages: (number | string)[] = [];
  if (totalPages <= 7) {
    for (let i = 1; i <= totalPages; i++) pages.push(i);
    return pages;
  }
  pages.push(1);
  if (currentPage > 3) pages.push("...");
  const start = Math.max(2, currentPage - 1);
  const end = Math.min(totalPages - 1, currentPage + 1);
  for (let i = start; i <= end; i++) pages.push(i);
  if (currentPage < totalPages - 2) pages.push("...");
  pages.push(totalPages);
  return pages;
}

export default function AccessLogsTable({
  items,
  total,
  skip,
  limit,
  loading,
  errorStatus,
  errorMessage,
  onPageChange,
  onLimitChange,
  onRetry,
  onResetFilters,
}: AccessLogsTableProps) {
  const totalPages = Math.max(1, Math.ceil(total / limit));
  const currentPage = Math.min(totalPages, Math.floor(skip / limit) + 1);
  const startIndex = total === 0 ? 0 : skip + 1;
  const endIndex = Math.min(skip + items.length, total);

  if (errorMessage) {
    const authError = errorStatus === 401 || errorStatus === 403;
    return (
      <section className="access-logs-error-banner" role="alert" aria-live="polite">
        <div className="access-logs-error-banner__icon" aria-hidden="true">
          <AlertTriangle size={22} strokeWidth={2} />
        </div>
        <div className="access-logs-error-banner__content">
          <h2>{authError ? "Không thể xác thực quyền xem nhật ký" : "Không tải được nhật ký truy cập"}</h2>
          <p>{errorMessage}</p>
        </div>
        <div className="access-logs-error-banner__actions">
          {authError ? (
            <a className="dashboard-action dashboard-action--primary" href="/auth/login">
              Đăng nhập lại
            </a>
          ) : (
            <button
              type="button"
              className="dashboard-action dashboard-action--secondary"
              onClick={onRetry}
            >
              <RefreshCw size={15} strokeWidth={2} aria-hidden="true" />
              <span>Thử lại</span>
            </button>
          )}
        </div>
      </section>
    );
  }

  return (
    <section className="interaction-frame3-card" aria-label="Bảng nhật ký truy cập dữ liệu sức khỏe">
      <div className="interaction-frame3-table-scroll">
        <table className="interaction-frame3-table access-logs-table">
          <thead>
            <tr>
              <th scope="col" style={{ width: "18%" }}>
                Thời gian (UTC+7)
              </th>
              <th scope="col" style={{ width: "22%" }}>
                Người thực hiện
              </th>
              <th scope="col" style={{ width: "22%" }}>
                Người bệnh
              </th>
              <th scope="col" style={{ width: "16%" }}>
                Phạm vi dữ liệu
              </th>
              <th scope="col" style={{ width: "22%" }}>
                Kết quả &amp; Lý do
              </th>
            </tr>
          </thead>
          <tbody>
            {loading && items.length === 0 ? (
              <tr>
                <td colSpan={5}>
                  <div className="interaction-frame3-empty-state">
                    <p>Đang tải dữ liệu nhật ký truy cập...</p>
                  </div>
                </td>
              </tr>
            ) : items.length === 0 ? (
              <tr>
                <td colSpan={5}>
                  <div className="interaction-frame3-empty-state">
                    <ShieldCheck size={28} strokeWidth={2} aria-hidden="true" />
                    <div>
                      <h3>Không có bản ghi truy cập phù hợp</h3>
                      <p>Thử điều chỉnh bộ lọc hoặc khoảng thời gian để xem thêm lịch sử PDPL.</p>
                    </div>
                    <button
                      type="button"
                      className="dashboard-action dashboard-action--secondary"
                      onClick={onResetFilters}
                    >
                      Xem tất cả nhật ký
                    </button>
                  </div>
                </td>
              </tr>
            ) : (
              items.map((entry) => {
                const isAllowed = entry.result === "allowed";
                const roleLabel = ACCESS_LOG_ROLE_LABELS[entry.actor_role] ?? entry.actor_role;
                const scopeLabel = ACCESS_LOG_SCOPE_LABELS[entry.data_scope] ?? entry.data_scope;
                const resultLabel = ACCESS_LOG_RESULT_LABELS[entry.result] ?? entry.result;
                const reasonLabel = entry.rejection_reason
                  ? (ACCESS_LOG_REASON_LABELS[entry.rejection_reason] ?? entry.rejection_reason)
                  : null;

                return (
                  <tr key={entry.id} style={loading ? { opacity: 0.6 } : undefined}>
                    <td>
                      <div className="access-logs-cell-primary">
                        {formatAccessTimestamp(entry.accessed_at)}
                      </div>
                      <div className="access-logs-uuid">#{entry.id}</div>
                    </td>

                    <td>
                      <div className="access-logs-actor-row">
                        <span className="access-logs-cell-primary">
                          {entry.actor_name ?? "Tài khoản đã xóa"}
                        </span>
                        <span className="access-logs-badge access-logs-badge--role">
                          {roleLabel}
                        </span>
                      </div>
                      <div className="access-logs-uuid" title={entry.actor_user_id}>
                        {entry.actor_user_id}
                      </div>
                    </td>

                    <td>
                      <div className="access-logs-cell-primary">
                        {entry.patient_name ?? "Tài khoản đã xóa"}
                      </div>
                      <div className="access-logs-uuid" title={entry.patient_user_id}>
                        {entry.patient_user_id}
                      </div>
                    </td>

                    <td>
                      <span className="access-logs-scope-text">{scopeLabel}</span>
                    </td>

                    <td>
                      <div className="access-logs-result-col">
                        <span
                          className={`access-logs-badge ${
                            isAllowed
                              ? "access-logs-badge--allowed"
                              : "access-logs-badge--denied"
                          }`}
                        >
                          {isAllowed ? (
                            <ShieldCheck size={13} strokeWidth={2.2} aria-hidden="true" />
                          ) : (
                            <ShieldAlert size={13} strokeWidth={2.2} aria-hidden="true" />
                          )}
                          <span>{resultLabel}</span>
                        </span>
                        {reasonLabel ? (
                          <span className="access-logs-reason-text">{reasonLabel}</span>
                        ) : (
                          <span className="access-logs-uuid">—</span>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })
            )}
          </tbody>
        </table>
      </div>

      <div className="medication-pagination" aria-label="Phân trang nhật ký truy cập">
        <div className="medication-pagination__info">
          <span>
            Hiển thị <strong>{startIndex}</strong>–<strong>{endIndex}</strong> trên tổng{" "}
            <strong>{total.toLocaleString("vi-VN")}</strong> bản ghi
          </span>
          <span className="medication-pagination__divider" aria-hidden="true" />
          <label className="medication-pagination__rows-select">
            <span>Số dòng:</span>
            <select
              value={limit}
              onChange={(e) => onLimitChange(Number(e.target.value))}
              aria-label="Số bản ghi mỗi trang"
            >
              {[10, 20, 50, 100].map((size) => (
                <option key={size} value={size}>
                  {size}
                </option>
              ))}
            </select>
          </label>
        </div>

        <div className="medication-pages">
          <button
            type="button"
            onClick={() => onPageChange(0)}
            disabled={loading || currentPage <= 1}
            aria-label="Trang đầu"
          >
            <ChevronsLeft size={16} strokeWidth={2} />
          </button>
          <button
            type="button"
            onClick={() => onPageChange(Math.max(0, skip - limit))}
            disabled={loading || currentPage <= 1}
            aria-label="Trang trước"
          >
            <ChevronLeft size={16} strokeWidth={2} />
          </button>

          {getPageNumbers(currentPage, totalPages).map((pageItem, idx) =>
            typeof pageItem === "string" ? (
              <span key={`ellipsis-${idx}`} className="access-logs-ellipsis">
                ...
              </span>
            ) : (
              <button
                key={pageItem}
                type="button"
                className={pageItem === currentPage ? "is-active" : undefined}
                disabled={loading}
                onClick={() => onPageChange((pageItem - 1) * limit)}
                aria-current={pageItem === currentPage ? "page" : undefined}
              >
                {pageItem}
              </button>
            ),
          )}

          <button
            type="button"
            onClick={() => onPageChange(skip + limit)}
            disabled={loading || currentPage >= totalPages}
            aria-label="Trang sau"
          >
            <ChevronRight size={16} strokeWidth={2} />
          </button>
          <button
            type="button"
            onClick={() => onPageChange((totalPages - 1) * limit)}
            disabled={loading || currentPage >= totalPages}
            aria-label="Trang cuối"
          >
            <ChevronsRight size={16} strokeWidth={2} />
          </button>
        </div>
      </div>
    </section>
  );
}
