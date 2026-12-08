import type { Metadata } from "next";
import { Be_Vietnam_Pro, JetBrains_Mono } from "next/font/google";
import type { ReactNode } from "react";

import MotionRoot from "../components/motion/MotionRoot";
import "./globals.css";

// Be Vietnam Pro cho chữ (dấu tiếng Việt), JetBrains Mono cho số liệu, mã và thời gian (chữ số tabular).
// Hai biến này được --font-sans / --font-mono trong app/styles/tokens.css dùng.
const beVietnamPro = Be_Vietnam_Pro({
  subsets: ["latin", "vietnamese"],
  weight: ["400", "500", "600", "700"],
  display: "swap",
  variable: "--font-be-vietnam",
});

const jetBrainsMono = JetBrains_Mono({
  subsets: ["latin", "vietnamese"],
  weight: ["400", "500", "600"],
  display: "swap",
  variable: "--font-jetbrains",
});

export const metadata: Metadata = {
  title: "DrugTime Admin",
  description: "Bảng quản trị dữ liệu thuốc DrugTime",
};

export default function RootLayout({
  children,
}: {
  children: ReactNode;
}) {
  return (
    <html lang="vi" className={`${beVietnamPro.variable} ${jetBrainsMono.variable}`}>
      <body>
        <MotionRoot>{children}</MotionRoot>
      </body>
    </html>
  );
}
