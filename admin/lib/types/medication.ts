export type MedicationSource = "dav_drugbank" | "qd_5948" | "duoc_thu_qg";

export interface MedicationInput {
  name: string;
  raw_active_ingredient: string | null;
  strength_text: string | null;
  dosage_form: string | null;
  manufacturer_name: string | null;
  manufacturer_country: string | null;
  packaging_spec: string | null;
  source: MedicationSource | null;
  source_ref: string | null;
}

export type CatalogStatus = "active" | "rut_so_dang_ky" | "khong_con_trong_nguon" | "admin_go";
export type RemovedCatalogStatus = Exclude<CatalogStatus, "active">;

export interface Medication extends MedicationInput {
  id: number;
  deleted_at: string | null;
  catalog_status?: CatalogStatus;
}

/** Thuốc đã bị gỡ khỏi danh mục, kèm số người bệnh còn đang dùng (chỉ là số đếm). */
export interface RemovedMedication extends Medication {
  catalog_status: RemovedCatalogStatus;
  catalog_removed_at: string | null;
  active_patient_count: number;
}

export type RemovedMedicationPage = { items: RemovedMedication[]; total: number };

export type MedicationPage = { items: Medication[]; total: number };
export type MedicationFilterState = { search: string };
