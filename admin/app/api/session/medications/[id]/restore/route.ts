import type { NextRequest } from "next/server";
import { adminRoute } from "@/lib/api/admin-route";

type Context = { params: { id: string } };
export const POST = (request: NextRequest, { params }: Context) =>
  adminRoute(request, `/admin/medications/${params.id}/restore`, "POST", [], params.id, 200);
