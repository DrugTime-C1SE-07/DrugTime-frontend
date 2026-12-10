import type { Medication, MedicationInput, MedicationPage, RemovedCatalogStatus, RemovedMedication } from "../types/medication";
import { browserRequest, jsonOptions } from "./browser-client";

const endpoint = "/api/session/medications";
const fields: (keyof MedicationInput)[] = ["name", "raw_active_ingredient", "strength_text", "dosage_form", "manufacturer_name", "manufacturer_country", "packaging_spec", "source", "source_ref"];

export function medicationPayload(input: MedicationInput, original?: Medication): Partial<MedicationInput> {
  const output: Record<string, unknown> = {};
  for (const field of fields) {
    if (!original || original[field] !== input[field]) output[field] = input[field];
  }
  if ("source" in output || "source_ref" in output) {
    output.source = input.source;
    output.source_ref = input.source_ref;
  }
  return output;
}

export function medicationQuery(search: string, skip: number, limit = 20): string {
  const query = new URLSearchParams({ skip: String(skip), limit: String(limit) });
  if (search.trim()) query.set("q", search.trim());
  return query.toString();
}

export const listMedications = (search: string, skip: number, signal?: AbortSignal, limit = 20) =>
  browserRequest<MedicationPage>(`${endpoint}?${medicationQuery(search, skip, limit)}`, { signal });
export const getMedication = (id: number, signal?: AbortSignal) => browserRequest<Medication>(`${endpoint}/${id}`, { signal });
export const createMedication = (input: MedicationInput) => browserRequest<Medication>(endpoint, jsonOptions("POST", medicationPayload(input)));
export function patchMedication(original: Medication, input: MedicationInput) {
  const payload = medicationPayload(input, original);
  if (Object.keys(payload).length === 0) return getMedication(original.id);
  return browserRequest<Medication>(`${endpoint}/${original.id}`, jsonOptions("PATCH", payload));
}
export const deleteMedication = (id: number) => browserRequest<void>(`${endpoint}/${id}`, { method: "DELETE" });

export const REMOVAL_REASONS: Record<RemovedCatalogStatus, string> = {
  rut_so_dang_ky: "Bị rút số đăng ký",
  khong_con_trong_nguon: "Không còn trong nguồn",
  admin_go: "Admin gỡ",
};

export const REMOVED_PAGE_SIZE = 20;

export function isRemovalReason(value: unknown): value is RemovedCatalogStatus {
  return typeof value === "string" && Object.hasOwn(REMOVAL_REASONS, value);
}

export function removedQuery(reason: string, skip: number, limit = REMOVED_PAGE_SIZE): string {
  const query = new URLSearchParams({ skip: String(skip), limit: String(limit) });
  if (isRemovalReason(reason)) query.set("catalog_status", reason);
  return query.toString();
}

/** Thuốc bị nguồn rút số đăng ký không được khôi phục (backend trả 409). */
export const canRestore = (medication: Pick<RemovedMedication, "catalog_status">) =>
  medication.catalog_status !== "rut_so_dang_ky";

export const restoreMedication = (id: number) =>
  browserRequest<Medication>(`${endpoint}/${id}/restore`, jsonOptions("POST", {}));
