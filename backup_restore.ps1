# Sao luu bang pg_dump -Fc va kiem thu phuc hoi bang pg_restore vao CSDL trong
# Tac gia: Chinh (Nhom truong)

$bin    = 'C:\Program Files\PostgreSQL\18\bin'
$srcDb  = 'dt20_lich_su_gia'
$tmpDb  = 'dt20_test_restore'
$bkFile = 'd:\Codes\DMB\backup\dt20_lich_su_gia.backup'
$env:PGCLIENTENCODING = 'UTF8'

Write-Host "1. Tao file sao luu $bkFile ..." -ForegroundColor Cyan
& "$bin\pg_dump.exe" -U postgres -h localhost -Fc -f $bkFile $srcDb
if ($LASTEXITCODE -ne 0) { throw "pg_dump that bai!" }

Write-Host "2. Tao CSDL trong tam thoi $tmpDb de kiem thu phuc hoi ..." -ForegroundColor Cyan
& "$bin\psql.exe" -U postgres -h localhost -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $tmpDb;" -c "CREATE DATABASE $tmpDb ENCODING 'UTF8' TEMPLATE template0;"
if ($LASTEXITCODE -ne 0) { throw "Tao DB tam that bai!" }

Write-Host "3. Chay pg_restore vao $tmpDb ..." -ForegroundColor Cyan
& "$bin\pg_restore.exe" -U postgres -h localhost -d $tmpDb --no-owner $bkFile
if ($LASTEXITCODE -ne 0) { throw "pg_restore that bai!" }

Write-Host "4. Kiem tra du lieu sau phuc hoi ..." -ForegroundColor Cyan
& "$bin\psql.exe" -U postgres -h localhost -d $tmpDb -v ON_ERROR_STOP=1 -c "SELECT 'danh_muc' AS doi_tuong, COUNT(*) FROM danh_muc UNION ALL SELECT 'san_pham', COUNT(*) FROM san_pham UNION ALL SELECT 'lich_su_gia', COUNT(*) FROM lich_su_gia UNION ALL SELECT 'don_hang', COUNT(*) FROM don_hang UNION ALL SELECT 'chi_tiet_don_hang', COUNT(*) FROM chi_tiet_don_hang UNION ALL SELECT 'v_gia_hien_hanh', COUNT(*) FROM v_gia_hien_hanh UNION ALL SELECT 'mv_bien_dong_gia_thang', COUNT(*) FROM mv_bien_dong_gia_thang;"

Write-Host "5. Don dep CSDL tam $tmpDb ..." -ForegroundColor Cyan
& "$bin\psql.exe" -U postgres -h localhost -d postgres -v ON_ERROR_STOP=1 -c "DROP DATABASE IF EXISTS $tmpDb;"

Write-Host "HOAN THANH: Backup & Restore thanh cong!" -ForegroundColor Green
