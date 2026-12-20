# Hướng dẫn chạy mã nguồn Đề tài 20 (`src/`)

Môi trường: **PostgreSQL 18** (`psql` hoặc pgAdmin 4), bảng mã `UTF8`, múi giờ `Asia/Ho_Chi_Minh`.

Thư mục `src/` gồm đúng **8 tệp chuẩn** theo yêu cầu đề bài và được thiết kế để **chạy tuần tự trên CSDL trống không có bất kỳ lỗi nào** ở cả 2 cách chạy dưới đây:

## Cách 1 — Chạy tuần tự đúng theo thứ tự tên tệp (`01` → `07`)
Phù hợp cho chấm tự động theo thứ tự bảng chữ cái trên CSDL trống:
```powershell
$db = "dt20_lich_su_gia"
foreach ($f in Get-ChildItem .\src\0*.sql | Sort-Object Name) {
    Write-Host ">>> Running $($f.Name)" -ForegroundColor Cyan
    psql -U postgres -h localhost -d $db -v ON_ERROR_STOP=1 -f $f.FullName
    if ($LASTEXITCODE -ne 0) { break }
}
```

## Cách 2 — Chạy kích hoạt Trigger sinh dữ liệu trực tiếp
Tạo hàm và trigger trước khi nạp dữ liệu mẫu để `T1` và `T5` trực tiếp sinh toàn bộ 122 dòng `lich_su_gia` và chốt 750 dòng `chi_tiet_don_hang`:
1. `01_schema.sql` — Tạo 7 bảng, ràng buộc `PK/FK/CHECK`, extension `btree_gist` và `EXCLUDE USING gist`.
2. `05_functions.sql` — Tạo 5 hàm do người dùng định nghĩa (`F1`–`F5`).
3. `06_triggers.sql` — Tạo 6 trigger (`T1`–`T5`).
4. `02_data.sql` — Nạp 20 danh mục, 60 sản phẩm, 122 lịch sử giá, 250 đơn hàng, 750 chi tiết đơn.
5. `03_queries_views.sql` — Tạo View `V1`, Materialized View `V2` và 6 truy vấn nghiệp vụ `Q1`–`Q6`.
6. `04_procedures.sql` — Tạo 3 thủ tục lưu trữ (`P1`–`P3`).
7. `07_tests.sql` — Chạy toàn bộ ca kiểm thử (hợp lệ & vi phạm) của tất cả đối tượng và minh chứng 3 SP × 5 thời điểm.

```powershell
$db = "dt20_lich_su_gia"
$files = @("01_schema.sql","05_functions.sql","06_triggers.sql","02_data.sql","03_queries_views.sql","04_procedures.sql","07_tests.sql")
foreach ($f in $files) {
    Write-Host ">>> Running $f" -ForegroundColor Cyan
    psql -U postgres -h localhost -d $db -v ON_ERROR_STOP=1 -f ".\src\$f"
    if ($LASTEXITCODE -ne 0) { break }
}
```
