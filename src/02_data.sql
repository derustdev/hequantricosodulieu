-- ============================================================================
-- File: 02_data.sql — Dữ liệu mẫu khởi đầu (tái lập được)
-- Ghi chú: Chinh tạo dữ liệu tối thiểu để kiểm thử lược đồ, T1 và V2.
-- Tac gia: Le Van Manh (mở rộng dữ liệu và đối soát)
-- Chạy sau 01_schema và 06_triggers trên CSDL trống.
BEGIN;
DO $$
BEGIN
 IF EXISTS (SELECT FROM san_pham) OR EXISTS (SELECT FROM danh_muc)
 OR EXISTS (SELECT FROM nhan_vien) OR EXISTS (SELECT FROM khach_hang)
 THEN RAISE EXCEPTION 'Đã có dữ liệu. Dừng để tránh ghi trùng.'; END IF;
END $$;
-- Đã có (Hợp): SP101, SP102, SP103 bên dưới là 3 sản phẩm minh chứng cho bảng 3×5 (TEST 6).
-- ============================================================================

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

-- Tac gia: Le Van Manh
INSERT INTO danh_muc(ma_dm,ten_dm)
SELECT i+3,ten FROM unnest(ARRAY['Gạo','Dầu ăn','Nước mắm','Gia vị','Bánh quy','Trà','Hạt dinh dưỡng','Trái cây','Rau củ','Thực phẩm đông lạnh','Đồ hộp','Giấy vệ sinh','Nước giặt','Dầu gội','Kem đánh răng','Đồ dùng bếp','Văn phòng phẩm']) WITH ORDINALITY AS d(ten,i);

INSERT INTO nhan_vien(ma_nv,ho_ten,vai_tro,email)
SELECT i,'Nhân viên '||i,'ban_hang','nv'||i||'@dt20.local' FROM generate_series(4,10) i;
INSERT INTO khach_hang(ma_kh,ho_ten,sdt,email)
SELECT i,'Khách hàng mẫu '||i,'0901'||lpad(i::text,6,'0'),'kh'||i||'@dt20.local' FROM generate_series(3,50) i;

SELECT set_config('app.ly_do','Giá niêm yết ban đầu',true);
INSERT INTO san_pham(ma_sp,ma_dm,ten_sp,don_vi_tinh,gia_hien_tai,gia_san,gia_cap_nhat_luc)
SELECT 104+i,d.ma_dm,d.ten_dm||' - mẫu '||(1+i/20),'Đơn vị',
 20000+2000*i,15000+1000*i,TIMESTAMPTZ '2025-01-01 08:00+07'
FROM generate_series(0,56) i JOIN danh_muc d ON d.ma_dm=1+i%20 ORDER BY i;

SELECT set_config('app.ly_do','Điều chỉnh giá tháng 7',true);
UPDATE san_pham SET gia_hien_tai=gia_hien_tai+2000,
 gia_cap_nhat_luc=TIMESTAMPTZ '2025-07-01 00:00+07' WHERE ma_sp BETWEEN 104 AND 160;

-- Mỗi đơn có 3 mã khác nhau. Chốt đơn giá theo thời điểm đặt hàng.
SELECT setseed(0.20);
INSERT INTO don_hang(ma_dh,ma_kh,ma_nv,ngay_dat)
SELECT i,1+(i-1)%50,3+(i-1)%8,
 TIMESTAMPTZ '2025-03-01 09:00+07'+(i-1)*interval '1 day'
FROM generate_series(1,250) i ORDER BY i;

INSERT INTO chi_tiet_don_hang(ma_dh,ma_sp,so_luong,don_gia)
SELECT h.ma_dh,g.ma_sp,1+floor(random()*4)::int,g.gia_ban
FROM don_hang h CROSS JOIN generate_series(0,2) k
JOIN lich_su_gia g ON true
WHERE g.ma_sp=101+(h.ma_dh-1+17*k)%60
 AND h.ngay_dat <@ tstzrange(g.hieu_luc_tu,g.hieu_luc_den,'[)')
ORDER BY h.ma_dh,k;

UPDATE don_hang h SET tong_tien=t.tong FROM
 (SELECT ma_dh,sum(so_luong*don_gia) tong FROM chi_tiet_don_hang GROUP BY ma_dh) t
WHERE h.ma_dh=t.ma_dh;

DO $$
BEGIN
 IF (SELECT count(*) FROM lich_su_gia)<>122 OR
 (SELECT count(*) FROM don_hang)<>250 OR EXISTS (
 SELECT h.ma_dh FROM don_hang h LEFT JOIN chi_tiet_don_hang c USING(ma_dh)
 GROUP BY h.ma_dh HAVING count(c.ma_sp)<>3 OR sum(c.so_luong*c.don_gia)<>h.tong_tien)
 THEN RAISE EXCEPTION 'Kiểm tra trigger, lịch sử giá và tổng đơn thất bại'; END IF;
END $$;
SELECT setval(pg_get_serial_sequence('don_hang','ma_dh'),250);
-- Đồng bộ lại bộ đếm IDENTITY sau khi chèn ID cố định
SELECT setval(pg_get_serial_sequence('danh_muc',   'ma_dm'), (SELECT COALESCE(MAX(ma_dm), 1) FROM danh_muc));
SELECT setval(pg_get_serial_sequence('nhan_vien',  'ma_nv'), (SELECT COALESCE(MAX(ma_nv), 1) FROM nhan_vien));
SELECT setval(pg_get_serial_sequence('khach_hang', 'ma_kh'), (SELECT COALESCE(MAX(ma_kh), 1) FROM khach_hang));
SELECT setval(pg_get_serial_sequence('san_pham',   'ma_sp'), (SELECT COALESCE(MAX(ma_sp), 1) FROM san_pham));

COMMIT;
SELECT (SELECT count(*) FROM danh_muc) AS danh_muc,
 (SELECT count(*) FROM san_pham) AS san_pham,
 (SELECT count(*) FROM lich_su_gia) AS lich_su_gia,
 (SELECT count(*) FROM don_hang) AS don_hang,
 (SELECT count(*) FROM chi_tiet_don_hang) AS chi_tiet;
