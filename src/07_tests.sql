-- ============================================================================
-- File: 07_tests.sql — Kiểm thử tự động (CLO2–CLO4)
-- Phần hiện có: Ca kiểm thử của Chinh (Schema, EXCLUDE, Trigger T1, MV V2, Đối soát R2/R3)
-- TODO (Thanh, Hợp, Tín, Hải, Mạnh): Bổ sung ≥ 2 ca kiểm thử (1 hợp lệ, 1 vi phạm) cho mỗi đối tượng
-- ============================================================================

SET timezone = 'Asia/Ho_Chi_Minh';

-- ----------------------------------------------------------------------------
-- TEST 1 (Chinh - T1 hợp lệ): Kiểm tra dòng thời gian SP101 tạo bởi Trigger T1
-- Kỳ vọng: 4 giai đoạn nối tiếp nhau không khe hở, chỉ có 1 dòng đang mở (33.000)
-- ----------------------------------------------------------------------------
SELECT ma_lsg, ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ly_do
FROM lich_su_gia
WHERE ma_sp = 101
ORDER BY hieu_luc_tu;

-- ----------------------------------------------------------------------------
-- TEST 2 (Chinh - T1 không đổi giá): UPDATE san_pham giữ nguyên gia_hien_tai
-- Kỳ vọng: Không sinh thêm dòng lịch sử rác
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_truoc INT;
    v_sau   INT;
BEGIN
    SELECT COUNT(*) INTO v_truoc FROM lich_su_gia WHERE ma_sp = 101;
    UPDATE san_pham SET ten_sp = ten_sp, gia_hien_tai = gia_hien_tai WHERE ma_sp = 101;
    SELECT COUNT(*) INTO v_sau FROM lich_su_gia WHERE ma_sp = 101;

    IF v_sau <> v_truoc THEN
        RAISE EXCEPTION 'FAIL TEST 2: Sinh dòng lịch sử rác (% -> %)', v_truoc, v_sau;
    END IF;
    RAISE NOTICE 'PASS TEST 2 (T1 không đổi giá): Số dòng giữ nguyên = %', v_sau;
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 3 (Chinh - Ràng buộc EXCLUDE vi phạm): Chèn khoảng chồng lấn vào lich_su_gia
-- Kỳ vọng: Bị chặn bởi ràng buộc ex_lsg_khong_chong_lan (SQLSTATE 23P01)
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ly_do)
    VALUES (
        101, 31000,
        TIMESTAMPTZ '2025-02-01 00:00:00+07',
        TIMESTAMPTZ '2025-04-01 00:00:00+07',
        'Test chèn chồng lấn'
    );
    RAISE EXCEPTION 'FAIL TEST 3: Khoảng chồng lấn không bị chặn!';
EXCEPTION
    WHEN exclusion_violation THEN
        RAISE NOTICE 'PASS TEST 3 (EXCLUDE R1): Chặn đúng khoảng chồng lấn -> %', SQLERRM;
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 4 (Chinh - V2 Materialized View): Làm mới CONCURRENTLY và xem kết quả
-- Kỳ vọng: Chạy thành công không lỗi và trả dữ liệu tổng hợp theo tháng
-- ----------------------------------------------------------------------------
REFRESH MATERIALIZED VIEW CONCURRENTLY mv_bien_dong_gia_thang;
SELECT * FROM mv_bien_dong_gia_thang;

-- ----------------------------------------------------------------------------
-- TEST 5 (Chinh - Đối soát toàn vẹn R2 & R3): Kỳ vọng cả 2 đều = 0 dòng vi phạm
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_loi_r2 INT;
    v_loi_r3 INT;
BEGIN
    -- R2: Mỗi SP đúng 1 dòng mở và giá khớp gia_hien_tai
    SELECT COUNT(*) INTO v_loi_r2
    FROM (
        SELECT sp.ma_sp
        FROM san_pham sp
        LEFT JOIN lich_su_gia l ON l.ma_sp = sp.ma_sp AND l.hieu_luc_den IS NULL
        GROUP BY sp.ma_sp, sp.gia_hien_tai
        HAVING COUNT(l.*) <> 1 OR MAX(l.gia_ban) <> sp.gia_hien_tai
    ) t;

    -- R3: Không có khe hở giữa 2 giai đoạn liên tiếp
    SELECT COUNT(*) INTO v_loi_r3
    FROM (
        SELECT ma_sp, hieu_luc_den,
               LEAD(hieu_luc_tu) OVER (PARTITION BY ma_sp ORDER BY hieu_luc_tu) AS tu_ke_tiep
        FROM lich_su_gia
    ) x
    WHERE hieu_luc_den IS DISTINCT FROM tu_ke_tiep;

    IF v_loi_r2 > 0 OR v_loi_r3 > 0 THEN
        RAISE EXCEPTION 'FAIL TEST 5: Lỗi đối soát R2=%, R3=%', v_loi_r2, v_loi_r3;
    END IF;
    RAISE NOTICE 'PASS TEST 5 (Đối soát R2 & R3): 0 lỗi toàn vẹn dữ liệu.';
END;
$$;
