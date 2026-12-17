# Tao CSDL dt20_lich_su_gia va bat extension btree_gist (can cho rang buoc EXCLUDE).
# Chay: powershell -ExecutionPolicy Bypass -File .\setup_db.ps1
# Script se hoi mat khau user postgres (mat khau dat luc cai PostgreSQL 18).

$bin = 'C:\Program Files\PostgreSQL\18\bin'
$db  = 'dt20_lich_su_gia'
$env:PGCLIENTENCODING = 'UTF8'

& "$bin\psql.exe" -U postgres -h localhost -d postgres -v ON_ERROR_STOP=1 -c "CREATE DATABASE $db ENCODING 'UTF8' TEMPLATE template0;"
& "$bin\psql.exe" -U postgres -h localhost -d $db -v ON_ERROR_STOP=1 -c "CREATE EXTENSION IF NOT EXISTS btree_gist; ALTER DATABASE $db SET timezone TO 'Asia/Ho_Chi_Minh';" -c "SELECT version();" -c "SELECT extname, extversion FROM pg_extension;"
