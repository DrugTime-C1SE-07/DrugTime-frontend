"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { motion } from "motion/react";
import {
  ArchiveX,
  ClipboardCheck,
  LayoutDashboard,
  Notebook,
  Pill,
  ShieldCheck,
  UserRound,
  type LucideIcon,
} from "lucide-react";

import { spring } from "../../lib/motion/tokens";
import LogoutButton from "../auth/LogoutButton";

type SidebarItem = {
  label: string;
  href: string;
  icon: LucideIcon;
  badge?: number;
};

type SidebarGroup = { label: string; items: SidebarItem[] };

const sidebarGroups: SidebarGroup[] = [
  {
    label: "Dữ liệu",
    items: [
      { label: "Tổng quan dữ liệu", href: "/dashboard", icon: LayoutDashboard },
      { label: "Danh mục thuốc", href: "/dashboard/medications", icon: Pill },
      { label: "Quy tắc tương tác", href: "/dashboard/interactions", icon: ClipboardCheck },
      { label: "Thuốc bị gỡ", href: "/dashboard/removed-medications", icon: ArchiveX },
      { label: "Nhật ký đồng bộ", href: "/dashboard/scraper-logs", icon: Notebook },
    ],
  },
  {
    label: "Tuân thủ",
    items: [
      { label: "Nhật ký truy cập", href: "/dashboard/access-logs", icon: ShieldCheck },
      { label: "Yêu cầu xóa dữ liệu", href: "/dashboard/deletion-requests", icon: UserRound },
    ],
  },
];

function isActivePath(pathname: string, href: string) {
  if (href === "/dashboard") {
    return pathname === href;
  }

  return pathname === href || pathname.startsWith(`${href}/`);
}

export default function Sidebar() {
  const pathname = usePathname();

  return (
    <aside className="admin-sidebar" aria-label="Menu quản trị">
      <div className="admin-sidebar__brand">
        <div className="admin-sidebar__brand-icon" aria-hidden="true">
          <Pill size={18} strokeWidth={2.4} />
        </div>
        <div className="admin-sidebar__brand-text">
          <div className="admin-sidebar__brand-row">
            <span className="admin-sidebar__brand-name">DrugTime</span>
            <span className="admin-sidebar__brand-badge">ADMIN</span>
          </div>
          <span className="admin-sidebar__subtitle">Hệ thống nhắc uống thuốc</span>
        </div>
      </div>

      <div className="admin-sidebar__status" aria-label="Trạng thái hệ thống: Hoạt động v1.2">
        <div className="admin-sidebar__status-left">
          <span className="admin-sidebar__status-dot" aria-hidden="true" />
          <span>Hệ thống hoạt động</span>
        </div>
        <span className="admin-sidebar__status-version">v1.2</span>
      </div>

      <nav className="admin-sidebar__nav">
        {sidebarGroups.map((group) => (
          <div key={group.label} className="admin-sidebar__group" role="group" aria-label={group.label}>
            <span className="admin-sidebar__group-label" aria-hidden="true">{group.label}</span>
            {group.items.map((item) => {
              const Icon = item.icon;
              const active = isActivePath(pathname, item.href);

              return (
                <Link
                  key={item.href}
                  className={`admin-sidebar__link${active ? " admin-sidebar__link--active" : ""}`}
                  href={item.href}
                  aria-current={active ? "page" : undefined}
                >
                  {active ? (
                    // Một chỉ báo dùng chung trượt từ mục cũ sang mục mới khi đổi trang.
                    <motion.span
                      layoutId="admin-sidebar-indicator"
                      className="admin-sidebar__indicator"
                      transition={spring.selection}
                      aria-hidden="true"
                    />
                  ) : null}
                  <Icon size={18} strokeWidth={2} aria-hidden="true" />
                  <span>{item.label}</span>
                  {item.badge ? (
                    <span className="admin-sidebar__badge" aria-label={`${item.badge} mục cần xử lý`}>
                      {item.badge}
                    </span>
                  ) : null}
                </Link>
              );
            })}
          </div>
        ))}
      </nav>

      <svg className="admin-sidebar__pulse" viewBox="0 0 256 40" preserveAspectRatio="none" aria-hidden="true" focusable="false">
        <path d="M0 20h70l8-4 6 4h14l7-16 9 32 7-22 5 6h40l8-4 7 4h75" />
      </svg>

      <div className="admin-sidebar__account">
        <div className="admin-sidebar__avatar" aria-hidden="true">
          <UserRound size={16} strokeWidth={2.2} />
        </div>
        <div className="admin-sidebar__account-text">
          <strong>Quản trị viên</strong>
          <span>DrugTime Admin</span>
        </div>
        <LogoutButton className="admin-sidebar__logout" iconSize={16} />
      </div>
    </aside>
  );
}
