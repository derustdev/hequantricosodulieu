# README – F4, F5 VÀ KIỂM THỬ
## Đề tài 20: Lịch sử giá theo thời gian

## 1. F4 – Thống kê số lượng bán và doanh thu theo giai đoạn giá

### Mục tiêu
Thống kê số lượng sản phẩm đã bán và tổng doanh thu tương ứng với từng giai đoạn giá trong lịch sử giá sản phẩm.

### Các trường kết quả

| Trường | Ý nghĩa |
|---|---|
| `ma_sp` | Mã sản phẩm |
| `ten_sp` | Tên sản phẩm |
| `giai_doan` | Thứ tự giai đoạn giá |
| `gia_ban` | Giá bán trong giai đoạn |
| `hieu_luc_tu` | Thời điểm bắt đầu hiệu lực |
| `hieu_luc_den` | Thời điểm kết thúc hiệu lực; NULL là giai đoạn hiện tại |
| `so_luong_ban` | Tổng số lượng sản phẩm đã bán |
| `doanh_thu` | Tổng doanh thu trong giai đoạn |

### Cách tính

- Số lượng bán = Tổng số lượng trong các chi tiết đơn hàng hợp lệ.
- Doanh thu = Tổng (số lượng × đơn giá) của các chi tiết đơn hàng hợp lệ.

### Kết quả thực hiện

Truy vấn F4 trả về **8 dòng dữ liệu**, tương ứng với các giai đoạn giá của 3 sản phẩm:

| Mã SP | Tên sản phẩm | Giai đoạn | Giá bán | Hiệu lực từ | Hiệu lực đến | Số lượng bán | Doanh thu |
|---|---|---:|---:|---|---|---:|---:|
| 101 | Sữa tươi nguyên chất | 1 | 30.000 | 01/01/2025 | 01/03/2025 | 0 | 0 |
| 101 | Sữa tươi nguyên chất | 2 | 32.000 | 01/03/2025 | 15/06/2025 | 0 | 0 |
| 101 | Sữa tươi nguyên chất | 3 | 29.000 | 15/06/2025 | 01/11/2025 | 0 | 0 |
| 101 | Sữa tươi nguyên chất | 4 | 33.000 | 01/11/2025 | NULL | 0 | 0 |
| 102 | Cà phê rang xay 500g | 1 | 85.000 | 01/02/2025 | 01/05/2025 | 0 | 0 |
| 102 | Cà phê rang xay 500g | 2 | 90.000 | 01/05/2025 | NULL | 0 | 0 |
| 103 | Bánh mì ngũ cốc | 1 | 15.000 | 01/03/2025 | 10/04/2025 | 0 | 0 |
| 103 | Bánh mì ngũ cốc | 2 | 18.000 | 10/04/2025 | NULL | 0 | 0 |

### Nhận xét

- Truy vấn xác định được 8 giai đoạn giá của 3 sản phẩm.
- Các mốc thời gian và mức giá được hiển thị theo lịch sử giá.
- `so_luong_ban` và `doanh_thu` đều bằng 0 do hiện chưa có đơn hàng hoàn thành được lưu lại phù hợp với điều kiện thống kê.
- Các giao dịch đơn hàng trong những kịch bản kiểm thử trước đó đã rollback nên dữ liệu thử nghiệm không được giữ lại.

## 2. F5 – Phát hiện thay đổi giá theo ngưỡng phần trăm

### Mục tiêu

Phát hiện những lần thay đổi giá có tỷ lệ tăng hoặc giảm đạt ngưỡng phần trăm được chỉ định.

### Cách tính

Phần trăm thay đổi = ((Giá mới - Giá cũ) / Giá cũ) × 100

Điều kiện lọc: Giá trị tuyệt đối của phần trăm thay đổi phải lớn hơn hoặc bằng ngưỡng quy định.

- Giá mới lớn hơn giá cũ: Tăng.
- Giá mới nhỏ hơn giá cũ: Giảm.

### Các trường kết quả

| Trường | Ý nghĩa |
|---|---|
| `ma_sp` | Mã sản phẩm |
| `ten_sp` | Tên sản phẩm |
| `giai_doan` | Giai đoạn giá mới |
| `gia_cu` | Giá trước khi thay đổi |
| `gia_moi` | Giá sau khi thay đổi |
| `thoi_diem_thay_doi` | Thời điểm giá mới có hiệu lực |
| `phan_tram_thay_doi` | Tỷ lệ phần trăm thay đổi |
| `xu_huong` | Tăng hoặc Giảm |
| `ly_do` | Lý do thay đổi giá, nếu có |

### Kết quả thực hiện

Với ngưỡng thay đổi **15%**, truy vấn trả về 1 dòng:

| Mã SP | Tên sản phẩm | Giai đoạn | Giá cũ | Giá mới | Thời điểm thay đổi | Tỷ lệ thay đổi | Xu hướng |
|---|---|---:|---:|---:|---|---:|---|
| 103 | Bánh mì ngũ cốc | 2 | 15.000 | 18.000 | 10/04/2025 12:00 | 20% | Tăng |

### Nhận xét

Sản phẩm 103 tăng giá từ 15.000 lên 18.000, tương ứng mức tăng 20%. Vì tỷ lệ này lớn hơn ngưỡng 15%, lần thay đổi giá được đưa vào kết quả.

Các lần thay đổi giá của sản phẩm 101:

- 30.000 → 32.000: tăng 6,67%.
- 32.000 → 29.000: giảm 9,38%.
- 29.000 → 33.000: tăng 13,79%.

Các tỷ lệ trên đều nhỏ hơn 15%, vì vậy không xuất hiện trong kết quả F5.

## 3. Kiểm thử F4 và F5

### 3.1. Kiểm thử F4

| Nội dung kiểm thử | Kết quả mong đợi | Kết quả thực tế |
|---|---|---|
| Truy vấn thống kê các giai đoạn giá | Hiển thị đầy đủ các giai đoạn giá của sản phẩm | 8 dòng |
| Kiểm tra mã và tên sản phẩm | Hiển thị đúng thông tin sản phẩm | Đạt |
| Kiểm tra thứ tự giai đoạn giá | Các giai đoạn được phân chia theo lịch sử giá | Đạt |
| Kiểm tra giá bán và thời gian hiệu lực | Hiển thị đúng mức giá và khoảng thời gian tương ứng | Đạt |
| Kiểm tra số lượng bán và doanh thu | Tính tổng từ các đơn hàng hợp lệ | Hiện tại đều bằng 0 |

**Đánh giá:** F4 trả về đúng 8 giai đoạn giá. Tuy nhiên, chưa thể kiểm chứng kết quả tính doanh thu khác 0 vì chưa có đơn hàng hoàn thành phù hợp được lưu trong dữ liệu hiện tại.

### 3.2. Kiểm thử F5

| Nội dung kiểm thử | Kết quả mong đợi | Kết quả thực tế |
|---|---|---|
| Kiểm tra mức tăng giá đạt ngưỡng 15% | Được hiển thị | SP103 tăng 20%, đạt |
| Kiểm tra mức giảm giá đạt ngưỡng 15% | Được hiển thị | Không có trường hợp |
| Kiểm tra mức thay đổi nhỏ hơn 15% | Không được hiển thị | SP101 không xuất hiện |
| Kiểm tra xu hướng thay đổi | Xác định đúng Tăng hoặc Giảm | Đạt |
| Kiểm tra thông tin giá cũ và giá mới | Hiển thị đúng hai mức giá | Đạt |

**Đánh giá:** F5 hoạt động đúng theo ngưỡng phần trăm. Với ngưỡng 15%, hệ thống phát hiện một lần tăng giá 20% của sản phẩm Bánh mì ngũ cốc.

## 4. Kết luận

- **F4:** Truy vấn thống kê được 8 giai đoạn giá của 3 sản phẩm. Số lượng bán và doanh thu hiện bằng 0 do chưa có đơn hàng hoàn thành phù hợp được lưu trong cơ sở dữ liệu.
- **F5:** Với ngưỡng 15%, hệ thống phát hiện được một lần tăng giá 20% của sản phẩm Bánh mì ngũ cốc.
- **Kiểm thử:** Các trường dữ liệu, giai đoạn giá, điều kiện lọc phần trăm và xu hướng thay đổi của F4, F5 đã được đối chiếu với kết quả truy vấn thực tế.