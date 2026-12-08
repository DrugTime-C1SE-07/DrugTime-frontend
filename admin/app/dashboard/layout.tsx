import { cookies } from "next/headers";
import type { ReactNode } from "react";

import SessionKeepAlive from "../../components/auth/SessionKeepAlive";
import Sidebar from "../../components/layout/Sidebar";
import Topbar from "../../components/layout/Topbar";
import { ToastProvider } from "../../components/ui/Toast";
import { fetchSyncRuns, type SyncRun } from "../../lib/api/catalog-sync";
import { SESSION_COOKIE, readExpiry } from "../../lib/auth/session";

export default async function DashboardLayout({
  children,
}: {
  children: ReactNode;
}) {
  // Đọc hạn phiên ở server (cookie httpOnly) để client biết khi nào gia hạn.
  const token = cookies().get(SESSION_COOKIE)?.value;
  const expiresAt = readExpiry(token);
  let initialLatestRun: SyncRun | null = null;
  let initialSyncUnavailable = false;
  if (token) {
    try {
      const page = await fetchSyncRuns(new URLSearchParams({ limit: "1", offset: "0" }));
      initialLatestRun = page.items[0] ?? null;
    } catch {
      initialSyncUnavailable = true;
    }
  }

  return (
    // .admin-theme bọc cả ToastProvider để toast và modal (render cuối cây) cũng nhận kiểu của vùng quản trị.
    <div className="admin-theme">
      <ToastProvider>
        <div className="admin-shell">
          <SessionKeepAlive expiresAt={expiresAt} />
          <Sidebar />
          <main className="admin-shell__content">
            <Topbar
              initialLatestRun={initialLatestRun}
              initialSyncUnavailable={initialSyncUnavailable}
            />
            <div className="admin-shell__body">{children}</div>
          </main>
        </div>
      </ToastProvider>
    </div>
  );
}
