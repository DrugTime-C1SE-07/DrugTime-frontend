import { listInteractions } from "./api/interactions";
import { listMedications } from "./api/medications";

const pageSize = 100;

async function collectPages<T extends { id: number }>(
  loadPage: (skip: number) => Promise<{ items: T[]; total: number }>,
  signal: AbortSignal,
): Promise<T[]> {
  const records: T[] = [];
  const ids = new Set<number>();
  let expectedTotal: number | undefined;
  const changed = "Danh mục đã thay đổi trong lúc xuất. Vui lòng thử lại.";

  while (expectedTotal === undefined || records.length < expectedTotal) {
    signal.throwIfAborted();
    const { items, total } = await loadPage(records.length);
    signal.throwIfAborted();
    expectedTotal ??= total;

    if (
      !Number.isSafeInteger(total) ||
      total < 0 ||
      total !== expectedTotal ||
      records.length + items.length > expectedTotal ||
      (items.length === 0 && records.length < expectedTotal)
    ) {
      throw new Error(changed);
    }

    for (const record of items) {
      if (ids.has(record.id)) throw new Error(changed);
      ids.add(record.id);
      records.push(record);
    }
  }

  return records;
}

function downloadJson(filename: string, json: string) {
  const url = URL.createObjectURL(new Blob([json], { type: "application/json" }));
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.append(link);
  try {
    link.click();
  } finally {
    link.remove();
    setTimeout(() => URL.revokeObjectURL(url), 0);
  }
}

export async function exportMedicationCatalog(signal: AbortSignal) {
  const medications = await collectPages(
    (skip) => listMedications("", skip, signal, pageSize),
    signal,
  );
  signal.throwIfAborted();
  downloadJson("drugtime-medications.json", JSON.stringify(medications, null, 2));
}

export async function exportInteractionCatalog(signal: AbortSignal) {
  const filters = { search: "", severity: "", interactionType: "" };
  const drugRules = await collectPages(
    (skip) => listInteractions({ ...filters, kind: "drug_drug" }, skip, signal, undefined, pageSize),
    signal,
  );
  const foodRules = await collectPages(
    (skip) => listInteractions({ ...filters, kind: "drug_food" }, skip, signal, undefined, pageSize),
    signal,
  );
  signal.throwIfAborted();
  const json = JSON.stringify([...drugRules, ...foodRules], (key, value) => key === "updated_by" ? undefined : value, 2);
  downloadJson("drugtime-interactions.json", json);
}
