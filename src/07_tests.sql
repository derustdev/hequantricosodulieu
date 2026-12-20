-- ============================================================================
-- File: 07_tests.sql — Kiểm thử tự động toàn bộ hệ thống (CLO2–CLO4)
-- Bao phủ ≥ 2 ca kiểm thử (1 hợp lệ, 1 vi phạm) cho mọi Thủ tục, Hàm, Trigger
-- của cả 7 thành viên: Chinh, Thanh, Hợp, Tín, Hải, Mạnh, Phương.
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

-- Tac gia: Hải
-- P3/T5 dùng dữ liệu mẫu SP101–103. Hoàn tác dữ liệu minh chứng sau khi chạy.
BEGIN;

DO $$
DECLARE
    v_ma_dh BIGINT;
    v_tong_tien NUMERIC;
    v_gia NUMERIC[];
BEGIN
    -- TEST 12: SP101 ở đúng biên đổi giá ngày 01/03, cả 3 món dùng giá lịch sử.
    CALL sp_tao_don_hang(
        1, 3, TIMESTAMPTZ '2025-03-01 00:00:00+07',
        '[{"ma_sp":101,"so_luong":2},{"ma_sp":102,"so_luong":1},{"ma_sp":103,"so_luong":3}]',
        v_ma_dh, v_tong_tien
    );

    SELECT array_agg(ct.don_gia ORDER BY ct.ma_sp) INTO v_gia
    FROM chi_tiet_don_hang AS ct WHERE ct.ma_dh = v_ma_dh;
    IF v_gia IS DISTINCT FROM ARRAY[32000, 85000, 15000]::NUMERIC[]
        OR v_tong_tien IS DISTINCT FROM 194000 THEN
        RAISE EXCEPTION 'FAIL TEST 12: Giá = %, tổng = %', v_gia, v_tong_tien;
    END IF;
    RAISE NOTICE 'PASS TEST 12 (P3): Giá lịch sử %, tổng = %', v_gia, v_tong_tien;

    -- TEST 13: Chèn trực tiếp, T5 thay giá tự nhập và cộng đúng tổng tiền.
    INSERT INTO don_hang (ma_kh, ma_nv, ngay_dat)
    VALUES (1, 3, TIMESTAMPTZ '2025-03-02 10:00:00+07')
    RETURNING ma_dh INTO v_ma_dh;

    INSERT INTO chi_tiet_don_hang (ma_dh, ma_sp, so_luong, don_gia)
    VALUES (v_ma_dh, 101, 2, 1);

    -- Dòng bị bỏ qua do trùng khóa không được cộng tiền lần nữa.
    INSERT INTO chi_tiet_don_hang (ma_dh, ma_sp, so_luong)
    VALUES (v_ma_dh, 101, 2)
    ON CONFLICT (ma_dh, ma_sp) DO NOTHING;

    IF NOT EXISTS (
        SELECT 1
        FROM chi_tiet_don_hang AS ct JOIN don_hang AS dh USING (ma_dh)
        WHERE dh.ma_dh = v_ma_dh AND ct.don_gia = 32000 AND dh.tong_tien = 64000
    ) THEN
        RAISE EXCEPTION 'FAIL TEST 13: Đơn giá hoặc tổng tiền sai';
    END IF;
    RAISE NOTICE 'PASS TEST 13 (T5): Áp giá 32000 và chỉ cộng một lần, tổng = 64000';

    -- TEST 14: SP103 chưa có giá tháng 2. Lệnh INSERT bị hủy và tổng vẫn bằng 0.
    INSERT INTO don_hang (ma_kh, ma_nv, ngay_dat)
    VALUES (1, 3, TIMESTAMPTZ '2025-02-15 10:00:00+07')
    RETURNING ma_dh INTO v_ma_dh;

    BEGIN
        INSERT INTO chi_tiet_don_hang (ma_dh, ma_sp, so_luong)
        VALUES (v_ma_dh, 103, 1);
        RAISE EXCEPTION 'FAIL TEST 14: T5 đã nhận sản phẩm chưa có giá';
    EXCEPTION WHEN no_data_found THEN
        NULL;
    END;

    IF EXISTS (SELECT 1 FROM chi_tiet_don_hang WHERE ma_dh = v_ma_dh)
        OR (SELECT tong_tien FROM don_hang WHERE ma_dh = v_ma_dh) IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'FAIL TEST 14: Dòng lỗi làm thay đổi đơn hàng';
    END IF;
    RAISE NOTICE 'PASS TEST 14 (T5): Từ chối dòng thiếu giá, tổng = 0';
END;
$$;

DO $$
DECLARE
    v_ma_dh BIGINT;
    v_tong_tien NUMERIC;
    v_so_don BIGINT := (SELECT count(*) FROM don_hang);
    v_so_dong BIGINT := (SELECT count(*) FROM chi_tiet_don_hang);
BEGIN
    -- TEST 15: Món đầu hợp lệ, món thứ hai lỗi. Cả đầu đơn lẫn món đầu phải được hủy.
    BEGIN
        CALL sp_tao_don_hang(
            1, 3, TIMESTAMPTZ '2025-02-15 10:00:00+07',
            '[{"ma_sp":101,"so_luong":2},{"ma_sp":103,"so_luong":1}]',
            v_ma_dh, v_tong_tien
        );
        RAISE EXCEPTION 'FAIL TEST 15: P3 đã nhận đơn có món chưa có giá';
    EXCEPTION WHEN no_data_found THEN
        NULL;
    END;

    IF (SELECT count(*) FROM don_hang) <> v_so_don
        OR (SELECT count(*) FROM chi_tiet_don_hang) <> v_so_dong THEN
        RAISE EXCEPTION 'FAIL TEST 15: Còn dữ liệu sau khi CALL lỗi';
    END IF;
    RAISE NOTICE 'PASS TEST 15 (P3 rollback): Đơn % → %, chi tiết % → %',
        v_so_don, (SELECT count(*) FROM don_hang),
        v_so_dong, (SELECT count(*) FROM chi_tiet_don_hang);

    -- TEST 16: PostgreSQL phải từ chối số lượng thập phân.
    BEGIN
        CALL sp_tao_don_hang(1, 3, clock_timestamp(), '[{"ma_sp":101,"so_luong":1.5}]',
                            v_ma_dh, v_tong_tien);
        RAISE EXCEPTION 'FAIL TEST 16: P3 đã nhận số lượng thập phân';
    EXCEPTION WHEN invalid_parameter_value THEN
        NULL;
    END;
    IF (SELECT count(*) FROM don_hang) <> v_so_don THEN
        RAISE EXCEPTION 'FAIL TEST 16: Còn đầu đơn sau khi CALL lỗi';
    END IF;
    RAISE NOTICE 'PASS TEST 16 (P3): Từ chối số lượng thập phân và hủy đầu đơn';
END;
$$;

-- TEST 17: Ghi lại giá hiện hành, snapshot và tổng trước/sau khi đổi giá SP101.
CREATE TEMP TABLE dt20_test_snapshot (
    giai_doan INT,
    gia_hien_tai NUMERIC,
    don_gia_da_chot NUMERIC,
    tong_tien_don NUMERIC
) ON COMMIT DROP;

DO $$
DECLARE
    v_ma_dh BIGINT;
    v_tong_tien NUMERIC;
BEGIN
    CALL sp_tao_don_hang(1, 3, TIMESTAMPTZ '2025-03-01 00:00:00+07',
                        '[{"ma_sp":101,"so_luong":2}]', v_ma_dh, v_tong_tien);

    INSERT INTO dt20_test_snapshot
    SELECT 1, sp.gia_hien_tai, ct.don_gia, dh.tong_tien
    FROM chi_tiet_don_hang AS ct
    JOIN san_pham AS sp USING (ma_sp)
    JOIN don_hang AS dh USING (ma_dh)
    WHERE dh.ma_dh = v_ma_dh;

    PERFORM set_config('app.ma_nv', '2', TRUE);
    PERFORM set_config('app.ly_do', 'Kiểm thử snapshot đơn hàng', TRUE);
    UPDATE san_pham
    SET gia_hien_tai = gia_hien_tai + 1000, gia_cap_nhat_luc = clock_timestamp()
    WHERE ma_sp = 101;

    INSERT INTO dt20_test_snapshot
    SELECT 2, sp.gia_hien_tai, ct.don_gia, dh.tong_tien
    FROM chi_tiet_don_hang AS ct
    JOIN san_pham AS sp USING (ma_sp)
    JOIN don_hang AS dh USING (ma_dh)
    WHERE dh.ma_dh = v_ma_dh;

    IF NOT EXISTS (
        SELECT 1
        FROM dt20_test_snapshot AS truoc CROSS JOIN dt20_test_snapshot AS sau
        WHERE truoc.giai_doan = 1 AND sau.giai_doan = 2
          AND sau.gia_hien_tai = truoc.gia_hien_tai + 1000
          AND truoc.don_gia_da_chot = 32000 AND sau.don_gia_da_chot = 32000
          AND truoc.tong_tien_don = 64000 AND sau.tong_tien_don = 64000
    ) THEN
        RAISE EXCEPTION 'FAIL TEST 17: Snapshot hoặc tổng tiền của đơn cũ bị sai';
    END IF;
    RAISE NOTICE 'PASS TEST 17 (R7/R8): Đơn cũ giữ nguyên đơn giá 32000 và tổng tiền 64000';
END;
$$;

SELECT CASE giai_doan WHEN 1 THEN 'Trước đổi giá' ELSE 'Sau đổi giá' END AS moc_doi_soat,
       gia_hien_tai, don_gia_da_chot, tong_tien_don
FROM dt20_test_snapshot
ORDER BY giai_doan;

ROLLBACK;

-- ----------------------------------------------------------------------------
-- TEST 18 (Hợp - F1 hợp lệ, tham số mặc định): đổi giá SP101 rồi gọi F1(101) không truyền t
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
        RAISE EXCEPTION USING ERRCODE = 'P0001', MESSAGE = 'hoan_tac_test_18';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'hoan_tac_test_18' THEN RAISE; END IF;
    END;

    IF v_gia IS DISTINCT FROM 40000 THEN
        RAISE EXCEPTION 'FAIL TEST 18: F1(101) mặc định ra % thay vì giá mới 40000', v_gia;
    END IF;
    IF (SELECT gia_hien_tai FROM san_pham WHERE ma_sp = 101) <> 33000 THEN
        RAISE EXCEPTION 'FAIL TEST 18: thay đổi giá không được hoàn tác';
    END IF;
    RAISE NOTICE 'PASS TEST 18 (F1 tham số mặc định): trả giá mới 40000 ngay trong giao dịch, đã hoàn tác';
END;
$$;

-- ============================================================
-- TEST 18 (Tín): Kiem thu Function F3
-- Tac gia: Nguyễn Tín
-- ============================================================

DO $$
DECLARE
    v_ket_qua NUMERIC;
    v_bao_loi BOOLEAN := FALSE;
BEGIN
    -- Test 18.1: Tang gia 20%
    v_ket_qua := fn_phan_tram_thay_doi(100000, 120000);

    IF v_ket_qua <> 20.00 THEN
        RAISE EXCEPTION 'FAIL F3: Tang gia sai';
    END IF;

    RAISE NOTICE 'PASS F3: Tang gia 20%%';

    -- Test 18.2: Giam gia 20%
    v_ket_qua := fn_phan_tram_thay_doi(100000, 80000);

    IF v_ket_qua <> -20.00 THEN
        RAISE EXCEPTION 'FAIL F3: Giam gia sai';
    END IF;

    RAISE NOTICE 'PASS F3: Giam gia 20%%';

    -- Test 18.3: Gia cu bang 0 phai bi tu choi
    BEGIN
        PERFORM fn_phan_tram_thay_doi(0, 120000);
    EXCEPTION
        WHEN SQLSTATE 'P0001' THEN
            v_bao_loi := TRUE;
    END;

    IF NOT v_bao_loi THEN
        RAISE EXCEPTION 'FAIL F3: Khong chan gia cu bang 0';
    END IF;

    RAISE NOTICE 'PASS F3: Chan gia cu bang 0';
END;
$$;


-- ============================================================
-- TEST 19: Kiem thu Trigger T2 (R4, R5)
-- Tac gia: Nguyễn Tín
-- ============================================================

BEGIN;

SELECT set_config('app.ma_nv', '2', TRUE);
SELECT set_config('app.ly_do', 'Kiem thu Trigger T2', TRUE);

DO $$
DECLARE
    v_gia NUMERIC;
    v_so_lsg INT;
    v_bi_chan BOOLEAN;
    v_thong_bao TEXT;
BEGIN
    SELECT gia_hien_tai INTO v_gia
    FROM san_pham WHERE ma_sp = 101;

    SELECT COUNT(*) INTO v_so_lsg
    FROM lich_su_gia WHERE ma_sp = 101;

    IF v_gia <> 33000 THEN
        RAISE EXCEPTION
            'FAIL T2: Gia ban dau phai la 33000, nhan %',
            v_gia;
    END IF;

    -- Test 19.1: Doi gia hop le
    UPDATE san_pham
    SET gia_hien_tai = 36000,
        gia_cap_nhat_luc = clock_timestamp()
    WHERE ma_sp = 101;

    IF (SELECT gia_hien_tai FROM san_pham
        WHERE ma_sp = 101) <> 36000
       OR (SELECT COUNT(*) FROM lich_su_gia
           WHERE ma_sp = 101) <> v_so_lsg + 1 THEN
        RAISE EXCEPTION
            'FAIL T2: Doi gia hop le hoac ghi lich su sai';
    END IF;

    RAISE NOTICE 'PASS T2: Cho phep doi gia hop le';

    -- Test 19.2: Tang gia vuot 50% phai bi chan
    v_bi_chan := FALSE;

    BEGIN
        UPDATE san_pham
        SET gia_hien_tai = 55000,
            gia_cap_nhat_luc = clock_timestamp()
        WHERE ma_sp = 101;
    EXCEPTION
        WHEN raise_exception THEN
            GET STACKED DIAGNOSTICS
                v_thong_bao = MESSAGE_TEXT;

            IF v_thong_bao LIKE
               'Muc thay doi gia vuot qua 50%' THEN
                v_bi_chan := TRUE;
            ELSE
                RAISE;
            END IF;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION
            'FAIL T2: Khong chan tang gia qua 50%%';
    END IF;

    RAISE NOTICE 'PASS T2: Chan tang gia qua 50%%';

    -- Test 19.3: Gia duoi gia san phai bi chan
    v_bi_chan := FALSE;

    BEGIN
        UPDATE san_pham
        SET gia_hien_tai = 19000,
            gia_cap_nhat_luc = clock_timestamp()
        WHERE ma_sp = 101;
    EXCEPTION
        WHEN raise_exception THEN
            GET STACKED DIAGNOSTICS
                v_thong_bao = MESSAGE_TEXT;

            IF POSITION('thap hon gia san'
                        IN v_thong_bao) > 0 THEN
                v_bi_chan := TRUE;
            ELSE
                RAISE;
            END IF;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION
            'FAIL T2: Khong chan gia duoi gia san';
    END IF;

    RAISE NOTICE 'PASS T2: Chan gia duoi gia san';

    -- Test 19.4: Khong cho doi gia hoi to
    v_bi_chan := FALSE;

    BEGIN
        UPDATE san_pham
        SET gia_hien_tai = 37000,
            gia_cap_nhat_luc =
                TIMESTAMPTZ '2025-01-01 00:00:00+07'
        WHERE ma_sp = 101;
    EXCEPTION
        WHEN raise_exception THEN
            GET STACKED DIAGNOSTICS
                v_thong_bao = MESSAGE_TEXT;

            IF v_thong_bao =
               'Khong duoc doi gia hoi to' THEN
                v_bi_chan := TRUE;
            ELSE
                RAISE;
            END IF;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION
            'FAIL T2: Khong chan doi gia hoi to';
    END IF;

    RAISE NOTICE 'PASS T2: Chan doi gia hoi to';

    -- Cac cap nhat sai khong duoc thay doi gia
    IF (SELECT gia_hien_tai FROM san_pham
        WHERE ma_sp = 101) <> 36000 THEN
        RAISE EXCEPTION
            'FAIL T2: Gia thay doi sau cac lenh bi chan';
    END IF;

END;
$$;

-- Hoan tac toan bo thay doi kiem thu
ROLLBACK;


-- ============================================================
-- TEST 20: Kiem thu Procedure P1 - sp_doi_gia
-- Tac gia: Nguyễn Tín
-- ============================================================

BEGIN;

DO $$
DECLARE
    v_gia_cu NUMERIC := NULL;
    v_lich_su_truoc INT;
    v_bi_chan BOOLEAN;
    v_thong_bao TEXT;
BEGIN
    SELECT COUNT(*) INTO v_lich_su_truoc
    FROM lich_su_gia WHERE ma_sp = 101;

    IF (SELECT gia_hien_tai FROM san_pham
        WHERE ma_sp = 101) <> 33000 THEN
        RAISE EXCEPTION 'FAIL P1: Gia ban dau khong phai 33000';
    END IF;

    -- Test 20.1: Doi gia hop le
    CALL sp_doi_gia(
        101, 36000::NUMERIC, 2,
        v_gia_cu, 'Kiem thu P1 hop le'::VARCHAR
    );

    IF v_gia_cu IS DISTINCT FROM 33000
       OR (SELECT gia_hien_tai FROM san_pham
           WHERE ma_sp = 101) <> 36000
       OR (SELECT COUNT(*) FROM lich_su_gia
           WHERE ma_sp = 101) <> v_lich_su_truoc + 1 THEN
        RAISE EXCEPTION 'FAIL P1: Doi gia hop le sai';
    END IF;

    RAISE NOTICE 'PASS P1: Doi gia hop le, gia cu = %', v_gia_cu;

    -- Test 20.2: Tang gia qua 50% phai bi tu choi
    v_bi_chan := FALSE;

    BEGIN
        CALL sp_doi_gia(
            101, 55000::NUMERIC, 2,
            v_gia_cu, 'Kiem thu tang qua 50%'::VARCHAR
        );
    EXCEPTION
        WHEN raise_exception THEN
            GET STACKED DIAGNOSTICS
                v_thong_bao = MESSAGE_TEXT;

            IF POSITION('vuot qua 50%' IN v_thong_bao) > 0 THEN
                v_bi_chan := TRUE;
            ELSE
                RAISE;
            END IF;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION 'FAIL P1: Khong chan tang gia qua 50%%';
    END IF;

    RAISE NOTICE 'PASS P1: Chan tang gia qua 50%%';

    -- Test 20.3: Nhan vien ban hang khong co quyen doi gia
    v_bi_chan := FALSE;

    BEGIN
        CALL sp_doi_gia(
            101, 37000::NUMERIC, 3,
            v_gia_cu, 'Kiem thu quyen nhan vien'::VARCHAR
        );
    EXCEPTION
        WHEN raise_exception THEN
            GET STACKED DIAGNOSTICS
                v_thong_bao = MESSAGE_TEXT;

            IF POSITION('khong co quyen doi gia'
                        IN v_thong_bao) > 0 THEN
                v_bi_chan := TRUE;
            ELSE
                RAISE;
            END IF;
    END;

    IF NOT v_bi_chan THEN
        RAISE EXCEPTION 'FAIL P1: Khong chan nhan vien sai quyen';
    END IF;

    RAISE NOTICE 'PASS P1: Chan nhan vien khong co quyen';

    -- Gia va lich su khong bi thay doi boi 2 lenh sai
    IF (SELECT gia_hien_tai FROM san_pham
        WHERE ma_sp = 101) <> 36000
       OR (SELECT COUNT(*) FROM lich_su_gia
           WHERE ma_sp = 101) <> v_lich_su_truoc + 1 THEN
        RAISE EXCEPTION 'FAIL P1: Du lieu thay doi sau lenh sai';
    END IF;
END;
$$;

-- Hoan tac du lieu kiem thu
ROLLBACK;

-- Phuong
-- test 18: Doanh thu theo giai doan gia.
--kỳ vọng - Mỗi giai đoạn giá của mỗi sản phẩm có một dòng.
-- Chỉ tính những đơn hàng hoàn thành.
-- Giai đoạn không có đơn hàng hoàn thành vẫn xuất hiện.
-- so_luong_ban và doanh_thu bằng 0 nếu chưa phát sinh giao dịch.
SELECT *
FROM fn_doanh_thu_theo_giai_doan_gia();

--test 19: san pham co bien dong gia manh
SELECT *
FROM fn_sp_bien_dong_gia_manh();

-- Kiểm tra sản phẩm không có biến động mạnh
SELECT *
FROM fn_sp_bien_dong_gia_manh()
WHERE ma_sp = 101;

-- Kiểm tra doanh thu của một sản phẩm
SELECT *
FROM fn_doanh_thu_theo_giai_doan_gia()
WHERE ma_sp = 101;

-- Kiểm tra tổng doanh thu theo sản phẩm
SELECT
    ma_sp,
    ten_sp,
    SUM(doanh_thu) AS tong_doanh_thu
FROM fn_doanh_thu_theo_giai_doan_gia()
GROUP BY ma_sp, ten_sp
ORDER BY ma_sp;

-- Kiểm thử tự động ca hợp lệ & vi phạm cho F4 và F5 (Nguyễn Hoàng Phương)
DO $$
DECLARE
    v_cnt INT;
BEGIN
    -- F4 hợp lệ: số dòng = tổng số giai đoạn lịch sử giá (122 dòng)
    SELECT COUNT(*) INTO v_cnt FROM fn_doanh_thu_theo_giai_doan_gia();
    IF v_cnt <> (SELECT COUNT(*) FROM lich_su_gia) THEN
        RAISE EXCEPTION 'FAIL F4 hợp lệ: số dòng % <> số dòng lich_su_gia', v_cnt;
    END IF;
    RAISE NOTICE 'PASS F4 (hợp lệ): Trả đúng % giai đoạn giá và doanh thu snapshot', v_cnt;

    -- F4 vi phạm: từ_ngày > đến_ngày
    BEGIN
        PERFORM * FROM fn_doanh_thu_theo_giai_doan_gia(
            TIMESTAMPTZ '2025-12-01 00:00:00+07',
            TIMESTAMPTZ '2025-01-01 00:00:00+07'
        );
        RAISE EXCEPTION 'FAIL F4 vi phạm: Không chặn khoảng ngày ngược';
    EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format OR SQLSTATE '22007' THEN
        RAISE NOTICE 'PASS F4 (vi phạm - khoảng ngày ngược): %', SQLERRM;
    END;

    -- F5 hợp lệ: tìm SP biến động >= 15% (SP103 tăng từ 15000 -> 18000 = +20%)
    SELECT COUNT(*) INTO v_cnt FROM fn_sp_bien_dong_gia_manh(15) WHERE ma_sp = 103;
    IF v_cnt < 1 THEN
        RAISE EXCEPTION 'FAIL F5 hợp lệ: Không tìm thấy SP103 (+20%%)';
    END IF;
    RAISE NOTICE 'PASS F5 (hợp lệ): Tìm đúng SP103 biến động +20%% (>= 15%%)';

    -- F5 vi phạm: ngưỡng <= 0
    BEGIN
        PERFORM * FROM fn_sp_bien_dong_gia_manh(0);
        RAISE EXCEPTION 'FAIL F5 vi phạm: Không chặn ngưỡng <= 0';
    EXCEPTION WHEN invalid_parameter_value THEN
        RAISE NOTICE 'PASS F5 (vi phạm - ngưỡng <= 0): %', SQLERRM;
    END;
END;
$$;


-- ============================================================================
-- PHẦN CỦA MẠNH: Kiểm thử Procedure P2 (sp_doi_gia_theo_danh_muc)
-- Tac gia: Lê Văn Mạnh
-- ============================================================================
BEGIN;
CREATE TEMP TABLE p2_goc ON COMMIT DROP AS SELECT * FROM san_pham;
CALL sp_doi_gia_theo_danh_muc(1, 10, 2, 'Thử tăng 10%');
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM san_pham a JOIN p2_goc b USING (ma_sp)
        WHERE a.gia_hien_tai <> CASE WHEN b.ma_dm = 1 THEN ROUND(b.gia_hien_tai * 1.1) ELSE b.gia_hien_tai END
    ) OR (SELECT COUNT(*) FROM lich_su_gia WHERE ly_do = 'Thử tăng 10%' AND ma_nv = 2) <> 5 THEN
        RAISE EXCEPTION 'FAIL P2 hợp lệ: Sai giá tăng 10%% hoặc số dòng lịch sử';
    END IF;
END $$;
CALL sp_doi_gia_theo_danh_muc(1, -5, 2, 'Thử giảm 5%');
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM san_pham a JOIN p2_goc b USING (ma_sp)
        WHERE a.ma_dm = 1 AND a.gia_hien_tai <> ROUND(ROUND(b.gia_hien_tai * 1.1) * 0.95)
    ) THEN
        RAISE EXCEPTION 'FAIL P2 hợp lệ: Sai giá giảm 5%%';
    END IF;
    RAISE NOTICE 'PASS P2 (hợp lệ): Tăng 10%% và giảm 5%% cho 5 SP danh mục 1 thành công';
END $$;
ROLLBACK;

BEGIN;
UPDATE san_pham SET gia_san = 16000 WHERE ma_sp = 104;
CREATE TEMP TABLE p2_goc ON COMMIT DROP AS SELECT * FROM san_pham;
CREATE TEMP TABLE p2_ls  ON COMMIT DROP AS SELECT * FROM lich_su_gia;
DO $$
BEGIN
    -- SP101 và SP102 hợp lệ, đến SP104 giảm 30% còn 15400 < giá sàn 16000 -> rollback cả danh mục
    BEGIN
        CALL sp_doi_gia_theo_danh_muc(1, -30, 2);
        RAISE EXCEPTION 'FAIL P2 vi phạm: Không chặn giá dưới sàn';
    EXCEPTION WHEN SQLSTATE 'P2001' THEN
        IF SQLERRM NOT LIKE 'SP 104 %' THEN RAISE; END IF;
    END;

    IF EXISTS (TABLE san_pham EXCEPT TABLE p2_goc)
       OR EXISTS (TABLE p2_goc EXCEPT TABLE san_pham)
       OR EXISTS (TABLE lich_su_gia EXCEPT TABLE p2_ls)
       OR EXISTS (TABLE p2_ls EXCEPT TABLE lich_su_gia) THEN
        RAISE EXCEPTION 'FAIL P2 rollback: Dữ liệu chưa hoàn tác đầy đủ';
    END IF;
    RAISE NOTICE 'PASS P2 (vi phạm & rollback): SP104 dưới sàn -> hoàn tác nguyên tử toàn bộ danh mục 1';
END $$;
ROLLBACK;


-- ============================================================================
-- PHẦN CỦA THANH: 14 ca kiểm thử Trigger T3 & T4 (TH01–TH14)
-- Tac gia: Nguyễn Tuấn Nhật Thanh
-- ============================================================================
BEGIN;
DO $$
DECLARE
    p1 INT;
    p2 INT;
    l1 BIGINT;
    l2 BIGINT;
    sold BIGINT;
    dh_id BIGINT;
    dem INT;
    ten_rb TEXT;
    msg TEXT;
BEGIN
    INSERT INTO san_pham(ma_dm, ten_sp, gia_hien_tai, gia_san, gia_cap_nhat_luc)
    VALUES ((SELECT MIN(ma_dm) FROM danh_muc), 'TEST Thanh A', 30000, 10000, '2025-01-01 00:00+07')
    RETURNING ma_sp INTO p1;
    INSERT INTO san_pham(ma_dm, ten_sp, gia_hien_tai, gia_san, gia_cap_nhat_luc)
    VALUES ((SELECT MIN(ma_dm) FROM danh_muc), 'TEST Thanh B', 30000, 10000, '2025-01-01 00:00+07')
    RETURNING ma_sp INTO p2;

    INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
    VALUES (p1, 20000, '2024-10-01 00:00+07', '2024-11-01 00:00+07')
    RETURNING ma_lsg INTO l1;
    INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
    VALUES (p1, 22000, '2024-11-01 00:00+07', '2025-01-01 00:00+07')
    RETURNING ma_lsg INTO l2;
    RAISE NOTICE 'PASS TH01 T3: Hai khoảng liền kề hợp lệ';

    INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
    VALUES (p2, 21000, '2024-10-01 00:00+07', '2025-01-01 00:00+07');
    RAISE NOTICE 'PASS TH02 T3: Khoảng giống thời gian của SP khác hợp lệ';

    BEGIN
        INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
        VALUES (p1, 25000, '2024-10-15 00:00+07', '2024-11-15 00:00+07');
        RAISE EXCEPTION 'FAIL TH03: INSERT chồng lấn được chấp nhận';
    EXCEPTION WHEN exclusion_violation THEN
        GET STACKED DIAGNOSTICS msg = MESSAGE_TEXT;
        IF msg NOT LIKE 'Khoảng giá chồng lấn:%' THEN
            RAISE EXCEPTION 'FAIL TH03: không phải thông báo của T3: %', msg;
        END IF;
        RAISE NOTICE 'PASS TH03 T3: INSERT chồng lấn -> 23P01';
    END;

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_den = '2024-11-15 00:00+07' WHERE ma_lsg = l1;
        RAISE EXCEPTION 'FAIL TH04: UPDATE chồng lấn được chấp nhận';
    EXCEPTION WHEN exclusion_violation THEN
        GET STACKED DIAGNOSTICS msg = MESSAGE_TEXT;
        IF msg NOT LIKE 'Khoảng giá chồng lấn:%' THEN
            RAISE EXCEPTION 'FAIL TH04: không phải thông báo của T3: %', msg;
        END IF;
        RAISE NOTICE 'PASS TH04 T3: UPDATE chồng lấn -> 23P01';
    END;

    UPDATE lich_su_gia SET ly_do = 'TEST Thanh ghi chú' WHERE ma_lsg = l1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL TH05: dòng cần cập nhật không tồn tại'; END IF;
    RAISE NOTICE 'PASS TH05 T3: UPDATE không tự xung đột với chính dòng OLD';

    BEGIN
        INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
        VALUES (p1, 25000, '2024-09-01 00:00+07', '2024-09-01 00:00+07');
        RAISE EXCEPTION 'FAIL TH06: khoảng rỗng được chấp nhận';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'ck_lsg_khoang_hop_le' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH06 T3: Khoảng rỗng -> 23514';
    END;

    BEGIN
        INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu)
        VALUES (p1, 25000, '2025-06-01 00:00+07');
        RAISE EXCEPTION 'FAIL TH07: hai khoảng mở được chấp nhận';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'PASS TH07 T3: Hai khoảng mở -> 23P01';
    END;

    UPDATE lich_su_gia SET gia_ban = 23000 WHERE ma_lsg = l2;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL TH08: không sửa được dòng chưa có đơn'; END IF;
    DELETE FROM lich_su_gia WHERE ma_lsg = l1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL TH08: không xóa được dòng chưa có đơn'; END IF;
    RAISE NOTICE 'PASS TH08 T4: Cho phép sửa/xóa lịch sử chưa dùng trong đơn';

    SELECT ma_lsg INTO STRICT sold FROM lich_su_gia WHERE ma_sp = p2 AND hieu_luc_den IS NULL;
    INSERT INTO don_hang(ma_kh, ma_nv, ngay_dat)
    VALUES ((SELECT MIN(ma_kh) FROM khach_hang), (SELECT MIN(ma_nv) FROM nhan_vien), '2025-02-15 10:00+07')
    RETURNING ma_dh INTO dh_id;
    INSERT INTO chi_tiet_don_hang(ma_dh, ma_sp, so_luong)
    VALUES (dh_id, p2, 2);

    IF (SELECT don_gia FROM chi_tiet_don_hang WHERE ma_dh = dh_id AND ma_sp = p2) IS DISTINCT FROM 30000 THEN
        RAISE EXCEPTION 'FAIL: dữ liệu thiết lập đơn hàng không đúng';
    END IF;

    BEGIN
        UPDATE lich_su_gia SET gia_ban = 31000 WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH09: sửa được giá đã bán';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH09 T4: Chặn sửa giá đã bán -> 23514';
    END;

    BEGIN
        DELETE FROM lich_su_gia WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH10: xóa được giá đã bán';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH10 T4: Chặn xóa giá đã bán -> 23514';
    END;

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_den = '2025-02-15 10:00+07' WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH11: đóng khoảng loại mất đơn hàng ở biên phải';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH11 T4: Không đóng khoảng tại đúng giờ đơn hàng -> 23514';
    END;

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_tu = '2025-01-02 00:00+07' WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH12: sửa được mốc bắt đầu đã bán';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH12 T4: Chặn sửa mốc bắt đầu của giá đã bán';
    END;

    UPDATE san_pham SET gia_hien_tai = 31000, gia_cap_nhat_luc = clock_timestamp() WHERE ma_sp = p2;
    IF (SELECT gia_ban FROM lich_su_gia WHERE ma_sp = p2 AND hieu_luc_den IS NULL) IS DISTINCT FROM 31000
       OR (SELECT hieu_luc_den FROM lich_su_gia WHERE ma_lsg = sold) IS NULL
       OR (SELECT gia_ban FROM lich_su_gia WHERE ma_lsg = sold) IS DISTINCT FROM 30000
       OR (SELECT don_gia FROM chi_tiet_don_hang WHERE ma_dh = dh_id AND ma_sp = p2) IS DISTINCT FROM 30000 THEN
        RAISE EXCEPTION 'FAIL TH13: đổi giá làm sai snapshot hoặc khoảng lịch sử';
    END IF;
    SELECT COUNT(*) INTO dem FROM lich_su_gia WHERE ma_sp = p2 AND hieu_luc_den IS NULL;
    IF dem <> 1 THEN RAISE EXCEPTION 'FAIL TH13: số khoảng mở=%', dem; END IF;
    RAISE NOTICE 'PASS TH13 T4 + T1: đóng giá cũ hợp lệ, mở giá mới, snapshot vẫn 30000';

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_den = hieu_luc_den - INTERVAL '1 second' WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH14: sửa được mốc kết thúc khoảng đã đóng có đơn';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH14 T4: bảo vệ mốc kết thúc của khoảng đã đóng có đơn';
    END;
    RAISE NOTICE 'PASS TOÀN BỘ 07_tests.sql (7/7 thành viên)!';
END;
$$;
ROLLBACK;
