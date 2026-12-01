import { NextRequest, NextResponse } from "next/server";

import { apiFetchWithSession, toBrowserError } from "../../../lib/api/client";
import type { AccessLogPage } from "../../../lib/api/access-logs";

export const dynamic = "force-dynamic";

const NO_STORE = { "Cache-Control": "no-store" };

export async function GET(request: NextRequest) {
  const qs = request.nextUrl.searchParams.toString();
  const path = qs ? `/admin/access-logs?${qs}` : "/admin/access-logs";
  try {
    const data = await apiFetchWithSession<AccessLogPage>(path, { method: "GET" });
    return NextResponse.json(data, { status: 200, headers: NO_STORE });
  } catch (error) {
    const err = toBrowserError(error, "session");
    return NextResponse.json({ error: err.code }, { status: err.status, headers: NO_STORE });
  }
}
