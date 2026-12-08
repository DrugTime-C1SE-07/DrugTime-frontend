import type { SyncOutcomes } from "../../lib/dashboard/metrics";

const RADIUS = 52;
const CIRCUMFERENCE = 2 * Math.PI * RADIUS;

const SEGMENTS = [
  { key: "success", label: "Thành công", className: "sync-donut__seg--success" },
  { key: "running", label: "Đang chạy", className: "sync-donut__seg--running" },
  { key: "failed", label: "Thất bại", className: "sync-donut__seg--failed" },
  { key: "other", label: "Khác", className: "sync-donut__seg--other" },
] as const;

/** Tỷ lệ kết quả các lần chạy đã tải. Chú giải có số và chữ nên không phụ thuộc màu. */
export default function SyncOutcomeDonut({ outcomes }: { outcomes: SyncOutcomes }) {
  const { total } = outcomes;
  const rate = total === 0 ? 0 : Math.round((outcomes.success / total) * 100);
  const visible = SEGMENTS.filter((segment) => segment.key !== "other" || outcomes.other > 0);
  let offset = 0;

  return (
    <figure className="sync-donut">
      <div className="sync-donut__ring">
        <svg viewBox="0 0 128 128" aria-hidden="true">
          <circle className="sync-donut__track" cx="64" cy="64" r={RADIUS} />
          {total > 0
            ? visible.map((segment, index) => {
                const value = outcomes[segment.key];
                if (value === 0) return null;
                const length = (value / total) * CIRCUMFERENCE;
                const gap = visible.length > 1 && value < total ? Math.min(3, length / 3) : 0;
                const dash = `${Math.max(0, length - gap)} ${CIRCUMFERENCE}`;
                const element = (
                  <circle
                    key={segment.key}
                    className={`sync-donut__seg ${segment.className}`}
                    cx="64"
                    cy="64"
                    r={RADIUS}
                    strokeDasharray={dash}
                    strokeDashoffset={-offset}
                    style={{ animationDelay: `${index * 90}ms` }}
                  />
                );
                offset += length;
                return element;
              })
            : null}
        </svg>
        <div className="sync-donut__center">
          <strong className="mono">{total === 0 ? "—" : `${rate}%`}</strong>
          <span>thành công</span>
        </div>
      </div>
      <figcaption>
        <ul className="sync-donut__legend">
          {visible.map((segment) => (
            <li key={segment.key}>
              <span className={`sync-donut__dot ${segment.className}`} aria-hidden="true" />
              <span>{segment.label}</span>
              <strong className="mono">{outcomes[segment.key].toLocaleString("vi-VN")}</strong>
            </li>
          ))}
        </ul>
        <p className="sync-donut__note">Trên {total.toLocaleString("vi-VN")} lần chạy đã tải</p>
      </figcaption>
    </figure>
  );
}
