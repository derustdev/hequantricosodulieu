# 4.2. Thủ tục lập đơn hàng theo giá lịch sử

## Đầu vào và kết quả

`sp_tao_don_hang` (P3) nhận mã khách hàng `INT`, mã nhân viên `INT`, thời điểm đặt `TIMESTAMPTZ` và danh sách mặt hàng `JSONB`. Danh sách là một mảng có ít nhất một phần tử. Mỗi phần tử chứa `ma_sp` và `so_luong` dưới dạng số nguyên dương trong phạm vi `INT`. Mỗi mã sản phẩm xuất hiện tối đa một lần vì bảng chi tiết có khóa chính `(ma_dh, ma_sp)`.

Ví dụ gọi thủ tục với ba mặt hàng tại thời điểm 00:00 ngày 01/03/2025 (UTC+7).

```sql
CALL sp_tao_don_hang(
    1, 3, TIMESTAMPTZ '2025-03-01 00:00:00+07',
    '[{"ma_sp":101,"so_luong":2},
      {"ma_sp":102,"so_luong":1},
      {"ma_sp":103,"so_luong":3}]'::JSONB,
    NULL, NULL
);
```

Hai đối số cuối là vị trí của các tham số `OUT`. PostgreSQL trả một dòng gồm `ma_dh` (`BIGINT`) và `tong_tien` (`NUMERIC`).

## Luồng xử lý

```mermaid
flowchart TD
    A["P3 nhận thông tin đơn và mảng JSONB"] --> B["Tạo đầu đơn có tổng tiền bằng 0"]
    B --> C["LOOP kiểm tra và chèn từng mặt hàng"]
    C --> D["T5 BEFORE INSERT tra giá theo ngày đặt"]
    D --> E{"Có giá tại ngày đặt?"}
    E -->|Có| F["Ghi đơn giá vào chi tiết"]
    F --> G["AFTER INSERT cộng số lượng × đơn giá"]
    G --> H{"Còn mặt hàng?"}
    H -->|Có| C
    H -->|Hết| I["Trả mã đơn và tổng tiền"]
    E -->|Thiếu giá| J["Báo lỗi và hoàn tác toàn bộ CALL"]
```

**R7 — Chốt đơn giá.** Trigger `trg_ctdh_ap_gia` đọc `ngay_dat` từ đầu đơn và gán kết quả của `fn_gia_tai_thoi_diem` vào `NEW.don_gia`. Khoảng hiệu lực dùng quy ước `[từ, đến)`. Vì vậy, đúng mốc 00:00 ngày 01/03, SP101 áp giá 32.000 đồng. Nếu hàm trả `NULL`, trigger dừng lệnh chèn với mã lỗi `P0002`.

**R8 — Tính tổng tiền.** Trigger `trg_ctdh_cong_tien` chạy sau khi chi tiết được chèn và cộng `NEW.so_luong * NEW.don_gia` vào tổng của đơn. Với `INSERT … ON CONFLICT DO NOTHING`, chi tiết bị bỏ qua cũng được bỏ qua khi cộng tổng. Hai trigger xử lý sự kiện chèn chi tiết và chỉ cập nhật tổng ở bảng đầu đơn, nên không tự kích hoạt lại.

**Tính nguyên tử.** P3 để lỗi truyền ra lệnh `CALL` và dùng phạm vi giao dịch của câu lệnh. Nếu món thứ hai bị từ chối, đầu đơn, món đầu và phần tiền đã cộng đều được hoàn tác. Số thứ tự IDENTITY có thể nhảy sau lỗi vì bộ đếm không hoàn tác cùng giao dịch.

## Kết quả kiểm thử

| Ca | Dữ liệu | Kết quả trên PostgreSQL 18.7 |
| --- | --- | --- |
| 12 | Đơn ba món đúng biên đổi giá SP101 | 2 × 32.000 + 1 × 85.000 + 3 × 15.000 = **194.000 đồng** |
| 13 | Chèn trực tiếp với đơn giá 1 đồng, rồi chèn trùng với `ON CONFLICT DO NOTHING` | Chốt 32.000 đồng, tổng 64.000 đồng cho 2 sản phẩm |
| 14 | Chèn SP103 vào đơn ngày 15/02/2025 | Lỗi `P0002`, tổng của đơn rỗng là 0 đồng |
| 15 | SP101 hợp lệ, SP103 thiếu giá tại ngày đặt | Sau lỗi, số đầu đơn là 3 và số chi tiết là 4, bằng số lượng trước khi gọi |
| 16 | Số lượng 1,5 | Lỗi `22023`, đầu đơn được hoàn tác |
| 17 | Tăng giá hiện hành SP101 từ 33.000 lên 34.000 đồng | Đơn cũ có đơn giá 32.000 đồng và tổng 64.000 đồng ở cả hai mốc |

Truy vấn đọc ảnh chụp giá đã lưu và giá hiện hành theo mã đơn.

```sql
SELECT sp.gia_hien_tai, ct.don_gia AS don_gia_da_chot, dh.tong_tien
FROM chi_tiet_don_hang AS ct
JOIN san_pham AS sp USING (ma_sp)
JOIN don_hang AS dh USING (ma_dh)
WHERE dh.ma_dh = :ma_dh AND ct.ma_sp = 101;
```

Test 17 lưu kết quả truy vấn trước và sau khi tăng giá vào bảng tạm để trình bày hai mốc cạnh nhau. Các ca 12–17 chạy trong một giao dịch kết thúc bằng `ROLLBACK`.

![Kết quả psql đối soát trước và sau đổi giá](DT20_Hai_Doi_soat.png)

[Nhật ký kiểm thử P3/T5](DT20_Hai_Ket_qua_kiem_thu.txt) · [Mã kiểm thử](../src/07_tests.sql)

## Demo 2 phút

Chuẩn bị cơ sở dữ liệu mẫu theo [hướng dẫn chạy](../src/README.md). Trong psql, chạy `\i src/07_tests.sql` và giữ trên màn hình đoạn kết quả từ `PASS TEST 12` đến bảng đối soát.

| Thời gian | Thao tác và lời trình bày |
| --- | --- |
| 0:00–0:40 | Mở slide 1 và chỉ vào kết quả Test 12. Giải thích mốc đổi giá của SP101 và cách cộng thành 194.000 đồng. |
| 0:40–1:20 | Chỉ vào Test 15. Nêu thứ tự hai món và đối chiếu số đầu đơn, số chi tiết trước và sau lỗi. |
| 1:20–2:00 | Mở slide 2 và chỉ vào bảng Test 17. Đối chiếu giá hiện hành 33.000 → 34.000 đồng với đơn giá đã chốt 32.000 đồng và tổng đơn 64.000 đồng. |
