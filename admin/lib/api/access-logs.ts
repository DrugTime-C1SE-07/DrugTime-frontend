export type AccessActorRole = "patient" | "family" | "admin" | "khong_co_quyen";

export type AccessDataScope =
  | "ho_so_suc_khoe"
  | "danh_sach_thuoc"
  | "lich_su_tuan_thu"
  | "canh_bao_tuong_tac"
  | "goi_y_bua_an"
  | "danh_sach_benh_nhan_lien_ket";

export type AccessResult = "allowed" | "denied";

export type AccessLogEntry = {
  id: number;
  actor_user_id: string;
  actor_name: string | null;
  actor_role: AccessActorRole;
  patient_user_id: string;
  patient_name: string | null;
  data_scope: AccessDataScope;
  result: AccessResult;
  rejection_reason: string | null;
  accessed_at: string;
};

export type AccessLogPage = {
  items: AccessLogEntry[];
  total: number;
};

export type AccessLogFilterState = {
  patientId: string;
  actorId: string;
  actorRole: AccessActorRole | "all";
  dataScope: AccessDataScope | "all";
  result: AccessResult | "all";
  fromDate: string;
  toDate: string;
};

export const DEFAULT_ACCESS_LOG_FILTERS: AccessLogFilterState = {
  patientId: "",
  actorId: "",
  actorRole: "all",
  dataScope: "all",
  result: "all",
  fromDate: "",
  toDate: "",
};

export const ACCESS_LOG_ROLE_LABELS: Record<AccessActorRole, string> = {
  patient: "Chính chủ",
  family: "Người thân",
  admin: "Quản trị viên",
  khong_co_quyen: "Không có quyền",
};

export const ACCESS_LOG_SCOPE_LABELS: Record<AccessDataScope, string> = {
  ho_so_suc_khoe: "Hồ sơ sức khỏe",
  danh_sach_thuoc: "Danh sách thuốc",
  lich_su_tuan_thu: "Lịch sử tuân thủ",
  canh_bao_tuong_tac: "Cảnh báo tương tác",
  goi_y_bua_an: "Gợi ý bữa ăn",
  danh_sach_benh_nhan_lien_ket: "Người bệnh liên kết",
};

export const ACCESS_LOG_RESULT_LABELS: Record<AccessResult, string> = {
  allowed: "Cho phép",
  denied: "Từ chối",
};

export const ACCESS_LOG_REASON_LABELS: Record<string, string> = {
  khong_co_quyen: "Không có quyền truy cập",
  consent_revoked: "Đã rút consent",
  account_pending_deletion: "Tài khoản đang chờ xóa",
};

const UUID_REGEX = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function validateAccessLogsFilters(filters: AccessLogFilterState): string | null {
  const patientId = filters.patientId.trim();
  if (patientId && !UUID_REGEX.test(patientId)) {
    return "UUID người bệnh không đúng định dạng.";
  }
  const actorId = filters.actorId.trim();
  if (actorId && !UUID_REGEX.test(actorId)) {
    return "UUID người thực hiện không đúng định dạng.";
  }
  const fromDate = filters.fromDate.trim();
  const toDate = filters.toDate.trim();
  if (fromDate && toDate && fromDate > toDate) {
    return "Ngày bắt đầu không được lớn hơn ngày kết thúc.";
  }
  return null;
}

export function buildAccessLogsQuery(
  params: AccessLogFilterState & { skip?: number; limit?: number },
): string {
  const search = new URLSearchParams();
  const patientId = params.patientId.trim();
  const actorId = params.actorId.trim();
  const fromDate = params.fromDate.trim();
  const toDate = params.toDate.trim();

  if (patientId) search.set("patient_id", patientId);
  if (actorId) search.set("actor_id", actorId);
  if (params.actorRole !== "all") search.set("actor_role", params.actorRole);
  if (params.dataScope !== "all") search.set("data_scope", params.dataScope);
  if (params.result !== "all") search.set("result", params.result);
  if (fromDate) search.set("from", `${fromDate}T00:00:00+07:00`);
  if (toDate) search.set("to", `${toDate}T23:59:59.999999+07:00`);
  search.set("skip", String(params.skip ?? 0));
  search.set("limit", String(params.limit ?? 20));
  return search.toString();
}

export function formatAccessTimestamp(iso: string): string {
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return iso;
  return new Intl.DateTimeFormat("vi-VN", {
    timeZone: "Asia/Ho_Chi_Minh",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    second: "2-digit",
    hour12: false,
  }).format(date);
}

export class AccessLogsFetchError extends Error {
  readonly status: number;
  readonly code: string | null;

  constructor(status: number, code: string | null) {
    super(`Access logs HTTP ${status}`);
    this.status = status;
    this.code = code;
  }
}

export async function fetchAccessLogs(
  params: AccessLogFilterState & { skip: number; limit: number },
  signal?: AbortSignal,
): Promise<AccessLogPage> {
  const qs = buildAccessLogsQuery(params);
  const response = await fetch(`/api/access-logs?${qs}`, {
    method: "GET",
    cache: "no-store",
    signal,
  });
  if (!response.ok) {
    let code: string | null = null;
    try {
      const payload = (await response.json()) as { error?: unknown };
      code = typeof payload?.error === "string" ? payload.error : null;
    } catch {
      code = null;
    }
    throw new AccessLogsFetchError(response.status, code);
  }
  return (await response.json()) as AccessLogPage;
}
