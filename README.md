# Đề tài 20 (DT20): Lịch sử giá theo thời gian

Đồ án cuối kỳ môn **Hệ quản trị Cơ sở dữ liệu (31241283)** — Môi trường **PostgreSQL 18** (SQL & PL/pgSQL).

## Câu hỏi trọng tâm
> *"Làm thế nào để tra được giá của một sản phẩm tại bất kỳ thời điểm nào trong quá khứ?"*

## Thành viên & Phân công (Nhóm 7 người)

| STT | Thành viên | Vai trò | Đối tượng SQL đứng tên (`-- Tac gia:`) | Nhiệm vụ kỹ thuật | Mục báo cáo | Đóng góp |
| :-: | :--- | :--- | :--- | :--- | :--- | :-: |
| 1 | **Chinh** | Nhóm trưởng | `trg_sp_ghi_lich_su_gia`, `mv_bien_dong_gia_thang` | `01_schema.sql`, ERD, `pg_dump`/`pg_restore`, tổng hợp PDF | Mục 1, 3 | 15% |
| 2 | **Thanh** | Thành viên | `trg_lsg_chan_chong_lan`, `trg_lsg_bao_ve` | Kiểm thử `EXCLUDE USING gist`, demo 2 phiên đồng thời | Mục 4.4, 5.3 | 15% |
| 3 | **Hợp** | Thành viên | `fn_gia_tai_thoi_diem`, `fn_dong_thoi_gian_gia` | Minh chứng 3 SP × 5 thời điểm, kiểm chứng chéo | Mục 5 (Trọng tâm) | 14% |
| 4 | **Tín** | Thành viên | `sp_doi_gia`, `trg_sp_kiem_tra_doi_gia`, `fn_phan_tram_thay_doi` | Quy tắc R1–R8, giải thích `IMMUTABLE/STABLE/VOLATILE` | Mục 2, 4.2, 4.3 | 14% |
| 5 | **Hải** | Thành viên | `sp_tao_don_hang`, `trg_ctdh_ap_gia` | Thủ tục phức tạp (JSONB, rollback), snapshot giá đơn hàng | Mục 4.2 | 14% |
| 6 | **Mạnh** | Thành viên | `sp_doi_gia_theo_danh_muc`, `v_gia_hien_hanh` | `02_data.sql` (≥200 đơn), `03_queries_views.sql` (≥6 truy vấn) | Mục 4.1, 4.2 (P2) | 14% |
| 7 | **Phương** | Thành viên | `fn_doanh_thu_theo_giai_doan_gia`, `fn_sp_bien_dong_gia_manh` | Ghép `07_tests.sql`, `src/README.md`, Slide & Nhật ký + `git log` | Mục 4.3, 6, 7 | 14% |

> Chi tiết kế hoạch 42 đầu việc, checklist nộp bài, ma trận kiểm thử và nhật ký nhóm nằm trong file [docs/DT20_QuanLyNhom_7Nguoi.xlsx](docs/DT20_QuanLyNhom_7Nguoi.xlsx).

## Cấu trúc thư mục
```text
.
├── src/
│   ├── 01_schema.sql          # Lược đồ 7 bảng, PK/FK/CHECK, EXCLUDE USING gist
│   ├── 02_data.sql            # Dữ liệu mẫu tái lập được (setseed + 3 SP minh chứng)
│   ├── 03_queries_views.sql   # ≥ 6 truy vấn nghiệp vụ + View + Materialized View
│   ├── 04_procedures.sql      # 3 thủ tục lưu trữ (CLO2)
│   ├── 05_functions.sql       # 4 hàm do người dùng định nghĩa (CLO3)
│   ├── 06_triggers.sql        # 5 trigger bao phủ I/U/D & BEFORE/AFTER (CLO4)
│   ├── 07_tests.sql           # Kiểm thử toàn bộ + minh chứng 3 SP × 5 thời điểm
│   └── README.md              # Hướng dẫn chạy tuần tự trong gói nộp bài
├── docs/
│   └── DT20_QuanLyNhom_6Nguoi.xlsx
├── backup/                    # Lưu file .backup tạo bằng pg_dump -Fc
└── setup_db.ps1               # Script tạo CSDL dt20_lich_su_gia và bật btree_gist
```

## Cách chạy nhanh trên PostgreSQL 18
1. Tạo CSDL và bật `btree_gist`:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\setup_db.ps1
   ```
2. Chạy tuần tự các script trong `src/` (khi hoàn thiện mã nguồn):
   ```powershell
   foreach ($f in Get-ChildItem .\src\0*.sql | Sort-Object Name) {
       psql -U postgres -h localhost -d dt20_lich_su_gia -v ON_ERROR_STOP=1 -f $f.FullName
   }
   ```
3. Sao lưu & phục hồi:
   ```powershell
   pg_dump -U postgres -h localhost -Fc -f .\backup\dt20_lich_su_gia.backup dt20_lich_su_gia
   ```
