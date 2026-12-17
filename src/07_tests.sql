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


-- ============================================================================
-- PHẦN CỦA HỢP: F1 fn_gia_tai_thoi_diem, F2 fn_dong_thoi_gian_gia
-- và minh chứng trọng tâm: 3 sản phẩm × 5 thời điểm
-- ============================================================================

-- Bảng kỳ vọng 3 SP × 5 thời điểm (tính tay từ dòng thời gian trong 02_data.sql)
--   t1 2025-01-15         : SP102, SP103 chưa mở bán -> NULL
--   t2 2025-03-01 00:00   : đúng mốc đổi giá SP101 và mốc mở bán SP103 -> lấy giá MỚI
--   t3 2025-04-10 12:00   : đúng mốc đổi giá SP103
--   t4 2025-07-01         : giữa giai đoạn
--   t5 2026-01-01         : khoảng đang mở (hieu_luc_den IS NULL)
DROP TABLE IF EXISTS pg_temp.hop_ky_vong_3x5;  -- pg_temp: không bao giờ đụng bảng thường trùng tên
CREATE TEMP TABLE hop_ky_vong_3x5 (ma_sp INT, moc TEXT, thoi_diem TIMESTAMPTZ, gia_mong_doi NUMERIC);
INSERT INTO hop_ky_vong_3x5 VALUES
(101, 't1', '2025-01-15 00:00:00+07', 30000),
(101, 't2', '2025-03-01 00:00:00+07', 32000),
(101, 't3', '2025-04-10 12:00:00+07', 32000),
(101, 't4', '2025-07-01 00:00:00+07', 29000),
(101, 't5', '2026-01-01 00:00:00+07', 33000),
(102, 't1', '2025-01-15 00:00:00+07', NULL),
(102, 't2', '2025-03-01 00:00:00+07', 85000),
(102, 't3', '2025-04-10 12:00:00+07', 85000),
(102, 't4', '2025-07-01 00:00:00+07', 90000),
(102, 't5', '2026-01-01 00:00:00+07', 90000),
(103, 't1', '2025-01-15 00:00:00+07', NULL),
(103, 't2', '2025-03-01 00:00:00+07', 15000),
(103, 't3', '2025-04-10 12:00:00+07', 18000),
(103, 't4', '2025-07-01 00:00:00+07', 18000),
(103, 't5', '2026-01-01 00:00:00+07', 18000);

-- ----------------------------------------------------------------------------
-- TEST 6 (Hợp - F1 hợp lệ, MINH CHỨNG 3 SP × 5 THỜI ĐIỂM)
-- Kỳ vọng: cột gia_ham khớp gia_mong_doi ở cả 15 ô
-- ----------------------------------------------------------------------------
SELECT k.ma_sp, k.moc, k.thoi_diem, k.gia_mong_doi,
       fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem) AS gia_ham,
       CASE WHEN fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem) IS NOT DISTINCT FROM k.gia_mong_doi
            THEN 'PASS' ELSE 'FAIL' END AS ket_qua
FROM hop_ky_vong_3x5 k
ORDER BY k.ma_sp, k.moc;

-- Bảng xoay 3 hàng × 5 cột để đưa vào báo cáo Mục 5
SELECT k.ma_sp,
       MAX(fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem)) FILTER (WHERE k.moc = 't1') AS t1_2025_01_15,
       MAX(fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem)) FILTER (WHERE k.moc = 't2') AS t2_2025_03_01,
       MAX(fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem)) FILTER (WHERE k.moc = 't3') AS t3_2025_04_10_12h,
       MAX(fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem)) FILTER (WHERE k.moc = 't4') AS t4_2025_07_01,
       MAX(fn_gia_tai_thoi_diem(k.ma_sp, k.thoi_diem)) FILTER (WHERE k.moc = 't5') AS t5_2026_01_01
FROM hop_ky_vong_3x5 k
GROUP BY k.ma_sp
ORDER BY k.ma_sp;

-- Kiểm chứng chéo bằng EXCEPT (kỳ vọng 0 dòng ở cả 2 phép so):
--   (a) kết quả hàm EXCEPT bảng kỳ vọng tính tay
--   (b) kết quả hàm EXCEPT cách tra độc lập bằng so sánh thường tu <= t < den
DO $$
DECLARE
    v_lech_ky_vong INT;
    v_lech_doc_lap INT;
BEGIN
    SELECT COUNT(*) INTO v_lech_ky_vong FROM (
        SELECT ma_sp, thoi_diem, fn_gia_tai_thoi_diem(ma_sp, thoi_diem) FROM hop_ky_vong_3x5
        EXCEPT
        SELECT ma_sp, thoi_diem, gia_mong_doi FROM hop_ky_vong_3x5
    ) a;

    SELECT COUNT(*) INTO v_lech_doc_lap FROM (
        SELECT ma_sp, thoi_diem, fn_gia_tai_thoi_diem(ma_sp, thoi_diem) FROM hop_ky_vong_3x5
        EXCEPT
        SELECT k.ma_sp, k.thoi_diem,
               (SELECT l.gia_ban FROM lich_su_gia l
                 WHERE l.ma_sp = k.ma_sp
                   AND l.hieu_luc_tu <= k.thoi_diem
                   AND (l.hieu_luc_den IS NULL OR k.thoi_diem < l.hieu_luc_den))
        FROM hop_ky_vong_3x5 k
    ) b;

    IF v_lech_ky_vong > 0 OR v_lech_doc_lap > 0 THEN
        RAISE EXCEPTION 'FAIL TEST 6: lệch kỳ vọng = % ô, lệch cách tra độc lập = % ô',
            v_lech_ky_vong, v_lech_doc_lap;
    END IF;
    RAISE NOTICE 'PASS TEST 6 (F1 hợp lệ): 15/15 ô khớp, EXCEPT = 0 dòng ở cả 2 phép kiểm chứng chéo';
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 6b (Hợp - F1 sát biên): lùi 1 micro giây trước mốc đổi giá phải ra giá CŨ
-- Kỳ vọng: SP101 tại t2 - 1µs = 30000; SP103 tại t3 - 1µs = 15000
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_101 NUMERIC := fn_gia_tai_thoi_diem(101, TIMESTAMPTZ '2025-03-01 00:00:00+07' - INTERVAL '1 microsecond');
    v_103 NUMERIC := fn_gia_tai_thoi_diem(103, TIMESTAMPTZ '2025-04-10 12:00:00+07' - INTERVAL '1 microsecond');
BEGIN
    IF v_101 IS DISTINCT FROM 30000 OR v_103 IS DISTINCT FROM 15000 THEN
        RAISE EXCEPTION 'FAIL TEST 6b: trước mốc 1µs ra SP101=%, SP103=%', v_101, v_103;
    END IF;
    RAISE NOTICE 'PASS TEST 6b (F1 sát biên): trước mốc 1µs SP101=30000, SP103=15000';
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 7 (Hợp - F1 vi phạm): Tra giá SP102 tại t1, trước ngày mở bán 2025-02-01
-- Kỳ vọng: NULL (không có giá), không báo lỗi
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_gia NUMERIC := fn_gia_tai_thoi_diem(102, TIMESTAMPTZ '2025-01-15 00:00:00+07');
BEGIN
    IF v_gia IS NOT NULL THEN
        RAISE EXCEPTION 'FAIL TEST 7: SP102 chưa mở bán mà vẫn trả giá %', v_gia;
    END IF;
    RAISE NOTICE 'PASS TEST 7 (F1 vi phạm - trước ngày mở bán): SP102 tại 2025-01-15 -> NULL';
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 8 (Hợp - F1 vi phạm): Mã SP không tồn tại, thời điểm NULL, mã SP NULL
-- Kỳ vọng: lần lượt báo lỗi no_data_found (P0002), null_value_not_allowed (22004) và 22004
-- ----------------------------------------------------------------------------
DO $$
BEGIN
    BEGIN
        PERFORM fn_gia_tai_thoi_diem(999999, TIMESTAMPTZ '2025-07-01 00:00:00+07');
        RAISE EXCEPTION 'FAIL TEST 8a: Sản phẩm không tồn tại mà không báo lỗi';
    EXCEPTION WHEN no_data_found THEN
        RAISE NOTICE 'PASS TEST 8a (F1 vi phạm - SP không tồn tại): %', SQLERRM;
    END;

    BEGIN
        PERFORM fn_gia_tai_thoi_diem(101, NULL);
        RAISE EXCEPTION 'FAIL TEST 8b: Thời điểm NULL mà không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'PASS TEST 8b (F1 vi phạm - thời điểm NULL): %', SQLERRM;
    END;

    BEGIN
        PERFORM fn_gia_tai_thoi_diem(NULL, TIMESTAMPTZ '2025-07-01 00:00:00+07');
        RAISE EXCEPTION 'FAIL TEST 8c: Mã SP NULL mà không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'PASS TEST 8c (F1 vi phạm - mã SP NULL): %', SQLERRM;
    END;
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 9 (Hợp - F2 hợp lệ): Dòng thời gian giá SP101
-- Kỳ vọng: 4 giai đoạn đầu 30000 -> 32000 -> 29000 -> 33000, giai đoạn 1 không có
--          giá trước/chênh lệch/%; GĐ2 +2000 (+6.67%), GĐ3 -3000 (-9.38%), GĐ4 +4000 (+13.79%)
-- So bằng IS DISTINCT FROM để cột NULL do lỗi cũng bị bắt (dùng <> thì NULL lọt qua).
-- (Chỉ xét 4 giai đoạn đầu để test không gãy khi test khác đổi giá SP101 ở thời điểm hiện tại)
-- ----------------------------------------------------------------------------
SELECT * FROM fn_dong_thoi_gian_gia(101);

DO $$
DECLARE
    v_chuoi TEXT;
    v_sai   INT;
BEGIN
    SELECT string_agg(gia_ban::TEXT, ' -> ' ORDER BY giai_doan) INTO v_chuoi
      FROM fn_dong_thoi_gian_gia(101) WHERE giai_doan <= 4;

    SELECT COUNT(*) INTO v_sai
    FROM (VALUES
        (1, 30000::NUMERIC, NULL::NUMERIC, NULL::NUMERIC, NULL::NUMERIC),
        (2, 32000, 30000,  2000,   6.67),
        (3, 29000, 32000, -3000,  -9.38),
        (4, 33000, 29000,  4000,  13.79)
    ) AS k(giai_doan, gia_ban, gia_truoc, chenh_lech, phan_tram)
    LEFT JOIN fn_dong_thoi_gian_gia(101) f USING (giai_doan)
    WHERE f.gia_ban    IS DISTINCT FROM k.gia_ban
       OR f.gia_truoc  IS DISTINCT FROM k.gia_truoc
       OR f.chenh_lech IS DISTINCT FROM k.chenh_lech
       OR f.phan_tram  IS DISTINCT FROM k.phan_tram;

    -- Chuỗi giá bắt thêm trường hợp thừa/thiếu/lặp giai đoạn mà phép so từng cột không thấy
    IF v_sai > 0 OR v_chuoi IS DISTINCT FROM '30000 -> 32000 -> 29000 -> 33000' THEN
        RAISE EXCEPTION 'FAIL TEST 9: % giai đoạn sai, chuỗi giá: %', v_sai, v_chuoi;
    END IF;
    RAISE NOTICE 'PASS TEST 9 (F2 hợp lệ): SP101 %', v_chuoi;
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 10 (Hợp - F2 vi phạm): Truyền mã SP không tồn tại
-- Kỳ vọng: 0 dòng, không báo lỗi
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_so_dong INT;
BEGIN
    SELECT COUNT(*) INTO v_so_dong FROM fn_dong_thoi_gian_gia(999999);
    IF v_so_dong <> 0 THEN
        RAISE EXCEPTION 'FAIL TEST 10: SP không tồn tại mà trả % dòng', v_so_dong;
    END IF;
    RAISE NOTICE 'PASS TEST 10 (F2 vi phạm - SP không tồn tại): 0 dòng';
END;
$$;

-- ----------------------------------------------------------------------------
-- TEST 11 (Hợp - Hiệu năng): EXPLAIN ANALYZE tra giá bằng GiST (@>) và so sánh thường
-- Sinh tạm 2.000 SP × 50 giai đoạn = 100.000 dòng, cộng 2.000 khoảng mở do T1 tự tạo khi thêm SP
-- (tổng 102.008 dòng cả 8 dòng mẫu), rồi ROLLBACK, không để lại dữ liệu.
-- Lưu ý: ROLLBACK không trả lại số IDENTITY đã cấp, nên ma_lsg sẽ nhảy ~102.000 sau mỗi lần chạy
-- (TEST 12 cũng tiêu thêm 1 số). Chỉ ảnh hưởng giá trị ma_lsg, không ảnh hưởng dữ liệu.
-- Không chạy file này bằng psql -1 / --single-transaction: ROLLBACK dưới đây sẽ hủy cả phần trước.
-- Ghi lại: loại scan (Index Scan dùng chỉ mục nào), Execution Time của từng cách.
-- ----------------------------------------------------------------------------
BEGIN;

INSERT INTO san_pham (ma_sp, ma_dm, ten_sp, gia_hien_tai, gia_san, gia_cap_nhat_luc)
SELECT 100000 + i, 1, 'SP đo hiệu năng ' || i, 50000, 10000, TIMESTAMPTZ '2026-01-01 00:00:00+07'
FROM generate_series(1, 2000) AS i;

INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ly_do)
SELECT 100000 + i,
       20000 + k * 100,
       TIMESTAMPTZ '2022-01-01 00:00:00+07' + (k * INTERVAL '7 days'),
       TIMESTAMPTZ '2022-01-01 00:00:00+07' + ((k + 1) * INTERVAL '7 days'),
       'Dữ liệu đo hiệu năng'
FROM generate_series(1, 2000) AS i, generate_series(0, 49) AS k;

ANALYZE lich_su_gia;

-- Cách 1: tstzrange @> t (cách F1 dùng) -> chỉ mục GiST của ràng buộc ex_lsg_khong_chong_lan
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT gia_ban FROM lich_su_gia
WHERE ma_sp = 101500
  AND tstzrange(hieu_luc_tu, hieu_luc_den, '[)') @> TIMESTAMPTZ '2022-06-15 10:00:00+07';

-- Cách 2: so sánh thường tu <= t < den -> chỉ mục B-tree idx_lsg_sp_tu (ma_sp, hieu_luc_tu DESC)
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT gia_ban FROM lich_su_gia
WHERE ma_sp = 101500
  AND hieu_luc_tu <= TIMESTAMPTZ '2022-06-15 10:00:00+07'
  AND (hieu_luc_den IS NULL OR TIMESTAMPTZ '2022-06-15 10:00:00+07' < hieu_luc_den);

-- Cách 3: so sánh thường nhưng lấy dòng có hieu_luc_tu lớn nhất <= t (ORDER BY ... LIMIT 1)
--         -> B-tree idx_lsg_sp_tu đọc đúng 1 dòng; để so công bằng với cách 1
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF)
SELECT gia_ban FROM lich_su_gia
WHERE ma_sp = 101500
  AND hieu_luc_tu <= TIMESTAMPTZ '2022-06-15 10:00:00+07'
  AND (hieu_luc_den IS NULL OR TIMESTAMPTZ '2022-06-15 10:00:00+07' < hieu_luc_den)
ORDER BY hieu_luc_tu DESC
LIMIT 1;

ROLLBACK;

-- ----------------------------------------------------------------------------
-- TEST 12 (Hợp - F1 hợp lệ, tham số mặc định): đổi giá SP101 rồi gọi F1(101) không truyền t
-- trong CÙNG giao dịch. Kỳ vọng: trả giá mới 40000 (mặc định clock_timestamp()).
-- Thay đổi được hoàn tác bằng khối con có EXCEPTION, không để lại dữ liệu (chỉ tiêu 1 số IDENTITY ma_lsg).
-- ----------------------------------------------------------------------------
DO $$
DECLARE
    v_gia NUMERIC;
BEGIN
    BEGIN
        UPDATE san_pham SET gia_hien_tai = 40000, gia_cap_nhat_luc = clock_timestamp()
         WHERE ma_sp = 101;
        v_gia := fn_gia_tai_thoi_diem(101);
        RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'hoan_tac_test_12';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'hoan_tac_test_12' THEN RAISE; END IF;
    END;

    IF v_gia IS DISTINCT FROM 40000 THEN
        RAISE EXCEPTION 'FAIL TEST 12: F1(101) mặc định ra % thay vì giá mới 40000', v_gia;
    END IF;
    IF (SELECT gia_hien_tai FROM san_pham WHERE ma_sp = 101) <> 33000 THEN
        RAISE EXCEPTION 'FAIL TEST 12: thay đổi giá không được hoàn tác';
    END IF;
    RAISE NOTICE 'PASS TEST 12 (F1 tham số mặc định): trả giá mới 40000 ngay trong giao dịch, đã hoàn tác';
END;
$$;
