import Link from "next/link";

import { SYNC_SOURCES, SYNC_STATUSES, syncTime, type SyncRun } from "../../lib/api/catalog-sync";
import { summarizeOutcomes, syncSeries } from "../../lib/dashboard/metrics";
import { StateBlock } from "../ui/StateBlock";
import SyncOutcomeDonut from "./SyncOutcomeDonut";
import SyncRunsChart from "./SyncRunsChart";

type Props = { runs: SyncRun[] | null; limit: number };

export default function SyncStatusPanel({ runs, limit }: Props) {
  return (
    <section className="dashboard-panel dashboard-sync" aria-labelledby="recent-sync">
      <header className="dashboard-panel__header">
        <div>
          <h2 id="recent-sync">Đồng bộ gần đây</h2>
          <p>Tối đa {limit} lần chạy mới nhất của danh mục thuốc</p>
        </div>
        <Link className="dashboard-panel__link" href="/dashboard/scraper-logs">Xem tất cả</Link>
      </header>
      {runs === null ? (
        <StateBlock tone="error" title="Không tải được lịch sử đồng bộ." description="Hãy thử tải lại trang." />
      ) : runs.length === 0 ? (
        <StateBlock tone="empty" title="Chưa có lần chạy đồng bộ." description="Chạy đồng bộ từ thanh trên cùng để bắt đầu." />
      ) : (
        <>
          <div className="dashboard-sync__visuals">
            <SyncRunsChart series={syncSeries(runs)} />
            <SyncOutcomeDonut outcomes={summarizeOutcomes(runs)} />
          </div>
          <div className="live-table-wrap">
            <table className="live-table">
              <caption>Tối đa {limit} lần chạy gần đây</caption>
              <thead><tr>
                <th scope="col">Nguồn</th><th scope="col">Bắt đầu</th>
                <th scope="col">Trạng thái</th><th scope="col" className="live-table__num">Bản ghi lỗi</th>
              </tr></thead>
              <tbody>{runs.map((run) => <tr key={run.id}>
                <td>{SYNC_SOURCES[run.source] ?? run.source}</td>
                <td className="mono">{syncTime(run.started_at)}</td>
                <td><span className="status-badge" data-status={run.status}>{SYNC_STATUSES[run.status] ?? run.status}</span></td>
                <td className={`live-table__num mono${run.records_failed > 0 ? " is-danger" : ""}`}>{run.records_failed.toLocaleString("vi-VN")}</td>
              </tr>)}</tbody>
            </table>
          </div>
        </>
      )}
    </section>
  );
}
