# Hướng dẫn chạy mã nguồn Đề tài 20 (`src/`)

Môi trường: **PostgreSQL 18** (`psql` hoặc pgAdmin 4).

## Thứ tự chạy chuẩn trên CSDL trống
Lưu ý: Trigger `T1` nằm trong `06_triggers.sql` cần được tạo **trước** khi nạp dữ liệu mẫu `02_data.sql` nếu muốn dữ liệu mẫu sinh lịch sử qua trigger thật. Tuy nhiên, để tuân thủ thứ tự số file `01` → `07` khi nộp bài, hãy chạy theo thứ tự sau (hoặc dùng lệnh chạy tự động bên dưới):

1. `01_schema.sql` — Tạo 7 bảng, ràng buộc `PK/FK/CHECK`, extension `btree_gist` và `EXCLUDE USING gist`.
2. `06_triggers.sql` — Tạo hệ thống trigger (gồm `T1` ghi lịch sử tự động).
3. `02_data.sql` — Nạp dữ liệu mẫu (kích hoạt `T1` để tạo dòng thời gian giá).
4. `03_queries_views.sql` — Tạo View, Materialized View và truy vấn nghiệp vụ.
5. `04_procedures.sql` — Tạo các thủ tục lưu trữ.
6. `05_functions.sql` — Tạo các hàm do người dùng định nghĩa.
7. `07_tests.sql` — Chạy toàn bộ ca kiểm thử và đối soát toàn vẹn.

## Chạy nhanh bằng PowerShell
```powershell
$db = "dt20_lich_su_gia"
$files = @("01_schema.sql","06_triggers.sql","02_data.sql","03_queries_views.sql","04_procedures.sql","05_functions.sql","07_tests.sql")
foreach ($f in $files) {
    Write-Host ">>> Running $f" -ForegroundColor Cyan
    psql -U postgres -h localhost -d $db -v ON_ERROR_STOP=1 -f ".\src\$f"
    if ($LASTEXITCODE -ne 0) { break }
}
```
