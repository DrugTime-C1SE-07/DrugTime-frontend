import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";

import { audit } from "./audit-ui.mjs";

function fixture(files) {
  const root = mkdtempSync(join(tmpdir(), "audit-ui-"));
  for (const [path, content] of Object.entries(files)) {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), content);
  }
  return root;
}

const REDUCED = `@media (prefers-reduced-motion: reduce) {
  * { animation-duration: 0.01ms !important; transition-duration: 0.01ms !important; }
}
`;

function run(css, extra = {}) {
  const root = fixture({ "styles.css": `:root { --color-surface: #ffffff; }\n${css}\n${REDUCED}`, ...extra });
  try {
    return audit({ root, cssFiles: ["styles.css"], tokenPairs: [] }).violations;
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
}

const groups = (violations) => violations.map((v) => v.slice(1, v.indexOf("]")));

test("the admin stylesheets pass the D1 rules", () => {
  assert.deepEqual(audit().violations, []);
});

test("clean decorative CSS passes", () => {
  assert.deepEqual(run(`
.glow-card::before { background: linear-gradient(90deg, #000, #fff); }
.admin-topbar { backdrop-filter: blur(14px); }
.rise { animation: rise-in 300ms ease both; }
.dot { animation: pulse-ring 2s ease infinite; }
@media (prefers-reduced-motion: reduce) { .dot { animation: none; } }
@keyframes rise-in { from { opacity: 0; transform: translateY(8px); } }
@keyframes pulse-ring { 50% { opacity: 0.5; transform: scale(0.8); } }
`), []);
});

test("gradient, blur and coloured shadow outside decorative surfaces are reported", () => {
  const found = run(`
.data-table { background: linear-gradient(90deg, #000, #fff); }
.data-table__head { backdrop-filter: blur(4px); }
.data-table__row { box-shadow: 0 4px 20px rgba(220, 20, 60, 0.6); }
.admin-sidebar__glow { box-shadow: 0 0 8px rgba(34, 211, 238, 0.5); }
`);
  assert.equal(found.filter((v) => v.includes("gradient")).length, 1);
  assert.equal(found.filter((v) => v.includes("backdrop-filter")).length, 1);
  assert.equal(found.filter((v) => v.includes("bóng màu")).length, 1);
  assert.equal(found.filter((v) => v.includes("blur 8px")).length, 1);
});

test("motion limits: duration, unknown loops, missing reduced-motion override, layout keyframes", () => {
  const found = run(`
.slow { transition: transform 600ms ease; }
.chart { animation: chart-draw 900ms ease both; }
.too-slow-chart { animation: chart-draw 1200ms ease both; }
.spinner-like { animation: wobble 1s linear infinite; }
.dot { animation: pulse-ring 2s ease infinite; }
.loader { animation: spin 900ms linear infinite; }
.grow { animation: grow 300ms ease both; }
@keyframes grow { from { width: 0; } }
`);
  assert.ok(found.some((v) => v.includes("transition 600ms > 500ms")));
  assert.ok(!found.some((v) => v.includes(".chart:") || v.includes(".chart ")));
  assert.ok(found.some((v) => v.includes("chart-draw 1200ms > 900ms")));
  assert.ok(found.some((v) => v.includes("wobble lặp vô hạn")));
  assert.ok(found.some((v) => v.includes("pulse-ring thiếu")));
  assert.ok(!found.some((v) => v.includes(".loader")), "spin is an exempt loading indicator");
  assert.ok(found.some((v) => v.includes("@keyframes grow đổi width")));
});

test("missing global reduced-motion block is reported", () => {
  const root = fixture({ "styles.css": ":root { --color-surface: #fff; }\n.a { color: #111; }\n" });
  try {
    const { violations } = audit({ root, cssFiles: ["styles.css"], tokenPairs: [] });
    assert.deepEqual(groups(violations), ["motion"]);
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});

test("small text, oversized card radius and pill buttons are reported", () => {
  const found = run(`
.label { font-size: 11px; }
.dashboard-panel { border-radius: 24px; }
.save-button { border-radius: 9999px; }
.catalog-chip { border-radius: 9999px; }
`);
  assert.deepEqual(groups(found).sort(), ["font-size", "radius", "radius"]);
});

test("a login background video in public/ or a <video> element is reported", () => {
  const found = run("", {
    "public/media/login-background.mp4": "x",
    "components/auth/Scene.tsx": "export const S = () => <video src='/x.mp4' />;",
  });
  assert.equal(groups(found).filter((g) => g === "media").length, 2);
});

test("token pairs below AA are reported", () => {
  const root = fixture({ "styles.css": `:root { --fg: #999999; --bg: #ffffff; }\n${REDUCED}` });
  try {
    const { violations } = audit({ root, cssFiles: ["styles.css"], tokenPairs: [["--fg", "--bg", 4.5, "test"]] });
    assert.ok(violations.some((v) => v.startsWith("[token] test:")));
  } finally {
    rmSync(root, { recursive: true, force: true });
  }
});
