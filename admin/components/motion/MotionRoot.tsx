"use client";

import { MotionConfig } from "motion/react";
import type { ReactNode } from "react";

/**
 * Bọc toàn bộ app: khi hệ điều hành bật giảm chuyển động, Motion bỏ mọi chuyển dịch/scale
 * (transform) và chỉ giữ đổi độ mờ, nên nội dung vẫn hiện và biến mất nhưng không di chuyển.
 */
export default function MotionRoot({ children }: { children: ReactNode }) {
  return <MotionConfig reducedMotion="user">{children}</MotionConfig>;
}
