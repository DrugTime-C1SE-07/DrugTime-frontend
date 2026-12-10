import { Check, ChevronLeft, ChevronRight, History, ListFilter, TriangleAlert, X } from "lucide-react";
import Link from "next/link";
import { redirect } from "next/navigation";

import { ApiError } from "../../../lib/api/client";
import {
  approveSyncRun,
  fetchSyncRuns,
  pendingRemovals,
  rejectSyncRun,
  REVIEW_REASON_MAX,
  reviewReason,
  SYNC_SOURCES,
  SYNC_STATUSES,
  syncTime,
  type SyncPage,
  type SyncRun,
} from "../../../lib/api/catalog-sync";
import { syncQuery } from "../../../lib/dashboard/metrics";
import styles from "./sync-logs.module.css";
import { Select } from "../../../components/ui/Select";

export const dynamic = "force-dynamic";

const route = "/dashboard/scraper-logs";
const numberFormat = new Intl.NumberFormat("vi-VN");

type Props = { searchParams: Record<string, string | string[] | undefined> };

const REVIEW_NOTICES = {
  approved: { ok: true, text: "Đã duyệt. Thuốc trong danh sách định gỡ đã được gỡ khỏi danh mục." },
  rejected: { ok: true, text: "Đã từ chối. Không thuốc nào bị gỡ." },
  conflict: { ok: false, text: "Lượt đồng bộ này đã được xử lý (có thể bởi admin khác). Danh sách đã được tải lại." },
  not_found: { ok: false, text: "Không tìm thấy lượt đồng bộ. Hãy tải lại danh sách." },
  invalid: { ok: false, text: `Lý do từ chối phải từ 1 đến ${REVIEW_REASON_MAX} ký tự.` },
  forbidden: { ok: false, text: "Bạn không có quyền duyệt lượt đồng bộ." },
  error: { ok: false, text: "Chưa xác định được kết quả. Hãy tải lại danh sách để kiểm tra trước khi thử lại." },
} as const;
type ReviewOutcome = keyof typeof REVIEW_NOTICES;

function reviewOutcome(error: unknown): ReviewOutcome {
  if (!(error instanceof ApiError)) return "error";
  if (error.status === 409) return "conflict";
  if (error.status === 404) return "not_found";
  if (error.status === 422) return "invalid";
  if (error.status === 401 || error.status === 403) return "forbidden";
  return "error";
}

function runId(formData: FormData): number | null {
  const raw = formData.get("run_id");
  return typeof raw === "string" && /^[1-9]\d{0,9}$/.test(raw) ? Number(raw) : null;
}

// Server action: chạy trên server với phiên admin; Next kiểm Origin cho mọi action.
async function approveRun(formData: FormData) {
  "use server";
  const id = runId(formData);
  let outcome: ReviewOutcome = "approved";
  if (id === null) outcome = "not_found";
  else {
    try {
      await approveSyncRun(id);
    } catch (error) {
      outcome = reviewOutcome(error);
    }
  }
  redirect(`${route}?review=${outcome}`);
}

async function rejectRun(formData: FormData) {
  "use server";
  const id = runId(formData);
  const reason = reviewReason(formData.get("reason"));
  let outcome: ReviewOutcome = "rejected";
  if (id === null) outcome = "not_found";
  else if (reason === null) outcome = "invalid";
  else {
    try {
      await rejectSyncRun(id, reason);
    } catch (error) {
      outcome = reviewOutcome(error);
    }
  }
  redirect(`${route}?review=${outcome}`);
}

function ReviewControls({ run }: { run: SyncRun }) {
  if (run.status === "cho_duyet") {
    return (
      <div className={styles.review}>
        <span className={styles.reviewHint}>Định gỡ {pendingRemovals(run)} thuốc</span>
        <form action={approveRun}>
          <input type="hidden" name="run_id" value={run.id} />
          <button type="submit" className="dashboard-action dashboard-action--primary">
            <Check size={15} aria-hidden="true" /> Duyệt
          </button>
        </form>
        <details className={styles.reject}>
          <summary className="dashboard-action">
            <X size={15} aria-hidden="true" /> Từ chối
          </summary>
          <form action={rejectRun} className={styles.rejectForm}>
            <input type="hidden" name="run_id" value={run.id} />
            <label>
              Lý do từ chối
              <textarea name="reason" required minLength={1} maxLength={REVIEW_REASON_MAX} rows={3} />
            </label>
            <button type="submit" className="dashboard-action dashboard-action--danger">Xác nhận từ chối</button>
          </form>
        </details>
      </div>
    );
  }
  if (run.status === "bi_tu_choi" && run.review_note) {
    return <p className={styles.reviewHint}>Lý do: {run.review_note}</p>;
  }
  return null;
}

function SyncPagination({ page, href }: { page: SyncPage; href: (offset: number) => string }) {
  const totalPages = Math.ceil(page.total / page.limit);
  const currentPage = Math.min(Math.floor(page.offset / page.limit) + 1, totalPages);
  const lastPageOffset = (totalPages - 1) * page.limit;
  const previousOffset = Math.min(Math.max(0, page.offset - page.limit), lastPageOffset);
  const first = page.items.length ? numberFormat.format(page.offset + 1) : "0";
  const last = numberFormat.format(page.offset + page.items.length);

  return (
    <nav className={styles.pagination} aria-label="Phân trang nhật ký đồng bộ">
      <span>
        <strong>{page.items.length ? first + "–" + last : first}</strong>
        {" / "}{numberFormat.format(page.total)} lượt đồng bộ
      </span>
      <div className={styles.paginationControls}>
        {page.offset > 0 ? (
          <Link className={styles.pageButton} href={href(previousOffset)} aria-label="Trang trước">
            <ChevronLeft size={17} aria-hidden="true" />
          </Link>
        ) : (
          <button className={styles.pageButton} type="button" disabled aria-label="Trang trước">
            <ChevronLeft size={17} aria-hidden="true" />
          </button>
        )}
        <span className={styles.pageNumber}>Trang {currentPage} / {totalPages}</span>
        {page.offset + page.limit < page.total ? (
          <Link className={styles.pageButton} href={href(page.offset + page.limit)} aria-label="Trang sau">
            <ChevronRight size={17} aria-hidden="true" />
          </Link>
        ) : (
          <button className={styles.pageButton} type="button" disabled aria-label="Trang sau">
            <ChevronRight size={17} aria-hidden="true" />
          </button>
        )}
      </div>
    </nav>
  );
}

export default async function ScraperLogsPage({ searchParams }: Props) {
  const source = typeof searchParams.source === "string" && Object.hasOwn(SYNC_SOURCES, searchParams.source) ? searchParams.source : "";
  const status = typeof searchParams.status === "string" && Object.hasOwn(SYNC_STATUSES, searchParams.status) ? searchParams.status : "";
  const rawOffset = typeof searchParams.offset === "string" && /^\d+$/.test(searchParams.offset) ? Number(searchParams.offset) : 0;
  const offset = Number.isSafeInteger(rawOffset) && rawOffset <= 2_147_483_600 ? rawOffset : 0;
  let page: SyncPage | null = null;
  let error = "";

  try {
    page = await fetchSyncRuns(syncQuery(source, status, offset));
  } catch (reason) {
    error = reason instanceof ApiError && reason.status === 401 ? "Phiên đăng nhập đã hết hạn."
      : reason instanceof ApiError && reason.status === 403 ? "Bạn không có quyền xem nhật ký đồng bộ."
      : "Không tải được nhật ký đồng bộ.";
  }

  const pageHref = (nextOffset: number) => route + "?" + syncQuery(source, status, nextOffset);
  const review = typeof searchParams.review === "string" && Object.hasOwn(REVIEW_NOTICES, searchParams.review)
    ? REVIEW_NOTICES[searchParams.review as ReviewOutcome]
    : null;

  return (
    <section className={styles.page} aria-labelledby="sync-logs-title">
      <header className="medications-header">
        <div>
          <h1 id="sync-logs-title">Nhật ký đồng bộ</h1>
          <p>Mỗi lần cào và cập nhật danh mục thuốc, mới nhất ở trên cùng.</p>
        </div>
      </header>

      <div className={styles.panel}>
        <form action={route} method="get" className={"live-filters " + styles.filters}>
          <label>
            Nguồn
            <Select name="source" defaultValue={source} options={[{ value: "", label: "Tất cả nguồn" }, ...Object.entries(SYNC_SOURCES).map(([value, label]) => ({ value, label }))]} />
          </label>
          <label>
            Trạng thái
            <Select name="status" defaultValue={status} options={[{ value: "", label: "Tất cả trạng thái" }, ...Object.entries(SYNC_STATUSES).map(([value, label]) => ({ value, label }))]} />
          </label>
          <button type="submit" className="dashboard-action dashboard-action--primary">
            <ListFilter size={16} aria-hidden="true" /> Áp dụng bộ lọc
          </button>
        </form>

        {review && (
          <p className={styles.notice} data-ok={review.ok} role={review.ok ? "status" : "alert"}>{review.text}</p>
        )}

        {error && (
          <div className={styles.state} role="alert">
            <span className={styles.errorIcon}><TriangleAlert size={22} aria-hidden="true" /></span>
            <p>{error}</p>
            <a className="dashboard-action" href={pageHref(offset)}>Thử tải lại</a>
          </div>
        )}

        {page && (
          <>
            {page.items.length > 0 ? (
              <div className={styles.tableWrap} role="region" aria-label="Bảng nhật ký đồng bộ" tabIndex={0}>
                <table className={styles.table} aria-label="Các lần chạy đồng bộ">
                  <thead>
                    <tr>
                      <th scope="col">Nguồn</th>
                      <th scope="col">Trạng thái</th>
                      <th scope="col">Bắt đầu</th>
                      <th scope="col">Kết thúc</th>
                      <th scope="col" className={styles.number}>Thêm mới</th>
                      <th scope="col" className={styles.number}>Cập nhật</th>
                      <th scope="col" className={styles.number}>Lỗi</th>
                    </tr>
                  </thead>
                  <tbody>
                    {page.items.map((run) => (
                      <tr key={run.id}>
                        <th scope="row">{SYNC_SOURCES[run.source] ?? run.source}</th>
                        <td>
                          <span className={styles.badge} data-status={run.status}>{SYNC_STATUSES[run.status] ?? run.status}</span>
                          <ReviewControls run={run} />
                        </td>
                        <td className={styles.time}><time dateTime={run.started_at}>{syncTime(run.started_at)}</time></td>
                        <td className={styles.time}>
                          {run.finished_at ? <time dateTime={run.finished_at}>{syncTime(run.finished_at)}</time> : "—"}
                        </td>
                        <td className={styles.number}>{numberFormat.format(run.records_inserted)}</td>
                        <td className={styles.number}>{numberFormat.format(run.records_updated)}</td>
                        <td className={styles.number} data-has-errors={run.records_failed > 0}>
                          {numberFormat.format(run.records_failed)}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            ) : (
              <div className={styles.state}>
                <span className={styles.stateIcon}><History size={22} aria-hidden="true" /></span>
                <p>Không có lượt đồng bộ trong trang này.</p>
              </div>
            )}

            {page.total > 0 && <SyncPagination page={page} href={pageHref} />}
          </>
        )}
      </div>
    </section>
  );
}
