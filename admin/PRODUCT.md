# DrugTime Admin Web: sản phẩm

## Là gì

Bảng điều khiển nội bộ cho quản trị viên DrugTime, ứng dụng hỗ trợ tuân thủ dùng thuốc (patient và người thân dùng Mobile App).
Admin Web chỉ gọi Backend API, không truy cập Supabase trực tiếp.

## Ai dùng, trong bối cảnh nào

- **Quản trị viên dữ liệu / dược sĩ** duy trì danh mục thuốc và quy tắc tương tác thuốc. Họ làm việc nhiều giờ trên màn hình desktop (1280–1920px) và đọc bảng dày đặc.
- **Người phụ trách tuân thủ (PDPL)** tra cứu nhật ký truy cập dữ liệu sức khỏe. Yêu cầu xóa tài khoản do người bệnh tự xác nhận qua OTP email và được hệ thống tự xóa khi tới hạn, admin không duyệt.
- Phiên đăng nhập tự hết hạn sau 20 phút không thao tác. Mật khẩu được cấp trong DB, không có luồng quên mật khẩu.

## Chức năng

| Trang | Việc chính |
|---|---|
| Đăng nhập | Email + mật khẩu, khóa tạm thời sau nhiều lần sai |
| Tổng quan | Tổng số thuốc, bản ghi đồng bộ thêm/cập nhật/lỗi, biểu đồ và tỷ lệ kết quả 20 lần đồng bộ gần nhất |
| Danh mục thuốc | Tìm, xem chi tiết, thêm, sửa, xóa mềm, xuất JSON |
| Quy tắc tương tác | Lọc theo loại/mức độ/phân loại, thêm, sửa (có phiên bản), xóa mềm, xuất JSON |
| Nhật ký đồng bộ | Các lượt cào/cập nhật danh mục, lọc theo nguồn và trạng thái |
| Nhật ký truy cập | Bảng kiểm toán chỉ đọc theo PDPL, lọc theo người bệnh, người thực hiện, vai trò, phạm vi, kết quả, ngày |

## Điều không được sai

- Mức độ tương tác (Chống chỉ định = 4, Nghiêm trọng = 3, Trung bình = 2, Nhẹ = 1) phải phân biệt được bằng chữ, không chỉ bằng màu.
- Quy tắc trống không phải kết luận "an toàn khi phối hợp": giao diện phải nói rõ điều đó.
- Mọi thời gian hiển thị theo múi giờ `Asia/Ho_Chi_Minh`.
- Truy cập bị từ chối hiển thị thông điệp rõ ràng, không lộ dữ liệu.

## Giọng điệu

Tiếng Việt, ngắn, chính xác, giọng chuyên môn y tế. Không hô hào, không biểu tượng cảm xúc.
Thông điệp lỗi nói nguyên nhân và cách xử lý.
