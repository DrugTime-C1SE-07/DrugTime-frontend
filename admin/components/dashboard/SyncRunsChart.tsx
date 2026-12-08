"use client";

import { useId, useState } from "react";

import { areaPath, layoutPoints, monotonePath, niceTicks, scaleLinear } from "../../lib/chart/geometry";
import type { SyncSeriesPoint } from "../../lib/dashboard/metrics";

const BOX = { width: 640, height: 220, padding: { top: 16, right: 16, bottom: 30, left: 44 } };

const dayLabel = (value: string) =>
  new Date(value).toLocaleDateString("vi-VN", { timeZone: "Asia/Ho_Chi_Minh", day: "2-digit", month: "2-digit" });
const timeLabel = (value: string) =>
  new Date(value).toLocaleString("vi-VN", {
    timeZone: "Asia/Ho_Chi_Minh",
    hour: "2-digit",
    minute: "2-digit",
    day: "2-digit",
    month: "2-digit",
  });
const format = (value: number) => value.toLocaleString("vi-VN");

/**
 * Biểu đồ các lần chạy đã tải sẵn trên trang (không gọi thêm API): đường = bản ghi thêm/cập nhật,
 * cột đỏ = bản ghi lỗi. Số liệu đầy đủ nằm ở bảng ngay dưới, nên biểu đồ chỉ mang một nhãn tóm tắt.
 */
export default function SyncRunsChart({ series }: { series: SyncSeriesPoint[] }) {
  const gradientId = useId();
  const [active, setActive] = useState<number | null>(null);
  if (series.length === 0) return null;

  const { width, height, padding } = BOX;
  const max = Math.max(...series.map((point) => Math.max(point.changed, point.failed)), 1);
  const ticks = niceTicks(0, max, 4);
  const domain: [number, number] = [0, ticks[ticks.length - 1]];
  const points = layoutPoints(series.map((point) => point.changed), { ...BOX, domain });
  const failedPoints = layoutPoints(series.map((point) => point.failed), { ...BOX, domain });
  const y = scaleLinear(domain, [height - padding.bottom, padding.top]);
  const baseY = height - padding.bottom;
  const slot = (width - padding.left - padding.right) / series.length;
  const barWidth = Math.max(3, Math.min(10, slot * 0.28));
  const labelEvery = Math.max(1, Math.ceil(series.length / 6));
  const totalChanged = series.reduce((sum, point) => sum + point.changed, 0);
  const totalFailed = series.reduce((sum, point) => sum + point.failed, 0);
  const summary = `Biểu đồ ${series.length} lần chạy đồng bộ gần đây, từ ${dayLabel(series[0].startedAt)} đến ${dayLabel(series[series.length - 1].startedAt)}: tổng ${format(totalChanged)} bản ghi thêm hoặc cập nhật, ${format(totalFailed)} bản ghi lỗi.`;
  const current = active === null ? null : series[active];
  const currentPoint = active === null ? null : points[active];

  return (
    <figure className="sync-chart">
      <figcaption className="sync-chart__legend">
        <span className="sync-chart__key sync-chart__key--line">Thêm / cập nhật</span>
        <span className="sync-chart__key sync-chart__key--fail">Bản ghi lỗi</span>
      </figcaption>
      <div className="sync-chart__canvas" onPointerLeave={() => setActive(null)}>
        <svg viewBox={`0 0 ${width} ${height}`} role="img" aria-label={summary} preserveAspectRatio="none">
          <defs>
            <linearGradient id={gradientId} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stopColor="var(--chart-line)" stopOpacity="0.28" />
              <stop offset="100%" stopColor="var(--chart-line)" stopOpacity="0" />
            </linearGradient>
          </defs>
          <g className="sync-chart__grid" aria-hidden="true">
            {ticks.map((tick) => (
              <g key={tick}>
                <line x1={padding.left} x2={width - padding.right} y1={y(tick)} y2={y(tick)} />
                <text x={padding.left - 8} y={y(tick)} dy="0.32em" textAnchor="end">
                  {format(tick)}
                </text>
              </g>
            ))}
            {series.map((point, index) =>
              index % labelEvery === 0 || index === series.length - 1 ? (
                <text key={point.id} x={points[index].x} y={height - 8} textAnchor="middle">
                  {dayLabel(point.startedAt)}
                </text>
              ) : null,
            )}
          </g>
          <g aria-hidden="true">
            {failedPoints.map((point) =>
              point.value > 0 ? (
                <rect
                  key={`fail-${point.index}`}
                  className="sync-chart__bar"
                  x={point.x - barWidth / 2}
                  y={point.y}
                  width={barWidth}
                  height={Math.max(1, baseY - point.y)}
                  rx={Math.min(3, barWidth / 2)}
                  style={{ animationDelay: `${120 + Math.min(point.index, 10) * 30}ms` }}
                />
              ) : null,
            )}
            <path className="sync-chart__area" d={areaPath(points, baseY)} fill={`url(#${gradientId})`} />
            <path className="sync-chart__line" d={monotonePath(points)} pathLength={1} />
            {currentPoint ? (
              <g className="sync-chart__focus">
                <line x1={currentPoint.x} x2={currentPoint.x} y1={padding.top} y2={baseY} />
                <circle cx={currentPoint.x} cy={currentPoint.y} r={4.5} />
              </g>
            ) : null}
            {points.map((point) => (
              <rect
                key={`hit-${point.index}`}
                className="sync-chart__hit"
                x={point.x - slot / 2}
                y={padding.top}
                width={slot}
                height={baseY - padding.top}
                onPointerEnter={() => setActive(point.index)}
              />
            ))}
          </g>
        </svg>
        {current && currentPoint ? (
          <div
            className="sync-chart__tooltip"
            aria-hidden="true"
            style={{
              left: `${(currentPoint.x / width) * 100}%`,
              top: `${(currentPoint.y / height) * 100}%`,
            }}
          >
            <span className="sync-chart__tooltip-time">{timeLabel(current.startedAt)}</span>
            <span><strong>{format(current.changed)}</strong> thêm / cập nhật</span>
            <span><strong>{format(current.failed)}</strong> lỗi</span>
          </div>
        ) : null}
      </div>
    </figure>
  );
}
