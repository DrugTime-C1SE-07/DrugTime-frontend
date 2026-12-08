"use client";

import React, { useEffect, useRef, ReactNode } from "react";
import { AnimatePresence, motion } from "motion/react";
import { X, type LucideIcon } from "lucide-react";

import { blur, scale, spring, transition } from "@/lib/motion/tokens";

export interface ModalProps {
  isOpen: boolean;
  onClose: () => void;
  title: string;
  subtitle?: string;
  children: ReactNode;
  footer?: ReactNode;
  size?: "sm" | "md" | "lg" | "xl";
  /** "drawer": tấm trượt từ cạnh phải, cao hết màn hình. */
  variant?: "center" | "drawer";
  closeOnBackdropClick?: boolean;
  /** Icon chủ đề ở đầu hộp thoại. */
  icon?: LucideIcon;
  /** "danger": hộp xác nhận thao tác phá hủy (icon và vạch nhấn màu đỏ). */
  tone?: "default" | "danger";
}

const dialogMotion = {
  center: {
    initial: { opacity: 0, scale: scale.dialog, filter: blur.surface },
    animate: { opacity: 1, scale: 1, filter: blur.none, transition: spring.dialog },
    exit: { opacity: 0, scale: scale.dialog, filter: blur.surface, transition: transition.dismiss },
  },
  drawer: {
    initial: { x: "100%" },
    animate: { x: 0, transition: transition.sheet },
    exit: { x: "100%", transition: transition.sheetOut },
  },
} as const;

export function Modal({ isOpen, onClose, title, subtitle, children, footer, size = "md", variant = "center", closeOnBackdropClick = true, icon: Icon, tone = "default" }: ModalProps) {
  const modalRef = useRef<HTMLDivElement>(null);
  const previousFocusRef = useRef<HTMLElement | null>(null);
  // Nội dung của lần render cuối khi còn mở: trang thường xóa dữ liệu đang chọn cùng lúc đóng,
  // nên trong lúc chạy hiệu ứng đóng vẫn hiện nội dung cũ thay vì ô trống.
  const lastOpenContent = useRef({ title, subtitle, children, footer });
  if (isOpen) lastOpenContent.current = { title, subtitle, children, footer };
  const content = isOpen ? { title, subtitle, children, footer } : lastOpenContent.current;

  useEffect(() => {
    if (!isOpen) return;
    previousFocusRef.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    modalRef.current?.focus();
    const originalOverflow = document.body.style.overflow;
    document.body.style.overflow = "hidden";
    return () => {
      document.body.style.overflow = originalOverflow;
      previousFocusRef.current?.focus();
    };
  }, [isOpen]);

  const trapFocus = (event: React.KeyboardEvent<HTMLDivElement>) => {
    if (event.key === "Escape") { onClose(); return; }
    if (event.key !== "Tab") return;
    const focusable = modalRef.current?.querySelectorAll<HTMLElement>('button:not([disabled]), [href], input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])');
    if (!focusable?.length) { event.preventDefault(); return; }
    const first = focusable[0];
    const last = focusable[focusable.length - 1];
    if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last.focus(); }
    else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
  };

  const dialog = dialogMotion[variant];
  return (
    <AnimatePresence>
      {isOpen ? (
        <motion.div
          key="modal-backdrop"
          className={`modal-backdrop modal-backdrop--${variant}`}
          role="presentation"
          initial={{ opacity: 0 }}
          animate={{ opacity: 1, transition: transition.overlay }}
          exit={{ opacity: 0, transition: transition.dismiss }}
          onMouseDown={(event) => { if (closeOnBackdropClick && event.target === event.currentTarget) onClose(); }}
        >
          <motion.div
            className={`modal-dialog modal-dialog--${size} modal-dialog--${variant} modal-dialog--tone-${tone}`}
            role="dialog"
            aria-modal="true"
            aria-labelledby="modal-title"
            ref={modalRef}
            tabIndex={-1}
            onKeyDown={trapFocus}
            initial={dialog.initial}
            animate={dialog.animate}
            exit={dialog.exit}
          >
            <header className="modal-header">{Icon ? <span className="modal-header__icon" aria-hidden="true"><Icon size={20} strokeWidth={2.2} /></span> : null}<div className="modal-header__text"><h2 id="modal-title" className="modal-title">{content.title}</h2>{content.subtitle ? <p className="modal-subtitle">{content.subtitle}</p> : null}</div><button type="button" className="modal-close-btn" onClick={onClose} aria-label="Đóng cửa sổ"><X size={20} strokeWidth={2.2} /></button></header>
            <div className="modal-body">{content.children}</div>
            {content.footer ? <footer className="modal-footer">{content.footer}</footer> : null}
          </motion.div>
        </motion.div>
      ) : null}
    </AnimatePresence>
  );
}
