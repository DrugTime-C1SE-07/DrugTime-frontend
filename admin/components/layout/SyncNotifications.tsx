"use client";

import { Bell } from "lucide-react";
import Link from "next/link";
import { useEffect, useId, useRef, useState } from "react";
import { isAuthorizationError } from "../../lib/api/browser-client";
import { fetchRecentSyncRunsClient, formatSyncNotification, type SyncRun } from "../../lib/api/catalog-sync-client";

type State =
  | { status: "loading" }
  | { status: "ready"; runs: SyncRun[] }
  | { status: "error"; message: string; canRetry: boolean };

export default function SyncNotifications({ hasRuns }: { hasRuns: boolean }) {
  const id = useId();
  const wrapper = useRef<HTMLDivElement>(null);
  const trigger = useRef<HTMLButtonElement>(null);
  const [open, setOpen] = useState(false);
  const [revision, setRevision] = useState(0);
  const [state, setState] = useState<State>({ status: "loading" });

  useEffect(() => {
    if (!open) return;
    const controller = new AbortController();
    fetchRecentSyncRunsClient(controller.signal).then(
      ({ items }) => {
        if (!controller.signal.aborted) setState({ status: "ready", runs: items });
      },
      (error: unknown) => {
        if (controller.signal.aborted) return;
        const accessDenied = isAuthorizationError(error);
        setState({
          status: "error",
          message: accessDenied ? error.message : "Không tải được thông báo đồng bộ.",
          canRetry: !accessDenied,
        });
      },
    );
    return () => controller.abort();
  }, [open, revision]);

  useEffect(() => {
    if (!open) return;
    const dismissOutside = (event: PointerEvent) => {
      if (event.target instanceof Node && !wrapper.current?.contains(event.target)) setOpen(false);
    };
    const dismissWithEscape = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      setOpen(false);
      trigger.current?.focus();
    };
    document.addEventListener("pointerdown", dismissOutside);
    document.addEventListener("keydown", dismissWithEscape);
    return () => {
      document.removeEventListener("pointerdown", dismissOutside);
      document.removeEventListener("keydown", dismissWithEscape);
    };
  }, [open]);

  function toggle() {
    if (!open) setState({ status: "loading" });
    setOpen(!open);
  }

  return (
    <div className="admin-notifications" ref={wrapper}>
      <button
        ref={trigger}
        className="admin-topbar__icon-button"
        type="button"
        aria-label="Thông báo"
        aria-expanded={open}
        aria-controls={open ? id : undefined}
        title="Thông báo đồng bộ"
        onClick={toggle}
      >
        <Bell size={18} strokeWidth={2} aria-hidden="true" />
        {hasRuns && <span className="admin-topbar__notification-dot" aria-hidden="true" />}
      </button>

      {open && (
        <section className="admin-notifications__panel" id={id} aria-labelledby={`${id}-title`}>
          <h2 id={`${id}-title`}>Thông báo đồng bộ</h2>
          {state.status === "loading" && <p className="admin-notifications__state" role="status">Đang tải thông báo…</p>}
          {state.status === "error" && (
            <div className="admin-notifications__state">
              <p role="alert">{state.message}</p>
              {state.canRetry && (
                <button className="dashboard-action dashboard-action--secondary" type="button" onClick={() => {
                  setState({ status: "loading" });
                  setRevision(value => value + 1);
                  trigger.current?.focus();
                }}>Thử lại</button>
              )}
            </div>
          )}
          {state.status === "ready" && (
            state.runs.length > 0 ? (
              <ul className="admin-notifications__list" role="list" tabIndex={0} aria-label="Các lượt đồng bộ gần đây">
                {state.runs.map(run => {
                  const notification = formatSyncNotification(run);
                  return (
                    <li key={run.id}>
                      <div className="admin-notifications__item-title">
                        <strong>{notification.source}</strong>
                        <span className="admin-notifications__status" data-status={run.status}>{notification.status}</span>
                      </div>
                      <p>{notification.details}</p>
                      <time dateTime={notification.time}>{notification.timeLabel}</time>
                    </li>
                  );
                })}
              </ul>
            ) : <p className="admin-notifications__state" role="status">Chưa có thông báo đồng bộ.</p>
          )}
          <Link href="/dashboard/scraper-logs" onClick={() => setOpen(false)}>Xem nhật ký đồng bộ</Link>
        </section>
      )}
    </div>
  );
}
