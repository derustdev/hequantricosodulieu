-- Cac phep thu bo sung cho bao cao DT20 (BS1-BS11). Chay sau khi da nap src/01 den src/07.
-- Moi ca tu hoan tac; mot so lenh CO CHU Y gay loi nen khong dat ON_ERROR_STOP.
\set VERBOSITY verbose
SELECT version();
\echo === 1. T1 vi pham: da co don dat vao ngay mai, doi gia ngay hom nay -> buoc dong khoang bi T4 chan
BEGIN;
INSERT INTO don_hang(ma_dh,ma_kh,ma_nv,ngay_dat) VALUES (9001,1,3,clock_timestamp()+interval '1 day');
INSERT INTO chi_tiet_don_hang(ma_dh,ma_sp,so_luong) VALUES (9001,101,1);
SAVEPOINT s;
UPDATE san_pham SET gia_hien_tai=34000 WHERE ma_sp=101;
ROLLBACK TO s;
SELECT gia_hien_tai,(SELECT count(*) FROM lich_su_gia WHERE ma_sp=101) AS so_dong_lich_su FROM san_pham WHERE ma_sp=101;
ROLLBACK;
\echo === 2. trg_ctdh_cong_tien vi pham: tong tien vuot NUMERIC(14,0)
BEGIN;
INSERT INTO don_hang(ma_dh,ma_kh,ma_nv,ngay_dat) VALUES (9002,1,3,'2025-06-01+07');
SAVEPOINT s;
INSERT INTO chi_tiet_don_hang(ma_dh,ma_sp,so_luong) VALUES (9002,102,2147483647);
ROLLBACK TO s;
SELECT tong_tien,(SELECT count(*) FROM chi_tiet_don_hang WHERE ma_dh=9002) AS so_chi_tiet FROM don_hang WHERE ma_dh=9002;
ROLLBACK;
\echo === 3. Xoa doan lich su dau tien (chua co don) roi doi soat R2, R3
BEGIN;
DELETE FROM lich_su_gia WHERE ma_sp=101 AND hieu_luc_tu='2025-01-01+07';
SELECT fn_gia_tai_thoi_diem(101,'2025-01-15+07') AS gia_t1;
WITH r2 AS (SELECT s.ma_sp FROM san_pham s LEFT JOIN lich_su_gia l ON l.ma_sp=s.ma_sp AND l.hieu_luc_den IS NULL
 GROUP BY s.ma_sp,s.gia_hien_tai HAVING COUNT(l.ma_lsg)<>1 OR MAX(l.gia_ban) IS DISTINCT FROM s.gia_hien_tai),
moc AS (SELECT ma_sp,hieu_luc_den,LEAD(hieu_luc_tu) OVER (PARTITION BY ma_sp ORDER BY hieu_luc_tu) AS moc_sau FROM lich_su_gia)
SELECT 'R2' AS quy_tac,COUNT(*) FROM r2 UNION ALL SELECT 'R3',COUNT(DISTINCT ma_sp) FROM moc WHERE moc_sau IS NOT NULL AND hieu_luc_den IS DISTINCT FROM moc_sau ORDER BY 1;
ROLLBACK;
\echo === 4. Sua don_gia, xoa chi tiet, doi ngay_dat sau khi lap don
BEGIN; UPDATE chi_tiet_don_hang SET don_gia=1 WHERE ma_dh=1; ROLLBACK;
BEGIN; DELETE FROM chi_tiet_don_hang WHERE ma_dh=1; SELECT tong_tien FROM don_hang WHERE ma_dh=1; ROLLBACK;
BEGIN; UPDATE don_hang SET ngay_dat='2025-12-01+07' WHERE ma_dh=1; ROLLBACK;
\echo === 5. Dat gia co hieu luc sau 7 ngay
BEGIN; UPDATE san_pham SET gia_hien_tai=34000,gia_cap_nhat_luc=now()+interval '7 days' WHERE ma_sp=101;
SELECT gia_hien_tai, fn_gia_tai_thoi_diem(101) AS f1_bay_gio, fn_gia_tai_thoi_diem(101,now()+interval '8 days') AS f1_sau_8_ngay FROM san_pham WHERE ma_sp=101; ROLLBACK;
\echo === 6. Sua gia cua dong da dong nhung chua co don
BEGIN; UPDATE lich_su_gia SET gia_ban=1 WHERE ma_sp=101 AND hieu_luc_tu='2025-01-01+07'; ROLLBACK;
\echo === 7. P2 giam 40% danh muc 1 (toi da 30%)
CALL sp_doi_gia_theo_danh_muc(1,-40,2);
\echo === 8. Chen chong lan khi T3 bat, roi khi T3 tam tat
INSERT INTO lich_su_gia(ma_sp,gia_ban,hieu_luc_tu,hieu_luc_den) VALUES (101,31000,'2025-02-01+07','2025-04-01+07');
BEGIN; ALTER TABLE lich_su_gia DISABLE TRIGGER trg_lsg_chan_chong_lan;
INSERT INTO lich_su_gia(ma_sp,gia_ban,hieu_luc_tu,hieu_luc_den) VALUES (101,31000,'2025-02-01+07','2025-04-01+07'); ROLLBACK;
\echo === 9. WITHOUT OVERLAPS cua PostgreSQL 18
BEGIN; CREATE TEMP TABLE thu(ma_sp int, khoang tstzrange, gia numeric, PRIMARY KEY (ma_sp, khoang WITHOUT OVERLAPS));
INSERT INTO thu VALUES (101,'[2025-01-01,2025-03-01)',30000),(101,'[2025-03-01,2025-06-15)',32000);
INSERT INTO thu VALUES (101,'[2025-02-01,2025-04-01)',31000); ROLLBACK;
\echo === 10. V1 khop gia_hien_tai; tong F4 so voi chi tiet don hoan thanh
SELECT count(*) AS so_dong, count(*) FILTER (WHERE v.gia_hien_hanh=s.gia_hien_tai) AS so_khop FROM v_gia_hien_hanh v JOIN san_pham s USING (ma_sp);
SELECT (SELECT sum(doanh_thu) FROM fn_doanh_thu_theo_giai_doan_gia()) AS tong_f4,
 (SELECT sum(c.so_luong*c.don_gia) FROM chi_tiet_don_hang c JOIN don_hang h USING (ma_dh) WHERE h.trang_thai='hoan_thanh') AS tong_truc_tiep;
\echo === 11. Lap don voi san pham ngung ban
BEGIN; UPDATE san_pham SET trang_thai='ngung_ban' WHERE ma_sp=101;
CALL sp_tao_don_hang(1,3,'2025-06-01+07','[{"ma_sp":101,"so_luong":1}]'::JSONB,NULL,NULL); ROLLBACK;
