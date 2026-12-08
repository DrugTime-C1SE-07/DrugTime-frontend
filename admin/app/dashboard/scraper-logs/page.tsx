import { ChevronLeft, ChevronRight, History, ListFilter, TriangleAlert } from "lucide-react";
import Link from "next/link";

import { ApiError } from "../../../lib/api/client";
import { fetchSyncRuns, SYNC_SOURCES, SYNC_STATUSES, syncTime, type SyncPage } from "../../../lib/api/catalog-sync";
import { syncQuery } from "../../../lib/dashboard/metrics";
import styles from "./sync-logs.module.css";
import { Select } from "../../../components/ui/Select";

export const dynamic = "force-dynamic";

const route = "/dashboard/scraper-logs";
const numberFormat = new Intl.NumberFormat("vi-VN");

type Props = { searchParams: Record<string, string | string[] | undefined> };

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
                          <span className={styles.badge} data-status={run.status}>{SYNC_STATUSES[run.status]}</span>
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
