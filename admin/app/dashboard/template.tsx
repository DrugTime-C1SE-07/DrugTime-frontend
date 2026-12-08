"use client";

import { motion } from "motion/react";
import type { ReactNode } from "react";

import { transition } from "../../lib/motion/tokens";

/**
 * Chuyển trang trong vùng quản trị: template.tsx được mount lại mỗi lần đổi route, nên nội dung
 * trang mới hiện dần và trượt lên 8px. Chỉ có hiệu ứng vào (App Router gỡ trang cũ ngay), nên
 * không có khoảng chờ khi điều hướng.
 */
export default function DashboardTemplate({ children }: { children: ReactNode }) {
  return (
    <motion.div
      className="admin-page-transition"
      initial={{ opacity: 0, y: 8 }}
      animate={{ opacity: 1, y: 0 }}
      transition={transition.page}
    >
      {children}
    </motion.div>
  );
}
