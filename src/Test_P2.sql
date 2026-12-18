-- Tac gia: Le Van Manh. Dùng với bộ dữ liệu mẫu ban đầu.
-- Chạy toàn bộ trong cùng phiên. Không lưu thay đổi giá thử nghiệm.
BEGIN;
CREATE TEMP TABLE p2_goc ON COMMIT DROP AS SELECT * FROM san_pham;
CALL sp_doi_gia_theo_danh_muc(1,10,2,'Thử tăng 10%');
SELECT a.ma_sp,b.gia_hien_tai AS gia_cu,a.gia_hien_tai AS gia_moi
FROM san_pham a JOIN p2_goc b USING(ma_sp) WHERE a.ma_dm=1 ORDER BY 1;
DO $$
BEGIN
 IF EXISTS (SELECT FROM san_pham a JOIN p2_goc b USING(ma_sp)
 WHERE a.gia_hien_tai <> CASE WHEN b.ma_dm=1 THEN round(b.gia_hien_tai*1.1) ELSE b.gia_hien_tai END)
 OR (SELECT count(*) FROM lich_su_gia WHERE ly_do='Thử tăng 10%' AND ma_nv=2)<>5
 THEN RAISE EXCEPTION 'Sai giá tăng hoặc lịch sử'; END IF;
END $$;
CALL sp_doi_gia_theo_danh_muc(1,-5,2,'Thử giảm 5%');
DO $$
BEGIN
 IF EXISTS (SELECT FROM san_pham a JOIN p2_goc b USING(ma_sp)
 WHERE a.ma_dm=1 AND a.gia_hien_tai<>round(round(b.gia_hien_tai*1.1)*0.95))
 THEN RAISE EXCEPTION 'Sai giá giảm'; END IF;
END $$;
SELECT 'PASS: tang 10%, giam 5%' AS ket_qua;
ROLLBACK;

BEGIN;
UPDATE san_pham SET gia_san=16000 WHERE ma_sp=104;
CREATE TEMP TABLE p2_goc ON COMMIT DROP AS SELECT * FROM san_pham;
CREATE TEMP TABLE p2_ls ON COMMIT DROP AS SELECT * FROM lich_su_gia;
DO $$
BEGIN
 -- SP101 và 102 hợp lệ, SP104 giảm còn 15400 dưới sàn 16000.
 BEGIN
    CALL sp_doi_gia_theo_danh_muc(1,-30,2);
    RAISE EXCEPTION 'Không chặn giá dưới sàn';
 EXCEPTION WHEN SQLSTATE 'P2001' THEN
    IF SQLERRM NOT LIKE 'SP 104 %' THEN RAISE; END IF;
 END;
 IF EXISTS (TABLE san_pham EXCEPT TABLE p2_goc)
 OR EXISTS (TABLE p2_goc EXCEPT TABLE san_pham)
 OR EXISTS (TABLE lich_su_gia EXCEPT TABLE p2_ls)
 OR EXISTS (TABLE p2_ls EXCEPT TABLE lich_su_gia)
 THEN RAISE EXCEPTION 'Dữ liệu chưa hoàn tác đầy đủ'; END IF;
END $$;
SELECT 'PASS: rollback SP104' AS ket_qua, count(*) AS so_dong_lich_su FROM lich_su_gia;
ROLLBACK;
