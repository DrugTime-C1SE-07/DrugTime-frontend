#!/usr/bin/env node
// Kiểm tĩnh giao diện Admin: contrast (WCAG 2.2 AA), trang trí có kiểm soát, cỡ chữ tối thiểu, bo góc,
// chuyển động (thuộc tính, thời lượng, vòng lặp, prefers-reduced-motion) và bóng đổ.
// Chạy: npm run audit:ui. Exit 1 khi có vi phạm. Test: scripts/audit-ui.test.mjs.
//
// Quy tắc theo quyết định D1 của task adhoc-20261208-admin-ui-redesign ("Clinical Tech" — Pulse):
// - Gradient, glow, backdrop-blur chỉ trên các bề mặt trang trí có tên trong danh sách cho phép.
// - Vào/ra tối đa 500ms; vẽ dữ liệu một lần tối đa 900ms; vòng lặp nền chỉ dùng keyframes có tên
//   trong LOOP_KEYFRAMES và phải có luật tắt trong @media (prefers-reduced-motion: reduce).
// - Keyframes chỉ đổi transform/opacity/filter/màu (và stroke-dashoffset của nét SVG).
// - Contrast AA, chữ ≥ 12px, card bo ≤ 20px.
// Giới hạn: màu có alpha được trộn trên nền trắng; nền kế thừa từ phần tử cha không được tính (dùng axe để kiểm phần đó).

import { existsSync, readFileSync, readdirSync, statSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const DEFAULT_ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
export const CSS_FILES = [
  "app/styles/tokens.css",
  "app/styles/base.css",
  "app/styles/login.css",
  "app/styles/shell.css",
  "app/styles/components.css",
  "app/styles/pages.css",
  "app/dashboard/scraper-logs/sync-logs.module.css",
];
const TSX_DIRS = ["app", "components"];

const TEXT_MIN = 4.5;
const NON_TEXT_MIN = 3;
const MIN_FONT_PX = 12;
const MAX_CARD_RADIUS_PX = 20;
const MAX_MOTION_MS = 500;
const MAX_DATA_MOTION_MS = 900;
// Keyframes vẽ dữ liệu (biểu đồ) được dài hơn, chỉ chạy một lần khi tải.
const DATA_KEYFRAMES = new Set(["chart-draw", "bar-rise"]);
// Vòng lặp được phép: nền chậm (ECG, sheen), chấm trạng thái, khung xương, và spinner tải.
const LOOP_KEYFRAMES = new Set(["ecg-trace", "sidebar-pulse", "sheen", "pulse-ring", "shimmer", "spin"]);
// spin là chỉ báo đang tải (thông tin thiết yếu): không bắt buộc luật tắt riêng; khối giảm chuyển động chung vẫn dừng nó.
const LOOP_OVERRIDE_EXEMPT = new Set(["spin"]);
// Thuộc tính keyframes được đổi (D1): transform/opacity/filter/màu; stroke-dashoffset để vẽ nét SVG.
const KEYFRAME_PROPS = /^(transform|opacity|filter|color|stroke-dashoffset)$/;
// Transition không được đổi thuộc tính bố cục.
const LAYOUT_PROPS = /^(all|width|height|min-|max-|top|left|right|bottom|inset|margin|padding|flex|grid|font-size|line-height)/;
// Bóng có blur > 0 trung tính (chênh RGB ≤ 40), trừ bóng phát sáng (blur ≥ 16px) trên bề mặt trang trí.
const MAX_SHADOW_CHROMA = 40;
const MIN_GLOW_BLUR_PX = 16;

// Bề mặt trang trí được phép dùng gradient / glow / backdrop-blur.
const GRADIENT_ALLOW =
  /\.(admin-login|login-scene|admin-sidebar|admin-topbar__sync-button|dashboard-action--primary|glow-card|modal-header|medication-pages|dashboard-kpi--featured|medication-sync-banner|interaction-guideline-card|skeleton)/;
const GLOW_ALLOW =
  /\.(admin-login|login-scene|admin-sidebar|admin-topbar__sync-button|dashboard-action|dashboard-kpi--featured|glow-card)/;
const BACKDROP_ALLOW = /^\.(modal-backdrop|admin-topbar|admin-login-card)$/;

// 9999px chỉ dành cho phần tử dạng viên/tròn, không cho nút, tab, input, link.
const PILL_ALLOW =
  /badge|pill|dot|tag|chip|avatar|status|ring|track|fill|progress|thumb|indicator|spinner|toggle|scrollbar|legend|summary|skeleton|session|notice|__sync\b|__total\b|__icon\b|-icon\b/;
const CARD_SELECTOR =
  /\.(dashboard-kpi|dashboard-panel|catalog-panel|medication-table-card|interaction-frame3-card|access-logs-filters-card|access-logs-error-banner|modal-dialog|toast-item|medication-sync-banner|interaction-guideline-card|sync-chart|sync-donut|state-block|live-picker|live-details|deletion-queue__status|admin-login-card|admin-sidebar__account|admin-notifications__panel)(?![\w-])/;

// Cặp token chữ/nền mà mọi trang dùng. [chữ, nền, ngưỡng, mô tả]
export const TOKEN_PAIRS = [
  // Vùng nội dung sáng
  ["--color-text", "--color-surface", TEXT_MIN, "chữ chính / card"],
  ["--color-text", "--color-shell", TEXT_MIN, "chữ chính / nền trang"],
  ["--color-secondary-text", "--color-surface", TEXT_MIN, "chữ phụ / card"],
  ["--color-secondary-text", "--color-shell", TEXT_MIN, "chữ phụ / nền trang"],
  ["--color-secondary-text", "--color-surface-muted", TEXT_MIN, "chữ phụ / đầu bảng"],
  ["--color-secondary-text", "--color-hover", TEXT_MIN, "chữ phụ / dòng hover"],
  ["--color-muted", "--color-surface", TEXT_MIN, "chữ mờ / card"],
  ["--color-muted", "--color-shell", TEXT_MIN, "chữ mờ / nền trang"],
  ["--color-muted", "--color-surface-muted", TEXT_MIN, "nhãn trục biểu đồ / nền biểu đồ"],
  ["--color-on-primary", "--color-primary", TEXT_MIN, "chữ trên nút primary (điểm đầu gradient)"],
  ["--color-on-primary", "--color-accent-strong", TEXT_MIN, "chữ trên nút primary (điểm cuối gradient)"],
  ["--color-on-primary", "--color-primary-strong", TEXT_MIN, "chữ trên nút primary (hover)"],
  ["--color-on-primary", "--color-danger", TEXT_MIN, "chữ trên nút xóa"],
  ["--color-on-primary", "--color-danger-dark", TEXT_MIN, "chữ trên nút xóa (hover)"],
  ["--color-primary", "--color-surface", TEXT_MIN, "link / card"],
  ["--color-primary", "--color-primary-soft", TEXT_MIN, "primary / nền nhạt"],
  ["--color-primary-strong", "--color-primary-soft", TEXT_MIN, "chip trang hiện tại"],
  ["--color-success", "--color-success-soft", TEXT_MIN, "badge thành công"],
  ["--color-danger", "--color-danger-soft", TEXT_MIN, "badge lỗi"],
  ["--color-danger", "--color-surface", TEXT_MIN, "chữ lỗi / card"],
  ["--color-warning", "--color-warning-soft", TEXT_MIN, "badge cảnh báo"],
  ["--color-info", "--color-info-soft", TEXT_MIN, "badge thông tin"],
  ["--color-neutral-badge", "--color-neutral-badge-soft", TEXT_MIN, "badge trung tính"],
  ["--color-accent-strong", "--color-surface", TEXT_MIN, "chữ accent / card"],
  ["--color-accent-strong", "--color-accent-soft", TEXT_MIN, "chữ accent / nền accent nhạt"],
  ["--color-accent-deep", "--color-accent-soft", TEXT_MIN, "hoạt chất đang chọn"],
  ["--sev-contraindicated-fg", "--sev-contraindicated-bg", TEXT_MIN, "severity chống chỉ định"],
  ["--sev-major-fg", "--sev-major-bg", TEXT_MIN, "severity major"],
  ["--sev-moderate-fg", "--sev-moderate-bg", TEXT_MIN, "severity moderate"],
  ["--sev-minor-fg", "--sev-minor-bg", TEXT_MIN, "severity minor"],
  ["--color-border-control", "--color-surface", NON_TEXT_MIN, "viền ô nhập / card"],
  ["--color-primary", "--color-surface", NON_TEXT_MIN, "focus ring / card"],
  ["--sev-contraindicated-dot", "--color-surface", NON_TEXT_MIN, "chấm severity chống chỉ định"],
  ["--sev-major-dot", "--color-surface", NON_TEXT_MIN, "chấm severity major"],
  ["--sev-moderate-dot", "--color-surface", NON_TEXT_MIN, "chấm severity moderate"],
  ["--sev-minor-dot", "--color-surface", NON_TEXT_MIN, "chấm severity minor"],
  ["--color-accent", "--color-surface", NON_TEXT_MIN, "nét accent / card"],
  ["--color-warning-icon", "--color-surface", NON_TEXT_MIN, "icon cảnh báo / card"],
  // Biểu đồ đồng bộ (nền surface-muted)
  ["--chart-line", "--color-surface-muted", NON_TEXT_MIN, "đường biểu đồ / nền biểu đồ"],
  ["--chart-error", "--color-surface-muted", NON_TEXT_MIN, "cột lỗi / nền biểu đồ"],
  ["--chart-success", "--color-surface-muted", NON_TEXT_MIN, "vòng thành công / nền"],
  ["--chart-running", "--color-surface-muted", NON_TEXT_MIN, "vòng đang chạy / nền"],
  ["--chart-success", "--color-border", NON_TEXT_MIN, "vòng thành công / rãnh vòng"],
  ["--chart-error", "--color-border", NON_TEXT_MIN, "vòng thất bại / rãnh vòng"],
  ["--color-on-primary", "--color-tooltip", TEXT_MIN, "chữ tooltip"],
  ["--color-tooltip-muted", "--color-tooltip", TEXT_MIN, "chữ phụ tooltip"],
  // Sidebar tối
  ["--color-sidebar-text", "--color-sidebar", TEXT_MIN, "chữ link / sidebar"],
  ["--color-sidebar-text", "--color-sidebar-deep", TEXT_MIN, "chữ link / chân sidebar"],
  ["--color-sidebar-muted", "--color-sidebar", TEXT_MIN, "chữ phụ / sidebar"],
  ["--color-sidebar-muted", "--color-sidebar-deep", TEXT_MIN, "chữ phụ / chân sidebar"],
  ["--color-on-primary", "--color-sidebar-hover", TEXT_MIN, "chữ / link sidebar hover"],
  ["--color-on-primary", "--color-sidebar-active", TEXT_MIN, "chữ / link sidebar đang chọn"],
  ["--color-accent-bright", "--color-sidebar", TEXT_MIN, "nhãn phiên bản / sidebar"],
  ["--color-cyan", "--color-sidebar-active", NON_TEXT_MIN, "vạch chỉ báo / link đang chọn"],
  ["--color-accent-bright", "--color-sidebar", NON_TEXT_MIN, "focus ring / sidebar"],
  ["--color-on-glow", "--color-cyan", TEXT_MIN, "icon thương hiệu / ô cyan"],
  // Thẻ KPI nổi bật (navy)
  ["--color-text-on-dark", "--color-navy-800", TEXT_MIN, "số KPI / thẻ nổi bật"],
  ["--color-muted-on-dark", "--color-navy-800", TEXT_MIN, "chữ phụ / thẻ nổi bật"],
  ["--color-muted-on-dark", "--color-navy-900", TEXT_MIN, "chữ phụ / chân thẻ nổi bật"],
  ["--color-accent-bright", "--color-navy-900", TEXT_MIN, "link / chân thẻ nổi bật"],
  ["--color-accent-bright", "--color-navy-700", TEXT_MIN, "link / chân thẻ nổi bật (hover)"],
  ["--color-cyan", "--color-navy-700", NON_TEXT_MIN, "icon / ô icon thẻ nổi bật"],
  // Login (Pulse): thẻ kính tính trên nền đặc --login-panel; chữ ngoài thẻ trên --login-bg
  ["--color-on-primary", "--login-panel", TEXT_MIN, "tiêu đề / thẻ Login"],
  ["--login-label", "--login-panel", TEXT_MIN, "nhãn ô / thẻ Login"],
  ["--login-text-muted", "--login-panel", TEXT_MIN, "chữ phụ / thẻ Login"],
  ["--login-text-subtle", "--login-panel", TEXT_MIN, "chân thẻ / thẻ Login"],
  ["--login-text-subtle", "--login-bg", TEXT_MIN, "chữ ngoài thẻ / nền Login"],
  ["--color-on-primary", "--login-field", TEXT_MIN, "chữ ô nhập / nền ô"],
  ["--color-on-primary", "--color-navy-700", TEXT_MIN, "nút hiện mật khẩu (hover)"],
  ["--login-text-subtle", "--login-field", TEXT_MIN, "placeholder / nền ô"],
  ["--login-field-border", "--login-panel", NON_TEXT_MIN, "viền ô / thẻ"],
  ["--login-field-border", "--login-field", NON_TEXT_MIN, "viền ô / nền ô"],
  ["--color-accent-bright", "--login-panel", NON_TEXT_MIN, "focus ring / thẻ"],
  ["--color-accent-bright", "--login-field", NON_TEXT_MIN, "focus ring / nền ô"],
  ["--color-on-glow", "--login-cta-start", TEXT_MIN, "chữ nút / đầu gradient nút Login"],
  ["--color-on-glow", "--login-cta-mid", TEXT_MIN, "chữ nút / giữa gradient nút Login"],
  ["--color-on-glow", "--login-cta-end", TEXT_MIN, "chữ nút / cuối gradient nút Login"],
  ["--login-error", "--login-panel", TEXT_MIN, "lỗi tại ô / thẻ"],
  ["--login-error", "--login-error-bg", TEXT_MIN, "hộp lỗi đăng nhập"],
  ["--login-warning", "--login-warning-bg", TEXT_MIN, "hộp khóa tạm thời"],
];

// Bốn mức severity phải khác nhau và khác màu primary.
const SEVERITY_BG = ["--sev-contraindicated-bg", "--sev-major-bg", "--sev-moderate-bg", "--sev-minor-bg"];
const PRIMARY_TOKENS = ["--color-primary", "--color-primary-strong", "--color-primary-soft"];
const VIDEO_FILES = /\.(mp4|webm|mov|m4v|ogv)$/i;

// ---------- Tiện ích thuần ----------

function maskComments(raw) {
  return raw.replace(/\/\*[\s\S]*?\*\//g, (m) => m.replace(/[^\n]/g, " "));
}

/** Khoảng [đầu, cuối) của mỗi khối khớp `opener` (kết thúc ở dấu `{`), tính theo cân bằng ngoặc. */
function blockRanges(text, opener) {
  const ranges = [];
  for (const m of text.matchAll(opener)) {
    let depth = 1;
    let i = m.index + m[0].length;
    while (depth > 0 && i < text.length) {
      if (text[i] === "{") depth++;
      if (text[i] === "}") depth--;
      i++;
    }
    ranges.push({ start: m.index, bodyStart: m.index + m[0].length, end: i, match: m });
  }
  return ranges;
}

// Tách danh sách theo dấu phẩy ở mức ngoài cùng (bỏ qua dấu phẩy trong cubic-bezier(), rgba(), var()).
function splitTopLevel(value) {
  const parts = [];
  let depth = 0;
  let cur = "";
  for (const ch of value) {
    if (ch === "(") depth++;
    if (ch === ")") depth--;
    if (ch === "," && depth === 0) {
      parts.push(cur.trim());
      cur = "";
    } else cur += ch;
  }
  if (cur.trim()) parts.push(cur.trim());
  return parts;
}

const normalizeSelector = (s) => s.replace(/\s+/g, " ").trim();

function walk(dir, pattern = /\.tsx$/) {
  if (!existsSync(dir)) return [];
  return readdirSync(dir).flatMap((name) => {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) return walk(p, pattern);
    return pattern.test(p) ? [p] : [];
  });
}

function luminance(rgb) {
  const [r, g, b] = rgb.map((c) => {
    const s = c / 255;
    return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

function flatten([r, g, b, a], under = [255, 255, 255]) {
  return [r, g, b].map((c, i) => Math.round(c * a + under[i] * (1 - a)));
}

function contrast(fg, bg) {
  const bgFlat = flatten(bg);
  const fgFlat = flatten(fg, bgFlat);
  const [hi, lo] = [luminance(fgFlat), luminance(bgFlat)].sort((x, y) => y - x);
  return (hi + 0.05) / (lo + 0.05);
}

// ---------- Kiểm tra ----------

/**
 * Chạy toàn bộ kiểm tra và trả về danh sách vi phạm dạng "[nhóm] thông điệp".
 * @param {{ root?: string, cssFiles?: string[], tsxDirs?: string[], tokenPairs?: typeof TOKEN_PAIRS }} [options]
 */
export function audit({ root = DEFAULT_ROOT, cssFiles = CSS_FILES, tsxDirs = TSX_DIRS, tokenPairs = TOKEN_PAIRS } = {}) {
  const violations = [];
  const fail = (group, msg) => violations.push(`[${group}] ${msg}`);
  const sources = cssFiles.map((file) => ({ file, text: maskComments(readFileSync(join(root, file), "utf8")) }));

  // Rule thường (ngoài @keyframes), kèm cờ "nằm trong khối giảm chuyển động".
  const rules = [];
  const keyframes = [];
  for (const { file, text } of sources) {
    const reduced = blockRanges(text, /@media\s*\(\s*prefers-reduced-motion:\s*reduce\s*\)\s*\{/g);
    const frames = blockRanges(text, /@keyframes\s+([\w-]+)\s*\{/g);
    for (const f of frames) {
      const props = [...text.slice(f.bodyStart, f.end - 1).matchAll(/([a-z-]+)\s*:/g)].map((m) => m[1]);
      keyframes.push({ file, name: f.match[1], line: text.slice(0, f.start).split("\n").length, props });
    }
    const re = /([^{}]+)\{([^{}]*)\}/g;
    let m;
    while ((m = re.exec(text))) {
      if (frames.some((f) => m.index >= f.bodyStart && m.index < f.end)) continue;
      const selector = m[1].replace(/^[\s\S]*;/, "").trim();
      const decls = {};
      for (const d of m[2].split(";")) {
        const i = d.indexOf(":");
        if (i > 0) decls[d.slice(0, i).trim()] = d.slice(i + 1).trim();
      }
      const start = m.index + m[1].length - m[1].replace(/^[\s\S]*;/, "").trimStart().length;
      const line = text.slice(0, start).split("\n").length;
      const reducedMotion = reduced.some((r) => m.index > r.start && m.index < r.end);
      rules.push({ file, line, selector, decls, reducedMotion });
    }
  }

  const tokens = {};
  for (const r of rules) {
    if (r.selector !== ":root") continue;
    for (const [k, v] of Object.entries(r.decls)) if (k.startsWith("--")) tokens[k] = v;
  }

  function parseColor(value, depth = 0) {
    if (!value || depth > 8) return null;
    const v = value.trim().replace(/\s*!important$/, "");
    const varM = v.match(/^var\((--[\w-]+)(?:\s*,\s*(.+))?\)$/);
    if (varM) return parseColor(tokens[varM[1]] ?? varM[2], depth + 1);
    if (/^(#fff|white)$/i.test(v)) return [255, 255, 255, 1];
    let m = v.match(/^#([0-9a-f]{3})$/i);
    if (m) return [...m[1]].map((c) => parseInt(c + c, 16)).concat(1);
    m = v.match(/^#([0-9a-f]{6})([0-9a-f]{2})?$/i);
    if (m) {
      const n = m[1];
      return [0, 2, 4].map((i) => parseInt(n.slice(i, i + 2), 16)).concat(m[2] ? parseInt(m[2], 16) / 255 : 1);
    }
    m = v.match(/^rgba?\(\s*(\d+)[,\s]+(\d+)[,\s]+(\d+)(?:\s*[,/]\s*([\d.]+%?))?\s*\)$/);
    if (m) {
      const a = m[4] === undefined ? 1 : m[4].endsWith("%") ? parseFloat(m[4]) / 100 : parseFloat(m[4]);
      return [+m[1], +m[2], +m[3], a];
    }
    return null;
  }

  const hex = (c) => (c ? "#" + flatten(c).map((x) => x.toString(16).padStart(2, "0")).join("") : "?");
  const where = (r) => `${r.file}:${r.line} ${normalizeSelector(r.selector).slice(0, 90)}`;

  function msOf(token) {
    const varM = token.match(/^var\((--[\w-]+)/);
    const v = varM ? tokens[varM[1]] ?? "" : token;
    const m = v.trim().match(/^([\d.]+)(ms|s)$/);
    return m ? parseFloat(m[1]) * (m[2] === "s" ? 1000 : 1) : null;
  }

  function pxOf(value) {
    if (!value) return null;
    const v = value.replace(/\s*!important$/, "").trim();
    const varM = v.match(/^var\((--[\w-]+)/);
    if (varM) return pxOf(tokens[varM[1]]);
    const m = v.match(/^([\d.]+)px$/);
    return m ? parseFloat(m[1]) : null;
  }

  // Token
  for (const [fgT, bgT, min, label] of tokenPairs) {
    const fg = parseColor(`var(${fgT})`);
    const bg = parseColor(`var(${bgT})`);
    if (!fg || !bg) {
      fail("token", `thiếu token ${!fg ? fgT : bgT} (${label})`);
      continue;
    }
    const ratio = contrast(fg, bg);
    if (ratio < min) fail("token", `${label}: ${fgT} ${hex(fg)} / ${bgT} ${hex(bg)} = ${ratio.toFixed(2)} < ${min}`);
  }
  if (tokenPairs.length) {
    const sev = SEVERITY_BG.map((t) => hex(parseColor(`var(${t})`)));
    if (new Set(sev).size !== sev.length) fail("token", `4 mức severity phải có 4 màu nền khác nhau: ${sev.join(", ")}`);
    const primary = PRIMARY_TOKENS.map((t) => hex(parseColor(`var(${t})`)));
    for (const [i, c] of sev.entries()) {
      if (primary.includes(c)) fail("token", `${SEVERITY_BG[i]} trùng màu primary ${c}`);
    }
  }
  for (const r of rules) {
    if (!/^\.admin-theme$/.test(r.selector)) continue;
    for (const k of Object.keys(r.decls)) {
      if (/^--(color-|dt-|severity-|sev-)/.test(k)) fail("token", `${where(r)} định nghĩa lại ${k}; token màu chỉ khai báo ở :root`);
    }
  }

  // Contrast trong cùng rule
  for (const r of rules) {
    const fg = parseColor(r.decls.color);
    const bg = parseColor(r.decls["background-color"] ?? r.decls.background);
    if (!fg || !bg || bg[3] === 0) continue;
    const size = pxOf(r.decls["font-size"]) ?? 0;
    const bold = /^(bold|[6-9]00)$/.test(r.decls["font-weight"] ?? "");
    const large = size >= 24 || (bold && size >= 18.66);
    const min = large ? NON_TEXT_MIN : TEXT_MIN;
    const ratio = contrast(fg, bg);
    if (ratio < min) fail("contrast", `${where(r)}: ${hex(fg)} / ${hex(bg)} = ${ratio.toFixed(2)} < ${min}`);
  }

  // Rule chỉ khai báo màu chữ: giả định nằm trên card trắng. Chữ sáng (lum > 0.4) được bỏ qua vì nó chủ ý nằm trên nền tối.
  const surface = parseColor("var(--color-surface)") ?? [255, 255, 255, 1];
  for (const r of rules) {
    if (r.decls["background-color"] || r.decls.background || r.selector === ":root") continue;
    const fg = parseColor(r.decls.color);
    if (!fg || luminance(flatten(fg)) > 0.4) continue;
    const ratio = contrast(fg, surface);
    if (ratio < TEXT_MIN) fail("contrast", `${where(r)}: ${hex(fg)} / card ${hex(surface)} = ${ratio.toFixed(2)} < ${TEXT_MIN}`);
  }

  // Trang trí có kiểm soát
  for (const r of rules) {
    const body = Object.entries(r.decls).map(([k, v]) => `${k}: ${v}`).join("; ");
    const visual = Object.entries(r.decls)
      .filter(([k]) => !/mask/.test(k))
      .map(([, v]) => v)
      .join("; ");
    if (/gradient\(/.test(visual) && !GRADIENT_ALLOW.test(r.selector)) fail("pattern", `${where(r)}: gradient ngoài bề mặt trang trí`);
    if (/(^|;\s*)(-webkit-)?backdrop-filter/.test(body)) {
      const parts = r.selector.split(",").map(normalizeSelector);
      if (!parts.every((p) => BACKDROP_ALLOW.test(p))) fail("pattern", `${where(r)}: backdrop-filter ngoài modal/topbar/thẻ Login`);
    }
    if (/#2563eb|rgba\(\s*37\s*,\s*99\s*,\s*235/i.test(body)) fail("pattern", `${where(r)}: màu Tailwind #2563eb`);
  }

  // Cỡ chữ
  for (const r of rules) {
    const px = pxOf(r.decls["font-size"]);
    if (px !== null && px < MIN_FONT_PX) fail("font-size", `${where(r)}: ${px}px < ${MIN_FONT_PX}px`);
  }
  const tsxFiles = tsxDirs.flatMap((d) => walk(join(root, d)));
  for (const file of tsxFiles) {
    const src = readFileSync(file, "utf8");
    for (const m of src.matchAll(/fontSize:\s*["']?([\d.]+)(px)?["']?/g)) {
      const px = parseFloat(m[1]);
      if (px < MIN_FONT_PX) {
        const line = src.slice(0, m.index).split("\n").length;
        fail("font-size", `${relative(root, file)}:${line}: inline fontSize ${px} < ${MIN_FONT_PX}`);
      }
    }
  }

  // Bo góc
  for (const r of rules) {
    const radius = r.decls["border-radius"];
    if (!radius) continue;
    const px = pxOf(radius.split(/\s+/)[0]);
    const isPill = px !== null && px >= 999;
    const last = r.selector.split(",").map((s) => s.trim().split(/\s+/).pop());
    // Phần tử vuông (width = height) bo 9999px là hình tròn (chấm, avatar), không phải nút dạng viên.
    const isCircle = r.decls.width !== undefined && r.decls.width === r.decls.height;
    if (isPill && !isCircle && !last.every((s) => PILL_ALLOW.test(s)))
      fail("radius", `${where(r)}: 9999px chỉ dành cho badge/chip/chấm tròn`);
    if (!isPill && px !== null && px > MAX_CARD_RADIUS_PX && CARD_SELECTOR.test(r.selector))
      fail("radius", `${where(r)}: card bo ${px}px > ${MAX_CARD_RADIUS_PX}px`);
  }

  // Chuyển động
  const reducedOff = new Set();
  for (const r of rules) {
    if (!r.reducedMotion || !/^none\b/.test(r.decls.animation ?? r.decls["animation-name"] ?? "")) continue;
    for (const part of r.selector.split(",")) reducedOff.add(normalizeSelector(part));
  }
  for (const k of keyframes) {
    const bad = [...new Set(k.props.filter((p) => !KEYFRAME_PROPS.test(p)))];
    if (bad.length) fail("motion", `${k.file}:${k.line} @keyframes ${k.name} đổi ${bad.join(", ")} (chỉ transform/opacity/filter/màu)`);
  }
  for (const r of rules) {
    if (r.reducedMotion) continue;
    for (const layer of splitTopLevel((r.decls.transition ?? "").replace(/\s*!important$/, ""))) {
      const words = layer.split(/\s+(?![^(]*\))/);
      const prop = words.find((w) => /^[a-z-]+$/.test(w) && !/^(ease|linear|step)/.test(w)) ?? "all";
      if (LAYOUT_PROPS.test(prop)) fail("motion", `${where(r)}: transition "${prop}" (không đổi thuộc tính bố cục)`);
      const dur = words.map(msOf).find((x) => x !== null);
      if (dur !== undefined && dur > MAX_MOTION_MS) fail("motion", `${where(r)}: transition ${dur}ms > ${MAX_MOTION_MS}ms`);
    }
    const prop = r.decls["transition-property"];
    if (prop && splitTopLevel(prop).some((p) => LAYOUT_PROPS.test(p)))
      fail("motion", `${where(r)}: transition-property "${prop}"`);
    for (const layer of splitTopLevel((r.decls.animation ?? "").replace(/\s*!important$/, ""))) {
      const words = layer.split(/\s+(?![^(]*\))/);
      const name = words.find(
        (w) =>
          /^[a-zA-Z][\w-]*$/.test(w) &&
          !/^(ease|linear|step|infinite|both|forwards|backwards|none|normal|reverse|alternate|running|paused)/.test(w),
      );
      if (!name) continue;
      const dur = words.map(msOf).find((x) => x !== null);
      const infinite = words.includes("infinite");
      if (infinite) {
        if (!LOOP_KEYFRAMES.has(name)) {
          fail("motion", `${where(r)}: animation ${name} lặp vô hạn (chỉ ${[...LOOP_KEYFRAMES].join(", ")})`);
        } else if (!LOOP_OVERRIDE_EXEMPT.has(name)) {
          const missing = r.selector.split(",").map(normalizeSelector).filter((s) => !reducedOff.has(s));
          if (missing.length) fail("motion", `${where(r)}: vòng lặp ${name} thiếu "animation: none" trong khối giảm chuyển động cho ${missing.join(", ")}`);
        }
        continue;
      }
      const limit = DATA_KEYFRAMES.has(name) ? MAX_DATA_MOTION_MS : MAX_MOTION_MS;
      if (dur !== undefined && dur > limit) fail("motion", `${where(r)}: animation ${name} ${dur}ms > ${limit}ms`);
    }
  }
  const reducedBody = sources
    .map(({ text }) => blockRanges(text, /@media\s*\(\s*prefers-reduced-motion:\s*reduce\s*\)\s*\{/g).map((b) => text.slice(b.start, b.end)).join("\n"))
    .join("\n");
  if (!/animation-duration/.test(reducedBody) || !/transition-duration/.test(reducedBody))
    fail("motion", "thiếu @media (prefers-reduced-motion: reduce) đặt animation-duration và transition-duration");

  // Bóng đổ
  for (const r of rules) {
    const shadow = r.decls["box-shadow"];
    if (!shadow || shadow === "none") continue;
    for (const layer of splitTopLevel(shadow.replace(/\s*!important$/, ""))) {
      const lengths = layer.match(/-?[\d.]+px|(?<![\w.])0(?![\w.%])/g) ?? [];
      const blur = lengths.length >= 3 ? parseFloat(lengths[2]) : 0;
      const colorToken = layer.match(/(rgba?\([^)]*\)|#[0-9a-f]{3,8}\b|var\(--[\w-]+\))/i)?.[1];
      const color = parseColor(colorToken);
      if (!color || blur <= 0) continue;
      const chroma = Math.max(...color.slice(0, 3)) - Math.min(...color.slice(0, 3));
      if (chroma <= MAX_SHADOW_CHROMA) continue;
      if (!GLOW_ALLOW.test(r.selector)) fail("shadow", `${where(r)}: bóng màu ${colorToken} ngoài bề mặt trang trí`);
      else if (blur < MIN_GLOW_BLUR_PX) fail("shadow", `${where(r)}: bóng phát sáng blur ${blur}px < ${MIN_GLOW_BLUR_PX}px`);
    }
  }

  // Login: không còn video nền, không còn luồng quên mật khẩu
  for (const file of walk(join(root, "public"), VIDEO_FILES)) {
    fail("media", `${relative(root, file).replace(/\\/g, "/")}: không phục vụ video trong public/ (Login không còn video nền)`);
  }
  for (const file of tsxFiles) {
    const src = readFileSync(file, "utf8");
    const i = src.search(/<video\b|LoginBackground/);
    if (i >= 0) fail("media", `${relative(root, file)}:${src.slice(0, i).split("\n").length}: còn video nền`);
    const b = src.indexOf("dashboard-breadcrumb");
    if (b >= 0) fail("breadcrumb", `${relative(root, file)}:${src.slice(0, b).split("\n").length}: còn breadcrumb`);
  }
  const loginFiles = [...walk(join(root, "components/auth")), ...cssFiles.map((f) => join(root, f))];
  for (const file of loginFiles) {
    const src = readFileSync(file, "utf8");
    const m = src.match(/forgot/i);
    if (m) fail("login", `${relative(root, file)}:${src.slice(0, m.index).split("\n").length}: còn mã quên mật khẩu`);
  }

  return { violations, ruleCount: rules.length, tokenPairCount: tokenPairs.length };
}

function main() {
  const { violations, ruleCount, tokenPairCount } = audit();
  if (violations.length) {
    const groups = {};
    for (const v of violations) groups[v.slice(1, v.indexOf("]"))] = (groups[v.slice(1, v.indexOf("]"))] ?? 0) + 1;
    console.log(violations.join("\n"));
    console.log(`\naudit-ui: ${violations.length} vi phạm (${Object.entries(groups).map(([g, n]) => `${g} ${n}`).join(", ")})`);
    process.exit(1);
  }
  console.log(`audit-ui: OK (${tokenPairCount} cặp token, ${ruleCount} rule CSS)`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) main();
