# DrugTime Admin Web: thiết kế ("Clinical Tech" — Pulse)

Nguồn sự thật: `app/styles/tokens.css` (màu, chữ, khoảng cách, chuyển động) và `lib/motion/tokens.ts` (lò xo cho Motion).
Kiểm tự động: `npm run audit:ui` (`scripts/audit-ui.mjs`, test ở `scripts/audit-ui.test.mjs`).

## Hướng

Lai hai bề mặt:

- **Tối** cho đăng nhập, sidebar và một thẻ KPI nổi bật: navy sâu (`--color-navy-*`), nét phát sáng cyan/teal/mint.
- **Sáng** cho vùng làm việc: nền `--color-shell`, card trắng, chữ `--color-text`. Bảng dày đặc vẫn dễ đọc nhiều giờ liền.

Mô-típ duy nhất là **nhịp tim (ECG)**: đường quét phát sáng ở màn đăng nhập, nét mảnh ở chân sidebar.
Không dùng video, ảnh nền, canvas phân tử hay aurora.

## Chữ

- Be Vietnam Pro (`--font-sans`) cho mọi chữ.
- JetBrains Mono (`--font-mono`, lớp `.mono`) cho số liệu, mã, UUID, thời gian, phân trang.
- Thang: 12 / 13 / 14 / 16 / 18 / 24 / 30 / 32px. Không chữ nào dưới 12px.

## Màu

- Thương hiệu: primary `#0A6CA8`, accent teal `#0D8A86`. Nút chính là gradient primary → accent-strong; chữ trắng đạt AA ở cả hai đầu.
- Ngữ nghĩa: success, danger, warning, neutral, mỗi màu có cặp chữ/nền nhạt.
- Mức độ tương tác dùng bộ `--sev-*` riêng (không trùng primary), luôn kèm nhãn "Mức n".
- Trạng thái đồng bộ: thành công = xanh lá, đang chạy = primary (chấm nhịp), thất bại = đỏ.

## Bề mặt

- Card bo 16px (`--radius-card`), panel bo 20px (`--radius-panel`), control bo 10px.
- Bóng trung tính theo ba mức: card, elevated, overlay.
- Hover trên thẻ KPI: viền gradient cyan → indigo → teal (`.glow-card`) và nhấc 2px.
- Kính mờ (`backdrop-filter`) chỉ ở thẻ đăng nhập, topbar và lớp phủ modal.

## Chuyển động

Theo token Animate UI, viết tay bằng `motion` (không dùng Radix/shadcn):

| Vai trò | Giá trị |
|---|---|
| Nhấn | scale 0.97, `--dur-press` 120ms |
| Đổi màu/nền | 200ms |
| Chỉ báo sidebar | lò xo `spring.selection`, trượt giữa các mục bằng `layoutId` |
| Modal | `spring.dialog` từ scale 0.96 + blur 6px; thoát `transition.dismiss` 180ms |
| Drawer | trượt từ phải `transition.sheet` 420ms; thoát 220ms |
| Toast | `spring.toast` từ phải, `layout` khi danh sách đổi; thanh thời gian còn lại |
| Chuyển trang | mờ + trượt 8px, 320ms (`app/dashboard/template.tsx`) |
| Danh sách/lưới | dồn nhịp 45ms mỗi mục, tối đa 10 mục |
| Số KPI | đếm lên bằng `spring.number`, trình đọc màn hình chỉ nghe giá trị cuối |
| Biểu đồ | vẽ nét 900ms một lần, cột lỗi mọc lên |

Quy tắc (D1):

- Vào/ra ≤ 500ms; vẽ dữ liệu một lần ≤ 900ms.
- Keyframes chỉ đổi transform, opacity, filter, màu (và `stroke-dashoffset` của nét SVG).
- Vòng lặp chỉ cho nền chậm (ECG, sheen), chấm trạng thái, khung xương và spinner; mỗi vòng có luật `animation: none` trong `@media (prefers-reduced-motion: reduce)`.
- `MotionConfig reducedMotion="user"` bọc toàn app. Đường ECG đứng yên (không biến mất) khi giảm chuyển động, và dừng khi tab bị ẩn.

## Trạng thái

- Đang tải bảng: khung xương (`TableSkeleton`) với nhãn ẩn cho trình đọc màn hình.
- Rỗng / không khớp lọc / lỗi: `StateBlock` (icon, tiêu đề, mô tả, hành động), giữ `role="status"` hoặc `role="alert"`.
- Xác nhận xóa: nút đỏ `.dashboard-action--danger`.

## Khả năng tiếp cận

- Contrast AA cho mọi cặp token (kiểm trong `audit-ui`).
- Viền focus 2px: primary trên nền sáng, accent-bright trên nền tối.
- Biểu đồ có `role="img"` và nhãn tóm tắt; số liệu đầy đủ nằm trong bảng ngay dưới.
- Chú giải vòng kết quả có chữ và số, không chỉ màu.
