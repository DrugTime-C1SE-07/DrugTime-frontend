"use client";

import { motion, type Variants } from "motion/react";
import { Children, type ReactNode } from "react";

import { blur, stagger, transition } from "../../lib/motion/tokens";

const item: Variants = {
  hidden: { opacity: 0, y: 12, filter: blur.surface },
  shown: ({ index, delay }: { index: number; delay: number }) => ({
    opacity: 1,
    y: 0,
    filter: blur.none,
    transition: { ...transition.reveal, delay: delay + Math.min(index, stagger.maxItems) * stagger.item },
  }),
};

type StaggerProps = {
  children: ReactNode;
  className?: string;
  /** Trễ chung (giây) trước phần tử đầu tiên. */
  delay?: number;
};

/**
 * Lưới/danh sách có các con xuất hiện lần lượt (45ms mỗi mục, tối đa 10 mục được dồn nhịp).
 * Mỗi con được bọc trong một div để không phải đổi component con.
 */
export default function Stagger({ children, className, delay = 0 }: StaggerProps) {
  return (
    <div className={className}>
      {Children.toArray(children).map((child, index) => (
        <motion.div
          key={index}
          className="stagger-item"
          variants={item}
          custom={{ index, delay }}
          initial="hidden"
          animate="shown"
        >
          {child}
        </motion.div>
      ))}
    </div>
  );
}
