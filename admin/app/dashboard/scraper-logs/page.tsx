import Link from "next/link";

import { ApiError } from "../../../lib/api/client";
import { fetchSyncRuns, SYNC_SOURCES, SYNC_STATUSES, syncTime, type SyncPage } from "../../../lib/api/catalog-sync";
import { syncQuery } from "../../../lib/dashboard/metrics";

export const dynamic = "force-dynamic";

type Props = { searchParams: Record<string, string | string[] | undefined> };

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

  const pageHref = (nextOffset: number) => `/dashboard/scraper-logs?${syncQuery(source, status, nextOffset)}`;

  return (
    <section className="medications-page">
      <header className="medications-header"><div><h1>Nhật ký đồng bộ</h1></div></header>
      <form action="/dashboard/scraper-logs" method="get" className="live-filters">
        <label>Nguồn
          <select name="source" defaultValue={source}>
            <option value="">Tất cả nguồn</option>
            {Object.entries(SYNC_SOURCES).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
          </select>
        </label>
        <label>Trạng thái
          <select name="status" defaultValue={status}>
            <option value="">Tất cả trạng thái</option>
            {Object.entries(SYNC_STATUSES).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
          </select>
        </label>
        <button type="submit" className="dashboard-action dashboard-action--primary">Áp dụng bộ lọc</button>
      </form>

      {error && <p className="live-error" role="alert">{error} <a href={pageHref(offset)}>Thử tải lại</a></p>}
      {page && <>
        {page.items.length ? <div className="live-table-wrap">
          <table className="live-table">
            <caption>Các lần chạy đồng bộ</caption>
            <thead><tr>
              <th scope="col">Nguồn</th><th scope="col">Trạng thái</th>
              <th scope="col">Bắt đầu</th><th scope="col">Kết thúc</th>
              <th scope="col">Thêm mới</th><th scope="col">Cập nhật</th><th scope="col">Lỗi</th>
            </tr></thead>
            <tbody>{page.items.map((run) => <tr key={run.id}>
              <td>{SYNC_SOURCES[run.source]}</td><td>{SYNC_STATUSES[run.status]}</td>
              <td>{syncTime(run.started_at)}</td><td>{syncTime(run.finished_at)}</td>
              <td>{run.records_inserted}</td><td>{run.records_updated}</td><td>{run.records_failed}</td>
            </tr>)}</tbody>
          </table>
        </div> : <p>Không có lần chạy đồng bộ trong trang này.</p>}
        <nav className="live-pagination" aria-label="Phân trang nhật ký đồng bộ">
          {page.offset > 0 && <Link href={pageHref(Math.max(0, page.offset - page.limit))}>Trang trước</Link>}
          <span>{page.total.toLocaleString("vi-VN")} lần chạy</span>
          {page.offset + page.limit < page.total && <Link href={pageHref(page.offset + page.limit)}>Trang sau</Link>}
        </nav>
      </>}
    </section>
  );
}
