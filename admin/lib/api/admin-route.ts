import { NextResponse, type NextRequest } from "next/server";

import { ApiError, apiFetchWithSession } from "./client";

type Method = "GET" | "POST" | "PATCH" | "DELETE";
const NO_STORE = { "Cache-Control": "no-store" };
const CLIENT_STATUSES = new Set([400, 401, 403, 404, 409, 422, 429]);

export async function adminRoute(
  request: NextRequest,
  path: string,
  method: Method,
  allowedQuery: readonly string[] = [],
  id?: string,
  successStatus?: number,
) {
  try {
    if (method !== "GET" && request.headers.get("origin") !== request.nextUrl.origin) {
      throw new ApiError(403, null);
    }
    if (id !== undefined && !/^[1-9]\d*$/.test(id)) throw new ApiError(422, null);

    const query = new URLSearchParams();
    for (const key of allowedQuery) {
      const value = request.nextUrl.searchParams.get(key);
      if (value !== null) query.set(key, value);
    }

    let body: unknown;
    if (method === "POST" || method === "PATCH") {
      if (request.headers.get("content-type")?.split(";")[0].trim() !== "application/json") {
        throw new ApiError(422, null);
      }
      try {
        body = await request.json();
      } catch {
        throw new ApiError(422, null);
      }
    }

    const result = await apiFetchWithSession<unknown>(query.size ? `${path}?${query}` : path, { method, body });
    if (result === undefined) return new NextResponse(null, { status: 204, headers: NO_STORE });
    return NextResponse.json(result, {
      status: successStatus ?? (method === "POST" ? 201 : 200),
      headers: NO_STORE,
    });
  } catch (error) {
    const status = error instanceof ApiError && CLIENT_STATUSES.has(error.status) ? error.status : 503;
    return NextResponse.json({ error: "request_failed" }, { status, headers: NO_STORE });
  }
}
