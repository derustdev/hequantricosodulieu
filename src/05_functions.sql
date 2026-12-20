-- ============================================================================
-- File: 05_functions.sql — Hàm do người dùng định nghĩa (CLO3)
-- Đã hoàn thành đủ 5 hàm:
--   + F1: fn_gia_tai_thoi_diem (vô hướng, STABLE) — Phan Văn Hợp
--   + F2: fn_dong_thoi_gian_gia (RETURNS TABLE, STABLE) — Phan Văn Hợp
--   + F3: fn_phan_tram_thay_doi (vô hướng, IMMUTABLE) — Nguyễn Quốc Tín
--   + F4: fn_doanh_thu_theo_giai_doan_gia (RETURNS TABLE, STABLE) — Nguyễn Hoàng Phương
--   + F5: fn_sp_bien_dong_gia_manh (RETURNS TABLE, STABLE) — Nguyễn Hoàng Phương
-- ============================================================================

-- ============================================================================
-- F1: Giá của một sản phẩm tại thời điểm t — Yêu cầu trọng tâm (2) của DT20 (R7)
--     Dùng tstzrange(hieu_luc_tu, hieu_luc_den, '[)') @> t: cùng biểu thức với ràng buộc
--     ex_lsg_khong_chong_lan nên dùng được chỉ mục GiST của ràng buộc đó.
--     Khoảng nửa mở [tu, den): tại đúng mốc đổi giá thì lấy giá MỚI.
--     Trả về đúng 0 hoặc 1 giá: NULL nếu t nằm trước lần ghi giá đầu tiên.
--     STABLE: chỉ đọc bảng, kết quả cố định trong 1 câu lệnh nhưng đổi khi bảng đổi.
-- ============================================================================

-- Tac gia: Phan Văn Hợp
CREATE OR REPLACE FUNCTION fn_gia_tai_thoi_diem(
    p_ma_sp      INT,
    p_thoi_diem  TIMESTAMPTZ DEFAULT clock_timestamp()
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_gia NUMERIC(12,0);
BEGIN
    IF p_ma_sp IS NULL OR p_thoi_diem IS NULL THEN
        RAISE EXCEPTION 'Mã sản phẩm và thời điểm tra cứu không được NULL'
            USING ERRCODE = 'null_value_not_allowed';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM san_pham WHERE ma_sp = p_ma_sp) THEN
        RAISE EXCEPTION 'Sản phẩm % không tồn tại', p_ma_sp
            USING ERRCODE = 'no_data_found';
    END IF;

    SELECT l.gia_ban
      INTO v_gia
      FROM lich_su_gia l
     WHERE l.ma_sp = p_ma_sp
       AND tstzrange(l.hieu_luc_tu, l.hieu_luc_den, '[)') @> p_thoi_diem;

    RETURN v_gia;  -- NULL khi chưa có giá tại p_thoi_diem
END;
$$;


-- ============================================================================
-- F2: Dòng thời gian giá của một sản phẩm (RETURNS TABLE), dùng LAG để so với giá trước
--     STABLE: chỉ đọc bảng.
-- ============================================================================

-- Tac gia: Phan Văn Hợp
CREATE OR REPLACE FUNCTION fn_dong_thoi_gian_gia(p_ma_sp INT)
RETURNS TABLE (
    giai_doan     INT,
    gia_ban       NUMERIC,
    hieu_luc_tu   TIMESTAMPTZ,
    hieu_luc_den  TIMESTAMPTZ,
    gia_truoc     NUMERIC,
    chenh_lech    NUMERIC,
    phan_tram     NUMERIC,
    ly_do         VARCHAR
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        (ROW_NUMBER() OVER w)::INT,
        l.gia_ban,
        l.hieu_luc_tu,
        l.hieu_luc_den,
        LAG(l.gia_ban) OVER w,
        l.gia_ban - LAG(l.gia_ban) OVER w,
        ROUND((l.gia_ban - LAG(l.gia_ban) OVER w) * 100.0 / LAG(l.gia_ban) OVER w, 2),
        l.ly_do
    FROM lich_su_gia l
    WHERE l.ma_sp = p_ma_sp
    WINDOW w AS (ORDER BY l.hieu_luc_tu)
    ORDER BY l.hieu_luc_tu;
$$;


-- ============================================================================
-- F3: Hàm tính phần trăm thay đổi giá (IMMUTABLE: thuần tính toán từ tham số, không đọc bảng)
-- ============================================================================

-- Tac gia: Nguyễn Quốc Tín
CREATE OR REPLACE FUNCTION fn_phan_tram_thay_doi(
    p_gia_cu NUMERIC,
    p_gia_moi NUMERIC
)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_gia_cu IS NULL OR p_gia_moi IS NULL THEN
        RAISE EXCEPTION 'Gia cu va gia moi khong duoc NULL';
    END IF;

    IF p_gia_cu <= 0 OR p_gia_moi <= 0 THEN
        RAISE EXCEPTION 'Gia cu va gia moi phai lon hon 0';
    END IF;

    RETURN ROUND(
        (p_gia_moi - p_gia_cu) * 100 / p_gia_cu,
        2
    );
END;
$$;


-- ============================================================================
-- F4: Doanh thu theo từng giai đoạn giá (chỉ tính đơn hoàn thành, dùng don_gia snapshot)
--     Có tham số lọc khoảng ngày tùy chọn (DEFAULT NULL = lấy toàn bộ); chặn từ_ngày > đến_ngày.
--     STABLE: chỉ đọc dữ liệu bảng.
-- ============================================================================

DROP FUNCTION IF EXISTS fn_doanh_thu_theo_giai_doan_gia();
DROP FUNCTION IF EXISTS fn_doanh_thu_theo_giai_doan_gia(TIMESTAMPTZ, TIMESTAMPTZ);
-- Tac gia: Nguyễn Hoàng Phương
CREATE OR REPLACE FUNCTION fn_doanh_thu_theo_giai_doan_gia(
    p_tu_ngay  TIMESTAMPTZ DEFAULT NULL,
    p_den_ngay TIMESTAMPTZ DEFAULT NULL
)
RETURNS TABLE (
    ma_sp          INT,
    ten_sp         VARCHAR,
    giai_doan      INT,
    gia_ban        NUMERIC,
    hieu_luc_tu    TIMESTAMPTZ,
    hieu_luc_den   TIMESTAMPTZ,
    so_luong_ban   BIGINT,
    doanh_thu      NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_tu_ngay IS NOT NULL AND p_den_ngay IS NOT NULL AND p_tu_ngay > p_den_ngay THEN
        RAISE EXCEPTION 'Khoảng thời gian không hợp lệ: từ ngày (%) lớn hơn đến ngày (%)',
            p_tu_ngay, p_den_ngay
            USING ERRCODE = '22007';
    END IF;

    RETURN QUERY
    SELECT
        sp.ma_sp,
        sp.ten_sp,
        (ROW_NUMBER() OVER (
            PARTITION BY l.ma_sp
            ORDER BY l.hieu_luc_tu
        ))::INT AS giai_doan,
        l.gia_ban,
        l.hieu_luc_tu,
        l.hieu_luc_den,
        COALESCE(SUM(ct.so_luong), 0)::BIGINT AS so_luong_ban,
        COALESCE(SUM(ct.so_luong * ct.don_gia), 0)::NUMERIC AS doanh_thu
    FROM lich_su_gia l
    JOIN san_pham sp
        ON sp.ma_sp = l.ma_sp
    LEFT JOIN don_hang dh
        ON dh.trang_thai = 'hoan_thanh'
       AND dh.ngay_dat >= l.hieu_luc_tu
       AND (l.hieu_luc_den IS NULL OR dh.ngay_dat < l.hieu_luc_den)
       AND (p_tu_ngay IS NULL OR dh.ngay_dat >= p_tu_ngay)
       AND (p_den_ngay IS NULL OR dh.ngay_dat <= p_den_ngay)
    LEFT JOIN chi_tiet_don_hang ct
        ON ct.ma_dh = dh.ma_dh
       AND ct.ma_sp = l.ma_sp
    GROUP BY
        sp.ma_sp,
        sp.ten_sp,
        l.ma_lsg,
        l.gia_ban,
        l.hieu_luc_tu,
        l.hieu_luc_den
    ORDER BY
        sp.ma_sp,
        l.hieu_luc_tu;
END;
$$;


-- ============================================================================
-- F5: Tìm sản phẩm có biến động giá mạnh >= ngưỡng % (mặc định 15%, tính cả tăng và giảm)
--     Sử dụng F2 để lấy dòng thời gian giá và F3 để tính phần trăm thay đổi.
--     STABLE: chỉ đọc dữ liệu bảng.
-- ============================================================================

DROP FUNCTION IF EXISTS fn_sp_bien_dong_gia_manh();
DROP FUNCTION IF EXISTS fn_sp_bien_dong_gia_manh(NUMERIC);
-- Tac gia: Nguyễn Hoàng Phương
CREATE OR REPLACE FUNCTION fn_sp_bien_dong_gia_manh(
    p_nguong NUMERIC DEFAULT 15
)
RETURNS TABLE (
    ma_sp                 INT,
    ten_sp                VARCHAR,
    giai_doan             INT,
    gia_cu                NUMERIC,
    gia_moi               NUMERIC,
    thoi_diem_thay_doi    TIMESTAMPTZ,
    phan_tram_thay_doi    NUMERIC,
    xu_huong              TEXT,
    ly_do                 VARCHAR
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_nguong IS NULL OR p_nguong <= 0 THEN
        RAISE EXCEPTION 'Ngưỡng phần trăm biến động phải lớn hơn 0 (nhận được: %)', p_nguong
            USING ERRCODE = '22023';
    END IF;

    RETURN QUERY
    SELECT
        sp.ma_sp,
        sp.ten_sp,
        tg.giai_doan,
        tg.gia_truoc AS gia_cu,
        tg.gia_ban AS gia_moi,
        tg.hieu_luc_tu AS thoi_diem_thay_doi,
        fn_phan_tram_thay_doi(tg.gia_truoc, tg.gia_ban) AS phan_tram_thay_doi,
        CASE
            WHEN tg.gia_ban > tg.gia_truoc THEN 'Tăng'
            WHEN tg.gia_ban < tg.gia_truoc THEN 'Giảm'
            ELSE 'Không đổi'
        END AS xu_huong,
        tg.ly_do
    FROM san_pham sp
    CROSS JOIN LATERAL fn_dong_thoi_gian_gia(sp.ma_sp) tg
    WHERE tg.gia_truoc IS NOT NULL
      AND ABS(fn_phan_tram_thay_doi(tg.gia_truoc, tg.gia_ban)) >= p_nguong
    ORDER BY
        sp.ma_sp,
        tg.hieu_luc_tu;
END;
$$;
