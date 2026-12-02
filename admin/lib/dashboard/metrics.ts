import type { SyncRun } from "../api/catalog-sync";

const PAGE_SIZE = 20;

export function syncQuery(source = "", status = "", offset = 0): URLSearchParams {
  const query = new URLSearchParams({ offset: String(offset), limit: String(PAGE_SIZE) });
  if (source) query.set("source", source);
  if (status) query.set("status", status);
  return query;
}

export function summarizeSync(runs: readonly SyncRun[]) {
  const totals = { inserted: 0, updated: 0, failed: 0 };
  for (const run of runs) {
    totals.inserted += run.records_inserted;
    totals.updated += run.records_updated;
    totals.failed += run.records_failed;
  }
  return totals;
}
