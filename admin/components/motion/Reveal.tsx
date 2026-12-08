"use client";

import { motion } from "motion/react";
import type { ReactNode } from "react";

import { blur, transition } from "../../lib/motion/tokens";

type RevealProps = {
  children: ReactNode;
  className?: string;
  /** Trễ (giây) so với lúc mount, dùng khi tự xếp nhịp mà không cần Stagger. */
  delay?: number;
  as?: "div" | "section" | "article" | "header";
};

/**
 * Một khối hiện dần khi mount: mờ → rõ, trượt lên 10px, bớt mờ nhòe.
 * Dùng cho phần nằm dưới nội dung chính hoặc thuần trang trí; tiêu đề trang không bọc
 * để chữ chính có ngay ở lần vẽ đầu.
 */
export default function Reveal({ children, className, delay = 0, as = "div" }: RevealProps) {
  const Component = motion[as];
  return (
    <Component
      className={className}
      initial={{ opacity: 0, y: 10, filter: blur.surface }}
      animate={{ opacity: 1, y: 0, filter: blur.none }}
      transition={{ ...transition.reveal, delay }}
    >
      {children}
    </Component>
  );
}
