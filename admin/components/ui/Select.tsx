"use client";

import { AnimatePresence, motion } from "motion/react";
import { Check, ChevronDown } from "lucide-react";
import { useCallback, useEffect, useId, useLayoutEffect, useRef, useState, type KeyboardEvent } from "react";
import { createPortal } from "react-dom";
import { spring, transition } from "../../lib/motion/tokens";

export type SelectOption = { value: string; label: string };

type Props = {
  options: SelectOption[];
  /** Chế độ có kiểm soát. */
  value?: string;
  /** Chế độ không kiểm soát (form GET của trang server). */
  defaultValue?: string;
  onChange?: (value: string) => void;
  /** Có `name` thì kèm một input ẩn để form gửi giá trị như `<select>`. */
  name?: string;
  disabled?: boolean;
  className?: string;
  "aria-label"?: string;
  "aria-labelledby"?: string;
};

type Position = { left: number; width: number; top?: number; bottom?: number; maxHeight: number };

const GAP = 6;
const MAX_LIST = 288;

/**
 * Hộp chọn thay `<select>`: nút kích hoạt role="combobox" giữ focus, danh sách role="listbox"
 * vẽ qua portal (không bị modal hay bảng cắt), điều khiển bằng aria-activedescendant.
 * Phím: ↑/↓ mở và di chuyển, Home/End, Enter/Space chọn, Esc/Tab đóng, gõ chữ để nhảy tới mục.
 */
export function Select({ options, value, defaultValue, onChange, name, disabled, className, ...aria }: Props) {
  const [inner, setInner] = useState(defaultValue ?? options[0]?.value ?? "");
  const current = value ?? inner;
  const [open, setOpen] = useState(false);
  const [active, setActive] = useState(0);
  const [position, setPosition] = useState<Position | null>(null);
  const triggerRef = useRef<HTMLButtonElement>(null);
  const listRef = useRef<HTMLUListElement>(null);
  const typed = useRef({ text: "", at: 0 });
  const id = useId();
  const listId = `${id}-list`;
  const selectedIndex = Math.max(0, options.findIndex(option => option.value === current));
  const selected = options[selectedIndex];

  const place = useCallback(() => {
    const rect = triggerRef.current?.getBoundingClientRect();
    if (!rect) return;
    const below = window.innerHeight - rect.bottom - GAP * 2;
    const above = rect.top - GAP * 2;
    const flip = below < Math.min(MAX_LIST, 180) && above > below;
    setPosition({
      left: rect.left,
      width: rect.width,
      ...(flip ? { bottom: window.innerHeight - rect.top + GAP } : { top: rect.bottom + GAP }),
      maxHeight: Math.min(MAX_LIST, flip ? above : below),
    });
  }, []);

  useLayoutEffect(() => { if (open) place(); }, [open, place]);

  useEffect(() => {
    if (!open) return;
    const onPointer = (event: PointerEvent) => {
      const target = event.target as Node;
      if (!triggerRef.current?.contains(target) && !listRef.current?.contains(target)) setOpen(false);
    };
    window.addEventListener("pointerdown", onPointer, true);
    window.addEventListener("resize", place);
    window.addEventListener("scroll", place, true);
    return () => {
      window.removeEventListener("pointerdown", onPointer, true);
      window.removeEventListener("resize", place);
      window.removeEventListener("scroll", place, true);
    };
  }, [open, place]);

  useEffect(() => {
    if (open) listRef.current?.querySelector<HTMLElement>(`[data-index="${active}"]`)?.scrollIntoView({ block: "nearest" });
  }, [open, active]);

  const show = (index = selectedIndex) => { if (disabled) return; setActive(index); setOpen(true); };
  const choose = (index: number) => {
    const option = options[index];
    setOpen(false);
    if (!option) return;
    if (value === undefined) setInner(option.value);
    if (option.value !== current) onChange?.(option.value);
  };

  const onKeyDown = (event: KeyboardEvent<HTMLButtonElement>) => {
    const last = options.length - 1;
    switch (event.key) {
      case "ArrowDown":
      case "ArrowUp": {
        event.preventDefault();
        if (!open) { show(); return; }
        setActive(index => Math.min(last, Math.max(0, index + (event.key === "ArrowDown" ? 1 : -1))));
        return;
      }
      case "Home": case "End":
        if (!open) return;
        event.preventDefault(); setActive(event.key === "Home" ? 0 : last); return;
      case "Enter": case " ":
        event.preventDefault();
        if (open) choose(active); else show();
        return;
      case "Escape":
        if (!open) return;
        event.preventDefault(); event.stopPropagation(); setOpen(false); return;
      case "Tab":
        if (open) setOpen(false);
        return;
      default:
        if (event.key.length === 1 && !event.ctrlKey && !event.metaKey && !event.altKey) {
          const now = Date.now();
          typed.current = { text: (now - typed.current.at > 700 ? "" : typed.current.text) + event.key.toLocaleLowerCase("vi"), at: now };
          const start = open ? active : selectedIndex;
          const order = options.map((_, offset) => (start + offset + (typed.current.text.length === 1 ? 1 : 0)) % options.length);
          const hit = order.find(index => options[index].label.toLocaleLowerCase("vi").startsWith(typed.current.text));
          if (hit === undefined) return;
          if (open) setActive(hit); else choose(hit);
        }
    }
  };

  return <>
    <button
      ref={triggerRef}
      type="button"
      role="combobox"
      className={`ui-select${className ? ` ${className}` : ""}`}
      aria-haspopup="listbox"
      aria-expanded={open}
      aria-controls={open ? listId : undefined}
      aria-activedescendant={open ? `${id}-opt-${active}` : undefined}
      disabled={disabled}
      onClick={() => (open ? setOpen(false) : show())}
      onKeyDown={onKeyDown}
      {...aria}
    >
      <span className="ui-select__value">{selected?.label ?? ""}</span>
      <ChevronDown className="ui-select__chevron" size={16} strokeWidth={2.2} aria-hidden="true" />
    </button>
    {name !== undefined && <input type="hidden" name={name} value={current} />}
    {typeof document !== "undefined" && createPortal(
      <AnimatePresence>
        {open && position && (
          <motion.ul
            ref={listRef}
            id={listId}
            role="listbox"
            className="ui-select__list"
            aria-label={aria["aria-label"]}
            aria-labelledby={aria["aria-labelledby"]}
            style={{ left: position.left, minWidth: position.width, top: position.top, bottom: position.bottom, maxHeight: position.maxHeight, transformOrigin: position.bottom === undefined ? "top center" : "bottom center" }}
            initial={{ opacity: 0, scale: 0.96, y: position.bottom === undefined ? -4 : 4 }}
            animate={{ opacity: 1, scale: 1, y: 0, transition: spring.pop }}
            exit={{ opacity: 0, scale: 0.98, transition: transition.dismiss }}
            onMouseDown={event => event.preventDefault()}
          >
            {options.map((option, index) => (
              <li
                key={option.value}
                id={`${id}-opt-${index}`}
                data-index={index}
                role="option"
                aria-selected={index === selectedIndex}
                className="ui-select__option"
                data-active={index === active || undefined}
                onPointerMove={() => setActive(index)}
                onClick={() => choose(index)}
              >
                <span>{option.label}</span>
                {index === selectedIndex && <Check size={16} strokeWidth={2.4} aria-hidden="true" />}
              </li>
            ))}
          </motion.ul>
        )}
      </AnimatePresence>,
      document.body,
    )}
  </>;
}
