import type { NextRequest } from "next/server";
import { adminRoute } from "@/lib/api/admin-route";

type Context = { params: { id: string } };
export const GET = (request: NextRequest, { params }: Context) => adminRoute(request, `/admin/drug-food-interactions/${params.id}`, "GET", [], params.id);
export const PATCH = (request: NextRequest, { params }: Context) => adminRoute(request, `/admin/drug-food-interactions/${params.id}`, "PATCH", [], params.id);
export const DELETE = (request: NextRequest, { params }: Context) => adminRoute(request, `/admin/drug-food-interactions/${params.id}`, "DELETE", ["expected_version"], params.id);
