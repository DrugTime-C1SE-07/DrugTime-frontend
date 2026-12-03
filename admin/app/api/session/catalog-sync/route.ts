import type { NextRequest } from "next/server";
import { adminRoute } from "@/lib/api/admin-route";

export const GET = (request: NextRequest) =>
  adminRoute(request, "/admin/catalog/sync-runs", "GET", ["source", "status", "limit", "offset"]);

export const POST = (request: NextRequest) =>
  adminRoute(request, "/admin/catalog/sync", "POST", [], undefined, 202);
