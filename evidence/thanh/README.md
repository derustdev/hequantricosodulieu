# Minh chứng kiểm thử T3 và T4 – ĐT20

## 1. Thông tin thành viên

- Họ tên: Nguyễn Tuấn Nhật Thanh
- Đề tài: ĐT20 – Lịch sử giá theo thời gian
- Mức đóng góp: 15%
- Nội dung báo cáo: Mục 4.4 và 5.3
- Ngày kiểm thử: 19/12/2026

## 2. Môi trường kiểm thử

- PostgreSQL 18.6
- pgAdmin 4
- Visual Studio Code
- Database: dt20_thanh_test
- Encoding: UTF8

## 3. Nhiệm vụ thực hiện

- T3: trg_lsg_chan_chong_lan
- T4: trg_lsg_bao_ve
- Kiểm thử ràng buộc EXCLUDE USING gist.
- Kiểm thử hai giao dịch đồng thời.
- Kiểm thử bảo vệ lịch sử giá đã phát sinh đơn hàng.

## 4. Danh sách minh chứng

| STT | Tệp minh chứng | Nội dung |
|---|---|---|
| 01 | [01_triggers_enabled.png](01_triggers_enabled.png) | Hai trigger đang hoạt động |
| 02 | [02_exclude_gist.png](02_exclude_gist.png) | Kiểm tra ràng buộc EXCLUDE USING gist |
| 03 | [03_lich_su_gia.png](03_lich_su_gia.png) | Dữ liệu lịch sử giá ban đầu |
| 04 | [04_test_thanh_pass.png](04_test_thanh_pass.png) | Kết quả kiểm thử T3 và T4 |
| 05 | [05_setup_demo.png](05_setup_demo.png) | Khởi tạo sản phẩm demo |
| 06 | [06_session_A_uncommitted.png](06_session_A_uncommitted.png) | Phiên A thêm dữ liệu và chưa COMMIT |
| 07 | [07_session_B_waiting.png](07_session_B_waiting.png) | Phiên B đang chờ xử lý |
| 08 | [08_session_B_exclusion_violation.png](08_session_B_exclusion_violation.png) | Phiên B bị từ chối với SQLSTATE 23P01 |
| 09 | [09_verify_concurrent_result.png](09_verify_concurrent_result.png) | Kiểm tra dữ liệu sau giao dịch |

Nhật ký kiểm thử đầy đủ:
[04_test_thanh_log.txt](04_test_thanh_log.txt)

## 5. Kết quả kiểm thử

- Tổng số ca kiểm thử: 14.
- Thành công: 14/14.
- Thất bại: 0.
- Tỷ lệ thành công: 100%.

## 6. Kết quả kiểm thử đồng thời

Thực hiện hai giao dịch trên sản phẩm có mã 106.

| Phiên | Giá bán | Hiệu lực từ | Hiệu lực đến |
|---|---:|---|---|
| A | 20.000 | 01/01/2024 | 01/03/2024 |
| B | 22.000 | 01/02/2024 | 01/04/2024 |

Hai khoảng thời gian giao nhau trong tháng 02/2024.

Phiên A thực hiện INSERT và giữ giao dịch chưa COMMIT.
Phiên B thực hiện INSERT với khoảng thời gian chồng lấn.
Sau khi phiên A COMMIT, phiên B bị PostgreSQL từ chối
bởi ràng buộc ex_lsg_khong_chong_lan với mã lỗi 23P01.

Kết quả đối soát cuối cùng chỉ tồn tại mức giá
20.000 đồng của phiên A và mức giá khởi tạo 30.000 đồng.

## 7. Kết luận

Các ca kiểm thử xác nhận hai trigger hoạt động đúng
trong phạm vi các tình huống đã kiểm tra. Ràng buộc
EXCLUDE USING gist ngăn hai khoảng giá chồng lấn
được lưu đồng thời cho cùng một sản phẩm.