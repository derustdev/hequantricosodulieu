# Hướng dẫn chạy mã nguồn Đề tài 20 (`src/`)

Môi trường: **PostgreSQL 18** (`psql` hoặc pgAdmin 4).

## Thứ tự chạy chuẩn trên CSDL trống
Trigger `T1` cần có trước khi nạp sản phẩm mẫu để tạo lịch sử giá. Hàm `fn_gia_tai_thoi_diem` cần có trước khi trigger `T5` áp giá cho chi tiết đơn.

1. `01_schema.sql` — Tạo 7 bảng, ràng buộc `PK/FK/CHECK`, extension `btree_gist` và `EXCLUDE USING gist`.
2. `05_functions.sql` — Tạo các hàm do người dùng định nghĩa.
3. `06_triggers.sql` — Tạo hệ thống trigger, gồm `T1` và `T5`.
4. `02_data.sql` — Nạp dữ liệu mẫu.
5. `03_queries_views.sql` — Tạo View, Materialized View và truy vấn nghiệp vụ.
6. `04_procedures.sql` — Tạo các thủ tục lưu trữ.
7. `07_tests.sql` — Chạy toàn bộ ca kiểm thử và đối soát toàn vẹn.

## Chạy nhanh bằng PowerShell
```powershell
$db = "dt20_lich_su_gia"
$files = @("01_schema.sql","05_functions.sql","06_triggers.sql","02_data.sql","03_queries_views.sql","04_procedures.sql","07_tests.sql")
foreach ($f in $files) {
    Write-Host ">>> Running $f" -ForegroundColor Cyan
    psql -U postgres -h localhost -d $db -v ON_ERROR_STOP=1 -f ".\src\$f"
    if ($LASTEXITCODE -ne 0) { break }
}
```
