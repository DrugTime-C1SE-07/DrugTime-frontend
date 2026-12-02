import { SYNC_SOURCES, SYNC_STATUSES, syncTime, type SyncRun } from "../../lib/api/catalog-sync";

type Props = { runs: SyncRun[] | null; limit: number };

export default function SyncStatusPanel({ runs, limit }: Props) {
  return (
    <section className="dashboard-panel dashboard-sync" aria-labelledby="recent-sync">
      <h2 id="recent-sync">Đồng bộ gần đây</h2>
      {runs === null ? <p role="alert">Không tải được lịch sử đồng bộ. Hãy thử tải lại trang.</p>
        : runs.length === 0 ? <p>Chưa có lần chạy đồng bộ.</p>
        : <div className="live-table-wrap">
          <table className="live-table">
            <caption>Tối đa {limit} lần chạy gần đây</caption>
            <thead><tr>
              <th scope="col">Nguồn</th><th scope="col">Bắt đầu</th>
              <th scope="col">Trạng thái</th><th scope="col">Bản ghi lỗi</th>
            </tr></thead>
            <tbody>{runs.map((run) => <tr key={run.id}>
              <td>{SYNC_SOURCES[run.source]}</td><td>{syncTime(run.started_at)}</td>
              <td>{SYNC_STATUSES[run.status]}</td><td>{run.records_failed}</td>
            </tr>)}</tbody>
          </table>
        </div>}
    </section>
  );
}
