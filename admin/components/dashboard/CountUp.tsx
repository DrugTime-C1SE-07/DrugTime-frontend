"use client";

import { useEffect, useRef } from "react";
import { animate, useReducedMotion } from "motion/react";

import { spring } from "../../lib/motion/tokens";

type CountUpProps = {
  /** Số đã định dạng, ví dụ "14.850"; dấu phân cách và tiền tố/hậu tố được giữ nguyên. */
  value: string;
};

const PATTERN = /^(\D*)([\d.,]+)(\D*)$/;

/**
 * Tách số đã định dạng, nhận cả kiểu vi-VN ("14.850", "98,7") lẫn en-US ("14,850", "98.7").
 * Dấu cuối cùng theo sau bởi đúng 3 chữ số là phân cách hàng nghìn; 1–2 chữ số là phần thập phân.
 */
function parse(value: string) {
  const match = value.match(PATTERN);
  if (!match) return null;
  const [, prefix, digits, suffix] = match;
  const last = digits.match(/([.,])(\d+)$/);
  const isDecimal = Boolean(last && last[2].length < 3);
  const decimals = isDecimal && last ? last[2].length : 0;
  const integerPart = isDecimal && last ? digits.slice(0, -last[0].length) : digits;
  const target = Number(`${integerPart.replace(/[.,]/g, "")}${decimals && last ? `.${last[2]}` : ""}`);
  if (!Number.isFinite(target)) return null;
  const separator = last?.[1];
  const locale = separator === undefined ? "vi-VN" : (separator === ",") === isDecimal ? "vi-VN" : "en-US";
  return { prefix, suffix, target, decimals, locale };
}

/**
 * Số KPI đếm từ 0 lên một lần khi tải, theo lò xo spring.number. Server render giá trị cuối
 * (đúng khi không có JS); bỏ qua hiệu ứng khi người dùng bật prefers-reduced-motion.
 * Ghi thẳng vào DOM thay vì setState để không render lại React mỗi khung hình.
 */
export default function CountUp({ value }: CountUpProps) {
  const ref = useRef<HTMLSpanElement>(null);
  const reduceMotion = useReducedMotion();

  useEffect(() => {
    const node = ref.current;
    const parsed = parse(value);
    if (!node || !parsed || reduceMotion) return;
    const { prefix, suffix, target, decimals, locale } = parsed;
    const format = (n: number) =>
      `${prefix}${n.toLocaleString(locale, { minimumFractionDigits: decimals, maximumFractionDigits: decimals })}${suffix}`;
    node.textContent = format(0);
    const controls = animate(0, target, {
      ...spring.number,
      onUpdate: (latest) => { node.textContent = format(latest); },
      onComplete: () => { node.textContent = value; },
    });
    return () => {
      controls.stop();
      node.textContent = value;
    };
  }, [value, reduceMotion]);

  // Trình đọc màn hình chỉ đọc giá trị cuối, không đọc các số trung gian.
  return (
    <span className="count-up">
      <span aria-hidden="true" ref={ref}>{value}</span>
      <span className="visually-hidden">{value}</span>
    </span>
  );
}
