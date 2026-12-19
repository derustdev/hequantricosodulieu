-- ============================================================================
-- File: 02_data.sql — Dữ liệu mẫu khởi đầu (tái lập được)
-- Ghi chú: Chinh tạo dữ liệu tối thiểu để kiểm thử lược đồ, T1 và V2.
-- TODO (Mạnh): Mở rộng ≥ 20 danh mục, ≥ 40 sản phẩm, ≥ 200 đơn hàng (generate_series + setseed).
-- Đã có (Hợp): SP101, SP102, SP103 bên dưới là 3 sản phẩm minh chứng cho bảng 3×5 (TEST 6).
-- ============================================================================
-- Bat dau giao dich nap du lieu mau
BEGIN;

-- Tam tat T2 trong giao dich
ALTER TABLE san_pham
DISABLE TRIGGER trg_sp_kiem_tra_doi_gia;
SET timezone = 'Asia/Ho_Chi_Minh';

INSERT INTO danh_muc (ma_dm, ten_dm, ty_le_giam_toi_da, mo_ta) VALUES
(1, 'Đồ uống & Sữa',   30.00, 'Sữa tươi, cà phê, nước giải khát'),
(2, 'Thực phẩm khô',   25.00, 'Bánh mì, ngũ cốc, mì gói'),
(3, 'Gia dụng thiết yếu', 35.00, 'Đồ dùng gia đình hàng ngày')
ON CONFLICT (ten_dm) DO NOTHING;

INSERT INTO nhan_vien (ma_nv, ho_ten, vai_tro, email) VALUES
(1, 'Lê Chinh',   'quan_tri',    'chinh@dt20.local'),
(2, 'Nguyễn Tín', 'quan_ly_gia', 'tin@dt20.local'),
(3, 'Trần Hải',   'ban_hang',    'hai@dt20.local')
ON CONFLICT (email) DO NOTHING;

INSERT INTO khach_hang (ma_kh, ho_ten, sdt, email, dia_chi) VALUES
(1, 'Khách hàng mẫu 1', '0901000001', 'kh1@dt20.local', 'TP. Hồ Chí Minh'),
(2, 'Khách hàng mẫu 2', '0901000002', 'kh2@dt20.local', 'Hà Nội')
ON CONFLICT (sdt) DO NOTHING;

-- Đặt ngữ cảnh nhân viên để Trigger T1 ghi đúng ma_nv & ly_do
SELECT set_config('app.ma_nv', '1', FALSE);
SELECT set_config('app.ly_do', 'Giá khởi tạo hệ thống', FALSE);

-- Chèn 3 sản phẩm mẫu (Trigger T1 sẽ tự động tạo 3 bản ghi khởi tạo trong lich_su_gia)
INSERT INTO san_pham (ma_sp, ma_dm, ten_sp, don_vi_tinh, gia_hien_tai, gia_san, gia_cap_nhat_luc) VALUES
(101, 1, 'Sữa tươi nguyên chất 1L', 'Hộp', 30000, 20000, TIMESTAMPTZ '2025-01-01 00:00:00+07'),
(102, 1, 'Cà phê rang xay 500g',    'Gói', 85000, 60000, TIMESTAMPTZ '2025-02-01 00:00:00+07'),
(103, 2, 'Bánh mì ngũ cốc',         'Ổ',   15000, 10000, TIMESTAMPTZ '2025-03-01 00:00:00+07');

-- Cập nhật giá qua UPDATE san_pham để Trigger T1 đóng khoảng cũ & mở khoảng mới
SELECT set_config('app.ma_nv', '2', FALSE);

SELECT set_config('app.ly_do', 'Điều chỉnh giá quý 1', FALSE);
UPDATE san_pham
   SET gia_hien_tai = 32000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-03-01 00:00:00+07'
 WHERE ma_sp = 101;

SELECT set_config('app.ly_do', 'Khuyến mãi mùa hè', FALSE);
UPDATE san_pham
   SET gia_hien_tai = 29000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-06-15 00:00:00+07'
 WHERE ma_sp = 101;

SELECT set_config('app.ly_do', 'Cập nhật giá cuối năm', FALSE);
UPDATE san_pham
   SET gia_hien_tai = 33000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-11-01 00:00:00+07'
 WHERE ma_sp = 101;

SELECT set_config('app.ly_do', 'Tăng giá nguyên liệu', FALSE);
UPDATE san_pham
   SET gia_hien_tai = 90000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-05-01 00:00:00+07'
 WHERE ma_sp = 102;

SELECT set_config('app.ly_do', 'Điều chỉnh giá trưa 10/04', FALSE);
UPDATE san_pham
   SET gia_hien_tai = 18000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-04-10 12:00:00+07'
 WHERE ma_sp = 103;

-- Đồng bộ lại bộ đếm IDENTITY sau khi chèn ID cố định
SELECT setval(pg_get_serial_sequence('danh_muc',   'ma_dm'), (SELECT COALESCE(MAX(ma_dm), 1) FROM danh_muc));
SELECT setval(pg_get_serial_sequence('nhan_vien',  'ma_nv'), (SELECT COALESCE(MAX(ma_nv), 1) FROM nhan_vien));
SELECT setval(pg_get_serial_sequence('khach_hang', 'ma_kh'), (SELECT COALESCE(MAX(ma_kh), 1) FROM khach_hang));
SELECT setval(pg_get_serial_sequence('san_pham',   'ma_sp'), (SELECT COALESCE(MAX(ma_sp), 1) FROM san_pham));

-- Bat lai Trigger T2 sau khi nap du lieu mau
-- Tac gia: Nguyễn Tín
ALTER TABLE san_pham
ENABLE TRIGGER trg_sp_kiem_tra_doi_gia;
-- Hoan tat giao dich nap du lieu
COMMIT;
