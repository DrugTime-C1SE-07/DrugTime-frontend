/**
 * Token chuyển động của Admin Web: bản sao các giá trị Animate UI dùng cho từng vai trò
 * (nguồn: skill animate-ui, references/tokens.md). Admin không dùng Radix/shadcn nên không cài
 * `@animate-ui/react`; component tự viết lấy giá trị ở đây để mọi chuyển động cùng một nhịp.
 * Giá trị CSS tương ứng (đường cong, thời lượng) nằm trong app/styles/tokens.css.
 */
import type { Transition } from "motion/react";

export const ease = {
  /** Vào và ra. */
  out: [0.22, 1, 0.36, 1],
  /** Thứ mắt nhìn đổi (overlay, menu mở, sheet trượt vào). */
  soft: [0.25, 0.8, 0.25, 1],
  /** Rời đi theo một lực đẩy đều (dialog, sheet bị đóng). */
  dismiss: [0.4, 0, 1, 1],
} as const;

export const spring = {
  press: { type: "spring", stiffness: 550, damping: 30, restSpeed: 10 },
  pop: { type: "spring", stiffness: 400, damping: 29 },
  dialog: { type: "spring", stiffness: 150, damping: 25 },
  toast: { type: "spring", stiffness: 280, damping: 24 },
  selection: { type: "spring", stiffness: 300, damping: 30 },
  reflow: { type: "spring", stiffness: 500, damping: 40 },
  entrance: { type: "spring", stiffness: 200, damping: 20 },
  number: { type: "spring", stiffness: 90, damping: 50 },
} satisfies Record<string, Transition>;

export const transition = {
  overlay: { duration: 0.4, ease: ease.soft },
  fade: { duration: 0.2, ease: ease.out },
  reveal: { duration: 0.3, ease: ease.out },
  /** Thoát của dialog/sheet: nhanh hơn vào. */
  dismiss: { duration: 0.18, ease: ease.dismiss },
  sheet: { duration: 0.42, ease: ease.soft },
  sheetOut: { duration: 0.22, ease: ease.dismiss },
  page: { duration: 0.32, ease: ease.out },
} satisfies Record<string, Transition>;

export const scale = {
  press: 0.97,
  row: 0.985,
  dialog: 0.96,
  toast: 0.9,
} as const;

export const blur = {
  /** Mờ nhẹ khi bề mặt xuất hiện hoặc nội dung thay chỗ. */
  surface: "blur(6px)",
  none: "blur(0px)",
} as const;

export const stagger = {
  /** Khoảng cách giữa các phần tử trong danh sách/lưới (30–50ms mỗi mục). */
  item: 0.045,
  /** Không kéo dài quá: tối đa 10 mục được dồn nhịp, phần sau hiện cùng lúc. */
  maxItems: 10,
} as const;
