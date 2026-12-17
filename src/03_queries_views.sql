-- ============================================================================
-- File: 03_queries_views.sql — Truy vấn nghiệp vụ & Khung nhìn (CLO1)
-- Phần đã hoàn thành: Materialized View V2 (Chinh)
-- Phần chờ thành viên bổ sung: View V1 & Truy vấn Q1–Q6 (Mạnh)
-- ============================================================================

-- ============================================================================
-- V2: Materialized View tổng hợp biến động giá theo tháng & danh mục (CLO1)
--     Kèm UNIQUE INDEX để hỗ trợ REFRESH MATERIALIZED VIEW CONCURRENTLY
-- ============================================================================

-- Tac gia: Chinh
DROP MATERIALIZED VIEW IF EXISTS mv_bien_dong_gia_thang;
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
-- TODO (Mạnh): V1 - CREATE OR REPLACE VIEW v_gia_hien_hanh AS ...
-- ============================================================================

-- ============================================================================
-- TODO (Mạnh): Q1–Q6 - Tối thiểu 6 truy vấn nghiệp vụ bao phủ:
--   JOIN, truy vấn lồng, GROUP BY/HAVING, phép toán tập hợp (UNION/EXCEPT), CTE
--   và truy vấn đối soát toàn vẹn R2, R3
-- ============================================================================
