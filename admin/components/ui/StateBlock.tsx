import type { ReactNode } from "react";
import { AlertTriangle, Inbox, Loader2, SearchX } from "lucide-react";

export type StateTone = "loading" | "empty" | "no-match" | "error";

const ICONS = {
  loading: Loader2,
  empty: Inbox,
  "no-match": SearchX,
  error: AlertTriangle,
} as const;

export interface StateBlockProps {
  tone: StateTone;
  title: string;
  description?: ReactNode;
  action?: ReactNode;
  /** Dạng gọn cho ô nhỏ (panel, modal): không có khung, icon nhỏ hơn. */
  compact?: boolean;
}

/** Khối trạng thái dùng chung: đang tải, rỗng, không khớp lọc, lỗi. Giữ role cho trình đọc màn hình. */
export function StateBlock({ tone, title, description, action, compact = false }: StateBlockProps) {
  const Icon = ICONS[tone];
  const role = tone === "error" ? "alert" : tone === "loading" ? "status" : undefined;
  return (
    <div className={`state-block state-block--${tone}${compact ? " state-block--compact" : ""}`} role={role}>
      <span className="state-block__icon" aria-hidden="true">
        <Icon size={compact ? 18 : 22} strokeWidth={2} />
      </span>
      <div className="state-block__text">
        <p className="state-block__title">{title}</p>
        {description ? <p className="state-block__description">{description}</p> : null}
      </div>
      {action ? <div className="state-block__action">{action}</div> : null}
    </div>
  );
}
