"use client";

import { RotateCcw } from "lucide-react";
import { useRouter } from "next/navigation";
import { useState, useTransition } from "react";

import styles from "../../app/dashboard/removed-medications/removed.module.css";
import { BrowserApiError } from "../../lib/api/browser-client";
import { canRestore, REMOVAL_REASONS, restoreMedication } from "../../lib/api/medications";
import type { RemovedMedication } from "../../lib/types/medication";

const numberFormat = new Intl.NumberFormat("vi-VN");

function removedAt(value: string | null): string {
  return value ? new Date(value).toLocaleString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh" }) : "—";
}

function restoreError(error: unknown): string {
  if (error instanceof BrowserApiError && error.status === 409) {
    return "Thuốc đã bị nguồn rút số đăng ký nên không khôi phục được.";
  }
  return error instanceof Error ? error.message : "Không khôi phục được thuốc. Hãy thử lại.";
}

/** Bảng thuốc bị gỡ; nút khôi phục ẩn với thuốc bị rút số đăng ký. */
export default function RemovedMedicationTable({ items }: { items: RemovedMedication[] }) {
  const router = useRouter();
  const [busyId, setBusyId] = useState<number | null>(null);
  const [notice, setNotice] = useState<{ ok: boolean; text: string } | null>(null);
  const [, startTransition] = useTransition();

  async function restore(medication: RemovedMedication) {
    setBusyId(medication.id);
    setNotice(null);
    try {
      await restoreMedication(medication.id);
      setNotice({ ok: true, text: `Đã khôi phục "${medication.name}" vào danh mục.` });
      startTransition(() => router.refresh());
    } catch (error) {
      setNotice({ ok: false, text: restoreError(error) });
    } finally {
      setBusyId(null);
    }
  }

  return (
    <>
      {notice && (
        <p className={styles.notice} data-ok={notice.ok} role={notice.ok ? "status" : "alert"}>{notice.text}</p>
      )}
      <div className={styles.tableWrap} role="region" aria-label="Bảng thuốc bị gỡ" tabIndex={0}>
        <table className={styles.table}>
          <thead>
            <tr>
              <th scope="col">Thuốc</th>
              <th scope="col">Lý do</th>
              <th scope="col">Thời điểm gỡ</th>
              <th scope="col" className={styles.number}>Người bệnh đang dùng</th>
              <th scope="col">Thao tác</th>
            </tr>
          </thead>
          <tbody>
            {items.map((medication) => (
              <tr key={medication.id}>
                <th scope="row">
                  {medication.name}
                  {medication.raw_active_ingredient && (
                    <div className={styles.muted}>{medication.raw_active_ingredient}</div>
                  )}
                </th>
                <td>
                  <span className={styles.reason} data-reason={medication.catalog_status}>
                    {REMOVAL_REASONS[medication.catalog_status] ?? medication.catalog_status}
                  </span>
                </td>
                <td>{removedAt(medication.catalog_removed_at)}</td>
                <td className={styles.number}>{numberFormat.format(medication.active_patient_count)}</td>
                <td>
                  {canRestore(medication) ? (
                    <button
                      type="button"
                      className="dashboard-action dashboard-action--secondary"
                      onClick={() => restore(medication)}
                      disabled={busyId !== null}
                      aria-busy={busyId === medication.id}
                    >
                      <RotateCcw size={15} aria-hidden="true" />
                      {busyId === medication.id ? "Đang khôi phục…" : "Khôi phục"}
                    </button>
                  ) : (
                    <span className={styles.muted}>Không khôi phục được</span>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </>
  );
}
