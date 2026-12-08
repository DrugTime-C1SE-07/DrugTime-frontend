"use client";

import { ChevronLeft, ChevronRight } from "lucide-react";
import { useEffect, useRef, useState } from "react";
import InteractionHeader from "../../../components/interactions/InteractionHeader";
import InteractionFilters from "../../../components/interactions/InteractionFilters";
import InteractionStatsGrid from "../../../components/interactions/InteractionStatsGrid";
import InteractionTable from "../../../components/interactions/InteractionTable";
import InteractionDrawer from "../../../components/interactions/InteractionDrawer";
import InteractionGuidelineCard from "../../../components/interactions/InteractionGuidelineCard";
import { useCatalogExport } from "../../../hooks/useCatalogExport";
import { useInteractions } from "../../../hooks/useInteractions";
import { getInteraction } from "../../../lib/api/interactions";
import { exportInteractionCatalog } from "../../../lib/catalog-export";
import type { DrugInput, FoodInput, Interaction } from "../../../lib/types/interaction";
import { TableSkeleton } from "../../../components/ui/Skeleton";
import { StateBlock } from "../../../components/ui/StateBlock";

const pageSize = 20;

export default function InteractionsPage() {
  const data = useInteractions();
  const catalogExport = useCatalogExport(exportInteractionCatalog, data.handleAuthorization);
  const [open, setOpen] = useState(false); const [editing, setEditing] = useState<Interaction | null>(null);
  const [error, setError] = useState(""); const [opening, setOpening] = useState(false); const sequence = useRef(0);
  useEffect(() => {
    if (!data.denied) return;
    sequence.current++;
    setOpening(false);
    setOpen(false);
    setEditing(null);
  }, [data.denied]);
  const edit = async (rule: Interaction) => {
    const current = ++sequence.current; setError(""); setOpening(true);
    try { const detail = await getInteraction(rule); if (sequence.current === current) { setEditing(detail); setOpen(true); } }
    catch (reason) {
      if (sequence.current === current) {
        data.handleAuthorization(reason);
        setError(reason instanceof Error ? reason.message : "Không tải được quy tắc.");
      }
    }
    finally { if (sequence.current === current) setOpening(false); }
  };
  const save = async (input: DrugInput | FoodInput) => { await data.save(input, editing ?? undefined); setOpen(false); setEditing(null); };
  const reloadEditor = async () => {
    if (!editing) return;
    try {
      setEditing(await getInteraction(editing));
    } catch (reason) {
      data.handleAuthorization(reason);
      throw reason;
    }
  };
  return <section className="interactions-page catalog-admin">
    <InteractionHeader
      onOpenCreateModal={() => { setEditing(null); setOpen(true); }}
      onExportData={catalogExport.startExport}
      exporting={catalogExport.exporting}
      exportError={catalogExport.error}
      disabled={data.loading || data.pending || Boolean(data.error) || opening}
    />
    <div className="catalog-panel">
    <div className="catalog-toolbar">
      <InteractionFilters filters={data.filters} onChange={data.setFilters} onReload={data.reload} reloadDisabled={data.loading || data.pending} />
      <InteractionStatsGrid total={data.loading || data.error ? null : data.total} />
    </div>
    {data.notice && <p className="catalog-notice" role="status">{data.notice}</p>}{error && <p className="live-error" role="alert">{error}</p>}
    {data.loading ? <TableSkeleton label="Đang tải tương tác…" columns={6} /> : data.error ? <StateBlock tone="error" title={data.error} description={data.notice ? "Thao tác trước đã được xác nhận; danh sách chưa tải lại được." : undefined} action={<button type="button" className="dashboard-action dashboard-action--secondary" onClick={data.reload}>Thử tải lại</button>} /> : <>
      {data.items.length ? <InteractionTable items={data.items} disabled={data.pending || opening} onSelect={edit} onDelete={data.softDelete} /> : <StateBlock tone="no-match" title="Không có quy tắc khớp bộ lọc." description="Đổi mức độ, phân loại hoặc từ khóa để xem thêm." />}
    </>}
    {data.total > 0 && !data.error && (
      <nav className="catalog-pagination" aria-label="Phân trang quy tắc tương tác" aria-busy={data.loading}>
        <p className="catalog-pagination__range" aria-live="polite">
          Hiển thị <strong>{(data.skip + 1).toLocaleString("vi-VN")}–{Math.min(data.skip + pageSize, data.total).toLocaleString("vi-VN")}</strong>
          {" / "}{data.total.toLocaleString("vi-VN")}
        </p>
        <div className="catalog-pagination__controls">
          <button type="button" title="Trang trước" aria-label="Trang trước" disabled={data.loading || data.pending || data.skip === 0} onClick={() => data.setSkip(Math.max(0, data.skip - pageSize))}>
            <ChevronLeft size={18} aria-hidden="true" />
          </button>
          <span className="catalog-pagination__current" aria-current="page">
            Trang <strong>{(Math.floor(data.skip / pageSize) + 1).toLocaleString("vi-VN")}</strong>
            {" / "}{Math.ceil(data.total / pageSize).toLocaleString("vi-VN")}
          </span>
          <button type="button" title="Trang sau" aria-label="Trang sau" disabled={data.loading || data.pending || data.skip + pageSize >= data.total} onClick={() => data.setSkip(data.skip + pageSize)}>
            <ChevronRight size={18} aria-hidden="true" />
          </button>
        </div>
      </nav>
    )}
    </div>
    <InteractionGuidelineCard />
    {!data.denied && <InteractionDrawer isOpen={open} interaction={editing} kind={editing?.kind ?? data.filters.kind} onClose={() => { if (!data.pending) setOpen(false); }} onSave={save} onReload={reloadEditor} onError={data.handleAuthorization} />}
  </section>;
}
