"use client";

import { useEffect, useRef, useState } from "react";

export function useCatalogExport(
  download: (signal: AbortSignal) => Promise<void>,
  handleAuthorization: (reason: unknown) => void,
) {
  const activeExport = useRef<AbortController | null>(null);
  const [exporting, setExporting] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => () => activeExport.current?.abort(), []);

  async function startExport() {
    if (activeExport.current) return;
    const controller = new AbortController();
    activeExport.current = controller;
    setExporting(true);
    setError("");

    try {
      await download(controller.signal);
    } catch (reason) {
      if (!controller.signal.aborted) {
        handleAuthorization(reason);
        setError(reason instanceof Error ? reason.message : "Không xuất được danh mục. Vui lòng thử lại.");
      }
    } finally {
      activeExport.current = null;
      if (!controller.signal.aborted) setExporting(false);
    }
  }

  return { exporting, error, startExport };
}
