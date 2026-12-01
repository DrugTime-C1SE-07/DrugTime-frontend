"use client";

import React, { useCallback, useEffect, useRef, useState } from "react";
import { RefreshCw } from "lucide-react";

import AccessLogsFilters from "../../../components/access-logs/AccessLogsFilters";
import AccessLogsTable from "../../../components/access-logs/AccessLogsTable";
import {
  AccessLogsFetchError,
  DEFAULT_ACCESS_LOG_FILTERS,
  fetchAccessLogs,
  type AccessLogEntry,
  type AccessLogFilterState,
  validateAccessLogsFilters,
} from "../../../lib/api/access-logs";

function errorCopy(status: number, code: string | null): string {
  if (status === 401 || code === "session_expired") {
    return "Phiên đăng nhập quản trị đã hết hạn. Vui lòng đăng nhập lại để tiếp tục tra cứu.";
  }
  if (status === 403 || code === "admin_required") {
    return "Chỉ tài khoản Quản trị viên mới có quyền truy cập nhật ký kiểm toán PDPL.";
  }
  if (status === 422 || code === "invalid_input") {
    return "Tham số lọc hoặc khoảng thời gian không hợp lệ. Vui lòng kiểm tra lại.";
  }
  return "Dịch vụ nhật ký truy cập tạm thời không khả dụng. Vui lòng thử lại sau.";
}

export default function AccessLogsPage() {
  const [draftFilters, setDraftFilters] = useState<AccessLogFilterState>(
    DEFAULT_ACCESS_LOG_FILTERS,
  );
  const [appliedFilters, setAppliedFilters] = useState<AccessLogFilterState>(
    DEFAULT_ACCESS_LOG_FILTERS,
  );
  const [validationError, setValidationError] = useState<string | null>(null);

  const [skip, setSkip] = useState(0);
  const [limit, setLimit] = useState(20);
  const [reloadTick, setReloadTick] = useState(0);

  const [items, setItems] = useState<AccessLogEntry[]>([]);
  const [total, setTotal] = useState(0);
  const [loading, setLoading] = useState(true);
  const [errorStatus, setErrorStatus] = useState<number | null>(null);
  const [errorMessage, setErrorMessage] = useState<string | null>(null);

  const requestSeqRef = useRef(0);

  const loadLogs = useCallback(async () => {
    const seq = ++requestSeqRef.current;
    setLoading(true);
    setErrorStatus(null);
    setErrorMessage(null);

    try {
      const data = await fetchAccessLogs({ ...appliedFilters, skip, limit });
      if (seq !== requestSeqRef.current) return;
      setItems(data.items);
      setTotal(data.total);
    } catch (error) {
      if (seq !== requestSeqRef.current) return;
      if (error instanceof AccessLogsFetchError) {
        setErrorStatus(error.status);
        setErrorMessage(errorCopy(error.status, error.code));
      } else {
        setErrorStatus(503);
        setErrorMessage(errorCopy(503, "unavailable"));
      }
      setItems([]);
    } finally {
      if (seq === requestSeqRef.current) {
        setLoading(false);
      }
    }
  }, [appliedFilters, skip, limit]);

  useEffect(() => {
    void loadLogs();
  }, [loadLogs, reloadTick]);

  const handleApplyFilters = () => {
    const err = validateAccessLogsFilters(draftFilters);
    setValidationError(err);
    if (err) return;
    setSkip(0);
    setAppliedFilters(draftFilters);
    setReloadTick((n) => n + 1);
  };

  const handleResetFilters = () => {
    setValidationError(null);
    setDraftFilters(DEFAULT_ACCESS_LOG_FILTERS);
    setAppliedFilters(DEFAULT_ACCESS_LOG_FILTERS);
    setSkip(0);
    setReloadTick((n) => n + 1);
  };

  const handleLimitChange = (nextLimit: number) => {
    setLimit(nextLimit);
    setSkip(0);
  };

  return (
    <section className="access-logs-page" aria-label="Kiểm toán & Nhật ký truy cập PDPL">
      <header className="medications-header access-logs-header">
        <div>
          <h1>Kiểm toán &amp; Nhật ký truy cập</h1>
          <p>
            Bảng kiểm toán chỉ đọc theo PDPL (múi giờ Asia/Ho_Chi_Minh, UTC+7), sắp xếp bản ghi
            mới nhất lên đầu.
          </p>
        </div>

        <button
          type="button"
          className="dashboard-action dashboard-action--secondary"
          onClick={() => setReloadTick((n) => n + 1)}
          disabled={loading}
        >
          <RefreshCw size={15} strokeWidth={2} aria-hidden="true" />
          <span>Làm mới</span>
        </button>
      </header>

      <AccessLogsFilters
        filters={draftFilters}
        validationError={validationError}
        total={total}
        loading={loading}
        onChange={setDraftFilters}
        onApply={handleApplyFilters}
        onReset={handleResetFilters}
      />

      <AccessLogsTable
        items={items}
        total={total}
        skip={skip}
        limit={limit}
        loading={loading}
        errorStatus={errorStatus}
        errorMessage={errorMessage}
        onPageChange={setSkip}
        onLimitChange={handleLimitChange}
        onRetry={() => setReloadTick((n) => n + 1)}
        onResetFilters={handleResetFilters}
      />
    </section>
  );
}
