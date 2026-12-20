-- ============================================================================
-- File: 02_data.sql — Dữ liệu mẫu đầy đủ, tái lập được 100% (CLO1)
-- Tác giả: Lê Chinh (khung khởi tạo), Phan Văn Hợp (3 SP minh chứng 101–103),
--          Nguyễn Quốc Tín (điều khiển T2 khi seed), Lê Văn Mạnh (mở rộng ≥20 danh mục, ≥200 đơn)
-- Hỗ trợ chạy KHÔNG LỖI ở cả 2 thứ tự:
--   (A) 01 -> 05 -> 06 -> 02 -> 03 -> 04 -> 07 (sinh lịch sử trực tiếp qua Trigger T1 & T5)
--   (B) 01 -> 02 -> 03 -> 04 -> 05 -> 06 -> 07 (thứ tự số thứ tự file chuẩn khi chấm tự động)
-- ============================================================================

SET timezone = 'Asia/Ho_Chi_Minh';

BEGIN;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM san_pham)
       OR EXISTS (SELECT 1 FROM danh_muc)
       OR EXISTS (SELECT 1 FROM nhan_vien)
       OR EXISTS (SELECT 1 FROM khach_hang) THEN
        RAISE EXCEPTION 'Đã có dữ liệu trong CSDL. Hãy chạy 01_schema.sql trước để làm sạch.';
    END IF;

    -- Tạm tắt Trigger T2 (nếu đã tạo ở bước 06) để nạp các mốc thời gian lịch sử năm 2025
    IF EXISTS (
        SELECT 1 FROM pg_trigger
        WHERE tgname = 'trg_sp_kiem_tra_doi_gia'
          AND tgrelid = 'san_pham'::regclass
    ) THEN
        EXECUTE 'ALTER TABLE san_pham DISABLE TRIGGER trg_sp_kiem_tra_doi_gia';
    END IF;
END $$;

-- 1. Danh mục gốc (3 danh mục đầu)
INSERT INTO danh_muc (ma_dm, ten_dm, ty_le_giam_toi_da, mo_ta) VALUES
(1, 'Đồ uống & Sữa',      30.00, 'Sữa tươi, cà phê, nước giải khát'),
(2, 'Thực phẩm khô',      25.00, 'Bánh mì, ngũ cốc, mì gói'),
(3, 'Gia dụng thiết yếu', 35.00, 'Đồ dùng gia đình hàng ngày')
ON CONFLICT (ten_dm) DO NOTHING;

-- 2. Nhân viên gốc
INSERT INTO nhan_vien (ma_nv, ho_ten, vai_tro, email) VALUES
(1, 'Lê Chinh',   'quan_tri',    'chinh@dt20.local'),
(2, 'Nguyễn Tín', 'quan_ly_gia', 'tin@dt20.local'),
(3, 'Trần Hải',   'ban_hang',    'hai@dt20.local')
ON CONFLICT (email) DO NOTHING;

-- 3. Khách hàng gốc
INSERT INTO khach_hang (ma_kh, ho_ten, sdt, email, dia_chi) VALUES
(1, 'Khách hàng mẫu 1', '0901000001', 'kh1@dt20.local', 'TP. Hồ Chí Minh'),
(2, 'Khách hàng mẫu 2', '0901000002', 'kh2@dt20.local', 'Hà Nội')
ON CONFLICT (sdt) DO NOTHING;

-- 4. Ba sản phẩm minh chứng cố định cho bảng 3 SP × 5 thời điểm (SP101, SP102, SP103)
SELECT set_config('app.ma_nv', '1', TRUE);
SELECT set_config('app.ly_do', 'Giá khởi tạo hệ thống', TRUE);

INSERT INTO san_pham (ma_sp, ma_dm, ten_sp, don_vi_tinh, gia_hien_tai, gia_san, gia_cap_nhat_luc) VALUES
(101, 1, 'Sữa tươi nguyên chất 1L', 'Hộp', 30000, 20000, TIMESTAMPTZ '2025-01-01 00:00:00+07'),
(102, 1, 'Cà phê rang xay 500g',    'Gói', 85000, 60000, TIMESTAMPTZ '2025-02-01 00:00:00+07'),
(103, 2, 'Bánh mì ngũ cốc',         'Ổ',   15000, 10000, TIMESTAMPTZ '2025-03-01 00:00:00+07');

SELECT set_config('app.ma_nv', '2', TRUE);

SELECT set_config('app.ly_do', 'Điều chỉnh giá quý 1', TRUE);
UPDATE san_pham
   SET gia_hien_tai = 32000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-03-01 00:00:00+07'
 WHERE ma_sp = 101;

SELECT set_config('app.ly_do', 'Khuyến mãi mùa hè', TRUE);
UPDATE san_pham
   SET gia_hien_tai = 29000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-06-15 00:00:00+07'
 WHERE ma_sp = 101;

SELECT set_config('app.ly_do', 'Cập nhật giá cuối năm', TRUE);
UPDATE san_pham
   SET gia_hien_tai = 33000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-11-01 00:00:00+07'
 WHERE ma_sp = 101;

SELECT set_config('app.ly_do', 'Tăng giá nguyên liệu', TRUE);
UPDATE san_pham
   SET gia_hien_tai = 90000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-05-01 00:00:00+07'
 WHERE ma_sp = 102;

SELECT set_config('app.ly_do', 'Điều chỉnh giá trưa 10/04', TRUE);
UPDATE san_pham
   SET gia_hien_tai = 18000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-04-10 12:00:00+07'
 WHERE ma_sp = 103;

-- 5. Mở rộng quy mô dữ liệu chuẩn CLO1 (Tac gia: Lê Văn Mạnh)
--    Tổng: 20 danh mục, 10 nhân viên, 50 khách hàng, 60 sản phẩm, 122 lịch sử giá, 250 đơn hàng
INSERT INTO danh_muc (ma_dm, ten_dm)
SELECT i + 3, ten
FROM unnest(ARRAY[
    'Gạo', 'Dầu ăn', 'Nước mắm', 'Gia vị', 'Bánh quy', 'Trà',
    'Hạt dinh dưỡng', 'Trái cây', 'Rau củ', 'Thực phẩm đông lạnh',
    'Đồ hộp', 'Giấy vệ sinh', 'Nước giặt', 'Dầu gội', 'Kem đánh răng',
    'Đồ dùng bếp', 'Văn phòng phẩm'
]) WITH ORDINALITY AS d(ten, i);

INSERT INTO nhan_vien (ma_nv, ho_ten, vai_tro, email)
SELECT i, 'Nhân viên ' || i, 'ban_hang', 'nv' || i || '@dt20.local'
FROM generate_series(4, 10) AS i;

INSERT INTO khach_hang (ma_kh, ho_ten, sdt, email)
SELECT i, 'Khách hàng mẫu ' || i, '0901' || lpad(i::text, 6, '0'), 'kh' || i || '@dt20.local'
FROM generate_series(3, 50) AS i;

SELECT set_config('app.ly_do', 'Giá niêm yết ban đầu', TRUE);
INSERT INTO san_pham (ma_sp, ma_dm, ten_sp, don_vi_tinh, gia_hien_tai, gia_san, gia_cap_nhat_luc)
SELECT 104 + i, d.ma_dm, d.ten_dm || ' - mẫu ' || (1 + i / 20), 'Đơn vị',
       20000 + 2000 * i, 15000 + 1000 * i, TIMESTAMPTZ '2025-01-01 08:00:00+07'
FROM generate_series(0, 56) AS i
JOIN danh_muc d ON d.ma_dm = 1 + i % 20
ORDER BY i;

SELECT set_config('app.ly_do', 'Điều chỉnh giá tháng 7', TRUE);
UPDATE san_pham
   SET gia_hien_tai = gia_hien_tai + 2000,
       gia_cap_nhat_luc = TIMESTAMPTZ '2025-07-01 00:00:00+07'
 WHERE ma_sp BETWEEN 104 AND 160;

-- Nếu chạy theo thứ tự tên file 01 -> 02 -> 03 -> 04 -> 05 -> 06 -> 07 (khi T1 chưa tạo),
-- đồng bộ chính xác 122 bản ghi lich_su_gia khớp 100% với dữ liệu do Trigger T1 sinh ra:
DO $$
BEGIN
    IF (SELECT COUNT(*) FROM lich_su_gia) = 0 THEN
        INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ma_nv, ly_do) VALUES
        (101, 30000, TIMESTAMPTZ '2025-01-01 00:00:00+07', TIMESTAMPTZ '2025-03-01 00:00:00+07', 1, 'Giá khởi tạo hệ thống'),
        (102, 85000, TIMESTAMPTZ '2025-02-01 00:00:00+07', TIMESTAMPTZ '2025-05-01 00:00:00+07', 1, 'Giá khởi tạo hệ thống'),
        (103, 15000, TIMESTAMPTZ '2025-03-01 00:00:00+07', TIMESTAMPTZ '2025-04-10 12:00:00+07', 1, 'Giá khởi tạo hệ thống'),
        (101, 32000, TIMESTAMPTZ '2025-03-01 00:00:00+07', TIMESTAMPTZ '2025-06-15 00:00:00+07', 2, 'Điều chỉnh giá quý 1'),
        (101, 29000, TIMESTAMPTZ '2025-06-15 00:00:00+07', TIMESTAMPTZ '2025-11-01 00:00:00+07', 2, 'Khuyến mãi mùa hè'),
        (101, 33000, TIMESTAMPTZ '2025-11-01 00:00:00+07', NULL,                                 2, 'Cập nhật giá cuối năm'),
        (102, 90000, TIMESTAMPTZ '2025-05-01 00:00:00+07', NULL,                                 2, 'Tăng giá nguyên liệu'),
        (103, 18000, TIMESTAMPTZ '2025-04-10 12:00:00+07', NULL,                                 2, 'Điều chỉnh giá trưa 10/04');

        INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ma_nv, ly_do)
        SELECT sp.ma_sp, sp.gia_hien_tai - 2000,
               TIMESTAMPTZ '2025-01-01 08:00:00+07', TIMESTAMPTZ '2025-07-01 00:00:00+07',
               2, 'Giá niêm yết ban đầu'
        FROM san_pham sp
        WHERE sp.ma_sp BETWEEN 104 AND 160
        ORDER BY sp.ma_sp;

        INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ma_nv, ly_do)
        SELECT sp.ma_sp, sp.gia_hien_tai,
               TIMESTAMPTZ '2025-07-01 00:00:00+07', NULL,
               2, 'Điều chỉnh giá tháng 7'
        FROM san_pham sp
        WHERE sp.ma_sp BETWEEN 104 AND 160
        ORDER BY sp.ma_sp;
    END IF;
END $$;

-- 6. Sinh 250 đơn hàng × 3 mặt hàng = 750 chi tiết đơn hàng (tái lập bằng setseed)
SELECT setseed(0.20);

INSERT INTO don_hang (ma_dh, ma_kh, ma_nv, ngay_dat)
SELECT i, 1 + (i - 1) % 50, 3 + (i - 1) % 8,
       TIMESTAMPTZ '2025-03-01 09:00:00+07' + (i - 1) * INTERVAL '1 day'
FROM generate_series(1, 250) AS i
ORDER BY i;

INSERT INTO chi_tiet_don_hang (ma_dh, ma_sp, so_luong, don_gia)
SELECT h.ma_dh, g.ma_sp, 1 + floor(random() * 4)::INT, g.gia_ban
FROM don_hang h
CROSS JOIN generate_series(0, 2) AS k
JOIN lich_su_gia g ON TRUE
WHERE g.ma_sp = 101 + (h.ma_dh - 1 + 17 * k) % 60
  AND h.ngay_dat <@ tstzrange(g.hieu_luc_tu, g.hieu_luc_den, '[)')
ORDER BY h.ma_dh, k;

UPDATE don_hang h
   SET tong_tien = t.tong
  FROM (
      SELECT ma_dh, SUM(so_luong * don_gia) AS tong
      FROM chi_tiet_don_hang
      GROUP BY ma_dh
  ) t
 WHERE h.ma_dh = t.ma_dh;

-- Kiểm tra đối soát dữ liệu mẫu
DO $$
BEGIN
    IF (SELECT COUNT(*) FROM lich_su_gia) <> 122
       OR (SELECT COUNT(*) FROM don_hang) <> 250
       OR EXISTS (
           SELECT h.ma_dh
           FROM don_hang h
           LEFT JOIN chi_tiet_don_hang c USING (ma_dh)
           GROUP BY h.ma_dh
           HAVING COUNT(c.ma_sp) <> 3 OR SUM(c.so_luong * c.don_gia) <> h.tong_tien
       ) THEN
        RAISE EXCEPTION 'Kiểm tra lịch sử giá (122) và tổng đơn hàng (250) thất bại';
    END IF;

    -- Bật lại Trigger T2 nếu đã tồn tại
    IF EXISTS (
        SELECT 1 FROM pg_trigger
        WHERE tgname = 'trg_sp_kiem_tra_doi_gia'
          AND tgrelid = 'san_pham'::regclass
    ) THEN
        EXECUTE 'ALTER TABLE san_pham ENABLE TRIGGER trg_sp_kiem_tra_doi_gia';
    END IF;
END $$;

-- Đồng bộ lại toàn bộ bộ đếm IDENTITY
SELECT setval(pg_get_serial_sequence('danh_muc',   'ma_dm'), (SELECT COALESCE(MAX(ma_dm), 1) FROM danh_muc));
SELECT setval(pg_get_serial_sequence('nhan_vien',  'ma_nv'), (SELECT COALESCE(MAX(ma_nv), 1) FROM nhan_vien));
SELECT setval(pg_get_serial_sequence('khach_hang', 'ma_kh'), (SELECT COALESCE(MAX(ma_kh), 1) FROM khach_hang));
SELECT setval(pg_get_serial_sequence('san_pham',   'ma_sp'), (SELECT COALESCE(MAX(ma_sp), 1) FROM san_pham));
SELECT setval(pg_get_serial_sequence('don_hang',   'ma_dh'), (SELECT COALESCE(MAX(ma_dh), 1) FROM don_hang));

-- Xóa ngữ cảnh tạm sau khi seed
SELECT set_config('app.ma_nv', '', TRUE);
SELECT set_config('app.ly_do', '', TRUE);

COMMIT;

SELECT (SELECT COUNT(*) FROM danh_muc)          AS danh_muc,
       (SELECT COUNT(*) FROM san_pham)          AS san_pham,
       (SELECT COUNT(*) FROM lich_su_gia)       AS lich_su_gia,
       (SELECT COUNT(*) FROM don_hang)          AS don_hang,
       (SELECT COUNT(*) FROM chi_tiet_don_hang) AS chi_tiet_don_hang;
