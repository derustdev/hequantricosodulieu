-- ============================================================================
-- demo_muc5_3x5.sql — Kịch bản demo Mục 5 (phút 6–9 buổi thuyết trình)
-- Tac gia: Hợp
-- Chạy trên CSDL dt20_lich_su_gia đã nạp src/01 → 07:
--   psql -U postgres -h localhost -d dt20_lich_su_gia -f docs/demo_muc5_3x5.sql
-- Chỉ có truy vấn đọc, không sửa dữ liệu. Bảng kỳ vọng viết bằng VALUES.
-- Câu cuối cùng (bước 5) cố ý gây lỗi để minh họa; đặt ở cuối nên dù chạy với -v ON_ERROR_STOP=1
-- mọi bước trước vẫn chạy hết (psql chỉ thoát mã 3 ở chính câu lỗi đó).
-- ============================================================================

SET timezone = 'Asia/Ho_Chi_Minh';
\pset null '(NULL)'

-- ----------------------------------------------------------------------------
-- Bước 1 (khoảng 30 giây). Lời dẫn:
-- "Đây là dòng thời gian giá của SP101 do hàm F2 trả về. Mỗi dòng là một khoảng
--  nửa mở [hieu_luc_tu, hieu_luc_den). Ngày kết thúc của giai đoạn trước trùng
--  đúng ngày bắt đầu giai đoạn sau, nên không có khe hở. Dòng cuối có
--  hieu_luc_den NULL, tức là giá đang áp dụng."
-- ----------------------------------------------------------------------------
\echo '=== Bước 1: Dòng thời gian giá SP101 (F2) ==='
SELECT giai_doan, gia_ban, hieu_luc_tu, hieu_luc_den,
       gia_truoc, chenh_lech, phan_tram AS phan_tram_thay_doi
FROM fn_dong_thoi_gian_gia(101);

-- ----------------------------------------------------------------------------
-- Bước 2 (khoảng 30 giây). Lời dẫn:
-- "Câu hỏi dễ sai nhất: tra đúng lúc 00:00 ngày 01/03/2025, cũng là lúc SP101
--  đổi giá từ 30.000 lên 32.000. Vì khoảng là nửa mở nên mốc này thuộc khoảng
--  MỚI, hàm trả 32.000. Chỉ lùi lại 1 micro giây thì vẫn là giá cũ 30.000."
-- ----------------------------------------------------------------------------
\echo '=== Bước 2: F1 tại đúng mốc đổi giá t2 = 2025-03-01 00:00 ==='
SELECT fn_gia_tai_thoi_diem(101, TIMESTAMPTZ '2025-03-01 00:00:00+07')
           AS sp101_tai_t2,
       fn_gia_tai_thoi_diem(101, TIMESTAMPTZ '2025-03-01 00:00:00+07' - INTERVAL '1 microsecond')
           AS sp101_truoc_t2_1us;

-- ----------------------------------------------------------------------------
-- Bước 3 (khoảng 45 giây). Lời dẫn:
-- "Đây là sản phẩm minh chứng chính: 3 sản phẩm, 5 thời điểm, 15 lần gọi F1.
--  t1 là trước ngày mở bán của SP102 và SP103 nên ra NULL; t2 và t3 là đúng mốc
--  đổi giá; t4 nằm giữa một giai đoạn; t5 rơi vào khoảng đang mở."
-- ----------------------------------------------------------------------------
\echo '=== Bước 3: Bảng 3 SP x 5 thời điểm (F1) ==='
WITH moc(moc, thoi_diem) AS (
    VALUES ('t1', TIMESTAMPTZ '2025-01-15 00:00:00+07'),
           ('t2', TIMESTAMPTZ '2025-03-01 00:00:00+07'),
           ('t3', TIMESTAMPTZ '2025-04-10 12:00:00+07'),
           ('t4', TIMESTAMPTZ '2025-07-01 00:00:00+07'),
           ('t5', TIMESTAMPTZ '2026-01-01 00:00:00+07')
), tra AS (
    SELECT sp.ma_sp, m.moc, fn_gia_tai_thoi_diem(sp.ma_sp, m.thoi_diem) AS gia
    FROM (VALUES (101), (102), (103)) AS sp(ma_sp)
    CROSS JOIN moc m
)
SELECT ma_sp,
       MAX(gia) FILTER (WHERE moc = 't1') AS "t1 2025-01-15",
       MAX(gia) FILTER (WHERE moc = 't2') AS "t2 2025-03-01 00:00",
       MAX(gia) FILTER (WHERE moc = 't3') AS "t3 2025-04-10 12:00",
       MAX(gia) FILTER (WHERE moc = 't4') AS "t4 2025-07-01",
       MAX(gia) FILTER (WHERE moc = 't5') AS "t5 2026-01-01"
FROM tra
GROUP BY ma_sp
ORDER BY ma_sp;

-- ----------------------------------------------------------------------------
-- Bước 4 (khoảng 30 giây). Lời dẫn:
-- "Để chắc bảng trên không đúng do may mắn, nhóm so nó với bảng kỳ vọng tính tay
--  (a) và với một cách tra độc lập bằng so sánh thường tu <= t < den (b).
--  Cả hai phép EXCEPT đều phải ra 0 dòng lệch."
-- ----------------------------------------------------------------------------
\echo '=== Bước 4: Kiểm chứng chéo bằng EXCEPT (kỳ vọng 0 | 0) ==='
WITH ky_vong(ma_sp, thoi_diem, gia_mong_doi) AS (
    VALUES (101, TIMESTAMPTZ '2025-01-15 00:00:00+07', 30000::NUMERIC),
           (101, TIMESTAMPTZ '2025-03-01 00:00:00+07', 32000),
           (101, TIMESTAMPTZ '2025-04-10 12:00:00+07', 32000),
           (101, TIMESTAMPTZ '2025-07-01 00:00:00+07', 29000),
           (101, TIMESTAMPTZ '2026-01-01 00:00:00+07', 33000),
           (102, TIMESTAMPTZ '2025-01-15 00:00:00+07', NULL),
           (102, TIMESTAMPTZ '2025-03-01 00:00:00+07', 85000),
           (102, TIMESTAMPTZ '2025-04-10 12:00:00+07', 85000),
           (102, TIMESTAMPTZ '2025-07-01 00:00:00+07', 90000),
           (102, TIMESTAMPTZ '2026-01-01 00:00:00+07', 90000),
           (103, TIMESTAMPTZ '2025-01-15 00:00:00+07', NULL),
           (103, TIMESTAMPTZ '2025-03-01 00:00:00+07', 15000),
           (103, TIMESTAMPTZ '2025-04-10 12:00:00+07', 18000),
           (103, TIMESTAMPTZ '2025-07-01 00:00:00+07', 18000),
           (103, TIMESTAMPTZ '2026-01-01 00:00:00+07', 18000)
)
SELECT
    (SELECT COUNT(*) FROM (
        SELECT ma_sp, thoi_diem, fn_gia_tai_thoi_diem(ma_sp, thoi_diem) FROM ky_vong
        EXCEPT
        SELECT ma_sp, thoi_diem, gia_mong_doi FROM ky_vong
    ) a) AS lech_so_voi_ky_vong,
    (SELECT COUNT(*) FROM (
        SELECT ma_sp, thoi_diem, fn_gia_tai_thoi_diem(ma_sp, thoi_diem) FROM ky_vong
        EXCEPT
        SELECT k.ma_sp, k.thoi_diem,
               (SELECT l.gia_ban FROM lich_su_gia l
                 WHERE l.ma_sp = k.ma_sp
                   AND l.hieu_luc_tu <= k.thoi_diem
                   AND (l.hieu_luc_den IS NULL OR k.thoi_diem < l.hieu_luc_den))
        FROM ky_vong k
    ) b) AS lech_so_voi_cach_tra_doc_lap;

-- ----------------------------------------------------------------------------
-- Bước 5 (khoảng 15 giây). Lời dẫn:
-- "Cuối cùng là ca vi phạm. Tra một mã sản phẩm không tồn tại thì F1 không lặng
--  lẽ trả NULL mà báo lỗi no_data_found, để phân biệt với trường hợp sản phẩm có
--  thật nhưng chưa có giá tại thời điểm đó như SP102 tại t1."
-- ----------------------------------------------------------------------------
\echo '=== Đối chứng: SP102 tại t1 (có thật, chưa mở bán) -> NULL, không lỗi ==='
SELECT fn_gia_tai_thoi_diem(102, TIMESTAMPTZ '2025-01-15 00:00:00+07') AS sp102_tai_t1;

\echo '=== Bước 5: Ca vi phạm — SP 999999 không tồn tại (kỳ vọng: ERROR) ==='
\set VERBOSITY verbose
SELECT fn_gia_tai_thoi_diem(999999, TIMESTAMPTZ '2025-07-01 00:00:00+07');
\set VERBOSITY default
