import { ArchiveX, ListFilter, TriangleAlert } from "lucide-react";
import Link from "next/link";

import RemovedMedicationTable from "../../../components/medications/RemovedMedicationTable";
import { Select } from "../../../components/ui/Select";
import { ApiError, apiFetchWithSession } from "../../../lib/api/client";
import { isRemovalReason, REMOVAL_REASONS, REMOVED_PAGE_SIZE, removedQuery } from "../../../lib/api/medications";
import type { RemovedMedicationPage } from "../../../lib/types/medication";
import styles from "./removed.module.css";

// Số người bệnh đang dùng đổi theo từng lượt; không cache trang.
export const dynamic = "force-dynamic";

const route = "/dashboard/removed-medications";
const numberFormat = new Intl.NumberFormat("vi-VN");

type Props = { searchParams: Record<string, string | string[] | undefined> };

export default async function RemovedMedicationsPage({ searchParams }: Props) {
  const reason = isRemovalReason(searchParams.catalog_status) ? searchParams.catalog_status : "";
  const rawSkip = typeof searchParams.skip === "string" && /^\d{1,9}$/.test(searchParams.skip) ? Number(searchParams.skip) : 0;
  const skip = rawSkip - (rawSkip % REMOVED_PAGE_SIZE);
  const href = (nextSkip: number) => `${route}?${removedQuery(reason, nextSkip)}`;

  let page: RemovedMedicationPage | null = null;
  let error = "";
  try {
    page = await apiFetchWithSession<RemovedMedicationPage>(
      `/admin/catalog/removed-medications?${removedQuery(reason, skip)}`,
      { method: "GET" },
    );
  } catch (reasonError) {
    error = reasonError instanceof ApiError && reasonError.status === 401 ? "Phiên đăng nhập đã hết hạn."
      : reasonError instanceof ApiError && reasonError.status === 403 ? "Bạn không có quyền xem thuốc bị gỡ."
      : "Không tải được danh sách thuốc bị gỡ.";
  }

  return (
    <section className={styles.page} aria-labelledby="removed-title">
      <header className="medications-header">
        <div>
          <h1 id="removed-title">Thuốc bị gỡ</h1>
          <p>Thuốc đã gỡ khỏi danh mục, kèm số người bệnh còn đang dùng. Mới gỡ nhất ở trên cùng.</p>
        </div>
      </header>

      <div className={styles.panel}>
        <form action={route} method="get" className={"live-filters " + styles.filters}>
          <label>
            Lý do
            <Select
              name="catalog_status"
              defaultValue={reason}
              options={[{ value: "", label: "Tất cả lý do" }, ...Object.entries(REMOVAL_REASONS).map(([value, label]) => ({ value, label }))]}
            />
          </label>
          <button type="submit" className="dashboard-action dashboard-action--primary">
            <ListFilter size={16} aria-hidden="true" /> Áp dụng bộ lọc
          </button>
        </form>

        {error && (
          <div className={styles.state} role="alert">
            <TriangleAlert size={22} aria-hidden="true" />
            <p>{error}</p>
            <a className="dashboard-action" href={href(skip)}>Thử tải lại</a>
          </div>
        )}

        {page && (page.items.length > 0 ? (
          <RemovedMedicationTable items={page.items} />
        ) : (
          <div className={styles.state}>
            <ArchiveX size={22} aria-hidden="true" />
            <p>Không có thuốc bị gỡ trong trang này.</p>
          </div>
        ))}

        {page && page.total > 0 && (
          <nav className={styles.pagination} aria-label="Phân trang thuốc bị gỡ">
            <span>
              {numberFormat.format(Math.min(skip + 1, page.total))}–{numberFormat.format(skip + page.items.length)}
              {" / "}{numberFormat.format(page.total)} thuốc
            </span>
            <span>
              {skip > 0 && <Link className="dashboard-action" href={href(Math.max(0, skip - REMOVED_PAGE_SIZE))}>Trang trước</Link>}
              {" "}
              {skip + REMOVED_PAGE_SIZE < page.total && <Link className="dashboard-action" href={href(skip + REMOVED_PAGE_SIZE)}>Trang sau</Link>}
            </span>
          </nav>
        )}
      </div>
    </section>
  );
}
