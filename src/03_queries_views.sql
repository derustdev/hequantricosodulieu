-- ============================================================================
-- File: 03_queries_views.sql — Truy vấn nghiệp vụ & Khung nhìn (CLO1)
-- Đã hoàn thành:
--   + Materialized View V2: mv_bien_dong_gia_thang (Lê Chinh)
--   + View V1: v_gia_hien_hanh & Truy vấn Q1–Q6 (Lê Văn Mạnh)
-- ============================================================================

-- ============================================================================
-- V2: Materialized View tổng hợp biến động giá theo tháng & danh mục (CLO1)
--     Kèm UNIQUE INDEX để hỗ trợ REFRESH MATERIALIZED VIEW CONCURRENTLY
-- ============================================================================

DROP MATERIALIZED VIEW IF EXISTS mv_bien_dong_gia_thang;

-- Tac gia: Lê Chinh
CREATE MATERIALIZED VIEW mv_bien_dong_gia_thang AS
SELECT
    date_trunc('month', l.hieu_luc_tu AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS thang,
    dm.ma_dm,
    dm.ten_dm,
    COUNT(*)                        AS so_lan_ghi_gia,
    COUNT(DISTINCT l.ma_sp)         AS so_sp_co_thay_doi,
    MIN(l.gia_ban)                  AS gia_thap_nhat,
    MAX(l.gia_ban)                  AS gia_cao_nhat,
    ROUND(AVG(l.gia_ban), 0)        AS gia_trung_binh
FROM lich_su_gia l
JOIN san_pham sp ON sp.ma_sp = l.ma_sp
JOIN danh_muc dm ON dm.ma_dm = sp.ma_dm
GROUP BY 1, dm.ma_dm, dm.ten_dm
ORDER BY 1 DESC, dm.ma_dm;

-- Chỉ mục duy nhất bắt buộc để làm mới không khóa đọc (CONCURRENTLY)
CREATE UNIQUE INDEX uq_mv_bien_dong_gia_thang
    ON mv_bien_dong_gia_thang (thang, ma_dm);


-- ============================================================================
-- V1: Giá có hiệu lực tại thời điểm truy vấn, tính cả đầu và loại cuối khoảng
-- ============================================================================

-- Tac gia: Lê Văn Mạnh
CREATE OR REPLACE VIEW v_gia_hien_hanh AS
SELECT s.ma_sp, s.ten_sp, d.ma_dm, d.ten_dm, s.don_vi_tinh,
       l.gia_ban AS gia_hien_hanh, l.hieu_luc_tu
FROM san_pham s
JOIN danh_muc d USING (ma_dm)
JOIN lich_su_gia l USING (ma_sp)
WHERE s.trang_thai = 'dang_ban'
  AND statement_timestamp() <@ tstzrange(l.hieu_luc_tu, l.hieu_luc_den, '[)');


-- ============================================================================
-- Q1–Q6: 6 truy vấn nghiệp vụ bao phủ JOIN, truy vấn lồng, GROUP BY/HAVING,
--        phép toán tập hợp (EXCEPT, UNION ALL), CTE và Window Function
-- Tac gia: Lê Văn Mạnh
-- ============================================================================

-- Q1. Bảng giá hiện hành của ba sản phẩm minh chứng (JOIN qua View).
SELECT ma_sp, ten_sp, ten_dm, gia_hien_hanh
FROM v_gia_hien_hanh
WHERE ma_sp IN (101, 102, 103)
ORDER BY ma_sp;

-- Q2. Tra giá ngay tại mốc đổi giá của SP101 (JOIN + toán tử khoảng nửa mở).
SELECT s.ma_sp, s.ten_sp, l.gia_ban, l.hieu_luc_tu, l.hieu_luc_den
FROM san_pham s
JOIN lich_su_gia l USING (ma_sp)
WHERE s.ma_sp = 101
  AND TIMESTAMPTZ '2025-06-15 00:00:00+07' <@ tstzrange(l.hieu_luc_tu, l.hieu_luc_den, '[)');

-- Q3. Mười sản phẩm có giá cao hơn trung bình danh mục nhiều nhất (CTE + truy vấn lồng).
WITH so_sanh AS (
    SELECT v.*,
           (SELECT AVG(x.gia_hien_hanh)
            FROM v_gia_hien_hanh x
            WHERE x.ma_dm = v.ma_dm) AS gia_tb
    FROM v_gia_hien_hanh v
)
SELECT ma_sp, ten_sp, gia_hien_hanh, ROUND(gia_tb) AS tb_danh_muc
FROM so_sanh
WHERE gia_hien_hanh > gia_tb
ORDER BY gia_hien_hanh - gia_tb DESC, ma_sp
LIMIT 10;

-- Q4. Doanh thu theo tháng có ít nhất 20 đơn hoàn thành, dùng giá đã chốt (JOIN + GROUP BY/HAVING).
SELECT date_trunc('month', h.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS thang,
       COUNT(DISTINCT h.ma_dh) AS so_don,
       SUM(c.so_luong * c.don_gia) AS doanh_thu
FROM don_hang h
JOIN chi_tiet_don_hang c USING (ma_dh)
WHERE h.trang_thai = 'hoan_thanh'
GROUP BY 1
HAVING COUNT(DISTINCT h.ma_dh) >= 20
ORDER BY 1;

-- Q5. Sản phẩm bán trong tháng 3 nhưng không bán trong tháng 11 năm 2025 (CTE + truy vấn lồng + EXCEPT).
WITH ban AS (
    SELECT c.ma_sp,
           date_trunc('month', h.ngay_dat AT TIME ZONE 'Asia/Ho_Chi_Minh')::DATE AS thang
    FROM chi_tiet_don_hang c
    JOIN don_hang h USING (ma_dh)
    WHERE h.trang_thai = 'hoan_thanh'
)
SELECT ma_sp, ten_sp
FROM san_pham
WHERE ma_sp IN (
    SELECT ma_sp FROM ban WHERE thang = DATE '2025-03-01'
    EXCEPT
    SELECT ma_sp FROM ban WHERE thang = DATE '2025-11-01'
)
ORDER BY ma_sp;

-- Q6. Đối soát R2 và R3 (CTE + LEFT JOIN + GROUP BY/HAVING + Window LEAD + UNION ALL).
WITH r2 AS (
    SELECT s.ma_sp
    FROM san_pham s
    LEFT JOIN lich_su_gia l ON l.ma_sp = s.ma_sp AND l.hieu_luc_den IS NULL
    GROUP BY s.ma_sp, s.gia_hien_tai
    HAVING COUNT(l.ma_lsg) <> 1 OR MAX(l.gia_ban) IS DISTINCT FROM s.gia_hien_tai
), moc AS (
    SELECT ma_sp, hieu_luc_den,
           LEAD(hieu_luc_tu) OVER (PARTITION BY ma_sp ORDER BY hieu_luc_tu) AS moc_sau
    FROM lich_su_gia
)
SELECT 'R2' AS quy_tac, COUNT(*) AS so_sp_vi_pham FROM r2
UNION ALL
SELECT 'R3', COUNT(DISTINCT ma_sp) FROM moc
WHERE moc_sau IS NOT NULL AND hieu_luc_den IS DISTINCT FROM moc_sau
ORDER BY 1;
