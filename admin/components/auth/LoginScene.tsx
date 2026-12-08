"use client";

import { useEffect, useState } from "react";

// Hai nhịp tim liên tiếp trên một đường nền; trace và ghost dùng chung để luôn khớp nhau.
const ECG_PATH =
  "M0 120h300l20-10 15 10h40l18-74 22 148 18-96 14 22h120l20-14 18 14h260l20-10 15 10h40l18-74 22 148 18-96 14 22h120l20-14 18 14h290";

/**
 * Nền trang Đăng nhập (trang trí, ẩn với trình đọc màn hình): lưới mờ, hai quầng sáng và
 * đường nhịp tim ECG chạy ngang. Chỉ dùng SVG + CSS; vòng lặp dừng khi tab bị ẩn và
 * hiện tĩnh khi người dùng bật giảm chuyển động (xử lý trong login.css).
 */
export default function LoginScene() {
  const [paused, setPaused] = useState(false);

  useEffect(() => {
    const sync = () => setPaused(document.hidden);
    sync();
    document.addEventListener("visibilitychange", sync);
    return () => document.removeEventListener("visibilitychange", sync);
  }, []);

  return (
    <div className="login-scene" aria-hidden="true" data-paused={paused}>
      <div className="login-scene__grid" />
      <div className="login-scene__beacon login-scene__beacon--indigo" />
      <div className="login-scene__beacon login-scene__beacon--cyan" />
      <svg className="login-scene__ecg" viewBox="0 0 1600 240" preserveAspectRatio="none" focusable="false">
        <defs>
          <linearGradient id="login-ecg-gradient" x1="0" x2="1" y1="0" y2="0">
            <stop offset="0" stopColor="#22D3EE" stopOpacity="0" />
            <stop offset="0.55" stopColor="#22D3EE" />
            <stop offset="1" stopColor="#6EE7B7" />
          </linearGradient>
        </defs>
        <path className="login-scene__ghost" d={ECG_PATH} />
        <path className="login-scene__trace" d={ECG_PATH} />
      </svg>
    </div>
  );
}
