# Đặc tả Yêu cầu — Đề tài 20: Lịch sử giá theo thời gian

- **Học phần:** Hệ quản trị Cơ sở dữ liệu (`31241283`)
- **Môi trường bắt buộc:** PostgreSQL 18 (`psql` / pgAdmin 4), ngôn ngữ SQL & PL/pgSQL
- **Quy mô nhóm:** 7 thành viên (`Chinh (Nhóm trưởng), Thanh, Hợp, Tín, Hải, Mạnh, Phương`)
- **Trọng tâm đánh giá:** Chương 7 — **CLO4 (Bẫy sự kiện / Trigger)** kết hợp **CLO3 (Hàm)**, lồng ghép CLO1 & CLO2.

---

## 1. Câu hỏi trọng tâm & Yêu cầu riêng của DT20

> **Câu hỏi trọng tâm:** *"Làm thế nào để tra được giá của một sản phẩm tại bất kỳ thời điểm nào trong quá khứ?"*

Ba công việc bắt buộc của đề tài:
1. **Trigger ghi lịch sử và đóng khoảng hiệu lực cũ** khi đổi giá sản phẩm (`T1 — trg_sp_ghi_lich_su_gia`).
2. **Hàm trả về giá của sản phẩm tại thời điểm `t`** bất kỳ (`F1 — fn_gia_tai_thoi_diem`, khai báo `STABLE`).
3. **Ràng buộc hoặc trigger chặn hai khoảng hiệu lực chồng nhau** (`ex_lsg_khong_chong_lan` dùng `EXCLUDE USING gist` + `T3 — trg_lsg_chan_chong_lan`).

**Minh chứng riêng bắt buộc:**
- Dòng thời gian giá của **3 sản phẩm** (`SP101`, `SP102`, `SP103`) và bảng kết quả tra cứu tại **5 thời điểm** (`t1`–`t5`) tái lập được 100%, kèm truy vấn kiểm chứng chéo (`EXCEPT = 0 dòng`).

---

## 2. Yêu cầu phần lõi kỹ thuật (CLO1–CLO4)

| Thành phần | CLO | Yêu cầu tối thiểu đạt mức Tốt (≥ 80% điểm) |
| :--- | :---: | :--- |
| **Lược đồ & Dữ liệu** | CLO1 | ≥ 6 bảng (nhóm làm 7 bảng), đủ `PK`, `FK`, `NOT NULL`, `CHECK`. Bảng danh mục ≥ 20 dòng, bảng giao dịch (`don_hang`) ≥ 200 dòng (sinh bằng `generate_series` + `setseed`). |
| **Truy vấn & Khung nhìn** | CLO1 | ≥ 6 truy vấn phục vụ nghiệp vụ (bao phủ `JOIN`, truy vấn lồng, `GROUP BY/HAVING`, phép toán tập hợp, `CTE`); ≥ 2 View, trong đó **≥ 1 `MATERIALIZED VIEW`**. |
| **Thủ tục lưu trữ** | CLO2 | ≥ 3 `PROCEDURE` gọi bằng `CALL`, có `IN` và `INOUT`/`OUT`, ≥ 1 tham số `DEFAULT`, biến cục bộ, `IF`/`LOOP`, `RAISE EXCEPTION` + khối `EXCEPTION`; có ≥ 1 thủ tục phức tạp đảm bảo toàn vẹn giao dịch. |
| **Hàm người dùng** | CLO3 | ≥ 3 `FUNCTION` (không tính hàm trigger): ≥ 1 hàm vô hướng, ≥ 1 hàm trả bảng (`RETURNS TABLE`/`SETOF`), khai báo đúng và giải thích `IMMUTABLE`/`STABLE`/`VOLATILE`. |
| **Bẫy sự kiện** | CLO4 | ≥ 3 Trigger bao phủ đủ `INSERT`, `UPDATE`, `DELETE` và cả `BEFORE`, `AFTER`; có trigger dùng `OLD`/`NEW` chặn vi phạm nghiệp vụ; chứng minh không lặp vô hạn. |
| **Kiểm thử** | CLO2–4 | Mỗi thủ tục, hàm, trigger có **≥ 2 ca kiểm thử** (1 hợp lệ, 1 vi phạm), ghi rõ lệnh, kết quả mong đợi và kết quả thực tế. |
| **Sao lưu & Phục hồi** | CLO1 | 1 tệp `.backup` tạo bằng `pg_dump -Fc`, phục hồi được bằng `pg_restore` vào CSDL trống. |

---

## 3. Quy tắc nghiệp vụ (R1–R8)

| Mã | Quy tắc nghiệp vụ | Cơ chế hiện thực | Phụ trách |
| :-: | :--- | :--- | :--- |
| **R1** | Mỗi sản phẩm tại một thời điểm có tối đa 1 mức giá hiệu lực (không chồng lấn) | `EXCLUDE USING gist` (`btree_gist`) + `T3` | Chinh, Thanh |
| **R2** | Mỗi SP đang bán có đúng 1 dòng lịch sử đang mở (`hieu_luc_den IS NULL`) khớp `gia_hien_tai` | Trigger `T1` + truy vấn đối soát | Chinh |
| **R3** | Khi đổi giá, dòng cũ đóng tại đúng mốc dòng mới mở theo khoảng nửa mở `[từ, đến)` | Trigger `T1` | Chinh |
| **R4** | Không được đổi giá hồi tố (`gia_cap_nhat_luc` mới phải sau mốc hiện tại) | Trigger `T2` (`OLD`/`NEW`, `clock_timestamp()`) | Tín |
| **R5** | Giá mới ≥ `gia_san`, mức thay đổi một lần không vượt quá ±50% | `CHECK` + `T2` + `P1`, `P2`, `F3` | Tín, Mạnh |
| **R6** | Không sửa giá/mốc của lịch sử đã đóng; không xóa lịch sử đã phát sinh đơn hàng | Trigger `T4` (`BEFORE UPDATE OR DELETE`) | Thanh |
| **R7** | Đơn giá trong `chi_tiet_don_hang` lấy theo giá hiệu lực tại `don_hang.ngay_dat` (snapshot) | Trigger `T5` + Hàm `F1` + Thủ tục `P3` | Hải, Hợp |
| **R8** | Không cho phép bán sản phẩm vào thời điểm sản phẩm chưa có giá hiệu lực | Trigger `T5` + Thủ tục `P3` (`RAISE EXCEPTION`) | Hải |

---

## 4. Yêu cầu môi trường & cài đặt

### Bắt buộc (CSDL & mã nguồn)
- **PostgreSQL 18** (kèm `psql`, `pg_dump`, `pg_restore`, extension có sẵn `btree_gist` và `plpgsql`)
- **pgAdmin 4** hoặc **VS Code** (khuyến nghị cài extension `ms-ossdata.vscode-pgsql`)
- **Git** (dùng để quản lý phiên bản và nộp `git log` làm nhật ký nhóm)

### Tùy chọn (script hỗ trợ quản lý nhóm)
- **Python 3.10+** và các gói trong `requirements.txt` (`pip install -r requirements.txt`) để xuất/cập nhật file Excel quản lý tiến độ nhóm.

---

## 5. Yêu cầu gói nộp bài & Chấm điểm

- **Kênh nộp:** `itedu.com.vn` vào ngày thi cuối kỳ sau khi báo cáo xong.
- **Tên tệp nộp:** `NhomXX_DT20.zip` (thay `XX` bằng số nhóm), gồm:
  1. **Báo cáo PDF:** Khổ A4, Times New Roman 13, **20–35 trang** chưa kể phụ lục, đủ 7 mục (Bìa & phân công, Phân tích, Thiết kế CSDL, Cài đặt, Nội dung trọng tâm, Kết luận, TLTK & Phụ lục mã nguồn).
  2. **Thư mục `src/`:** Đủ 8 file (`01_schema.sql` → `07_tests.sql`, `README.md`) chạy tuần tự trên CSDL trống **không lỗi**.
  3. **Tệp sao lưu `.backup`** tạo bằng `pg_dump -Fc`.
  4. **Slide thuyết trình** và **Nhật ký làm việc nhóm** (ghi ≥ 1 lần/tuần + `git log`).
- **Quy định cá nhân bắt buộc:**
  - Mọi thủ tục, hàm, trigger phải có chú thích `-- Tac gia: <Họ tên>` ngay phía trên lệnh `CREATE`.
  - Thuyết trình **20 phút** (10 phút trình bày + 5 phút demo trực tiếp + 5 phút vấn đáp). Mọi thành viên phải giải thích và sửa nhanh được mã nguồn của đối tượng mình đứng tên.
