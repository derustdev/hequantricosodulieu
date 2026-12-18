-- ============================================================================
-- File: 04_procedures.sql — Thủ tục lưu trữ (CLO2)
-- TODO (Tín):  P1 - sp_doi_gia (IN, INOUT gia_cu, DEFAULT, RAISE + EXCEPTION)
-- TODO (Mạnh): P2 - sp_doi_gia_theo_danh_muc (LOOP + EXCEPTION rollback)
-- ============================================================================

-- Tac gia: Hải
CREATE OR REPLACE PROCEDURE sp_tao_don_hang(
    IN p_ma_kh INT,
    IN p_ma_nv INT,
    IN p_ngay_dat TIMESTAMPTZ,
    IN p_mat_hang JSONB,
    OUT ma_dh BIGINT,
    OUT tong_tien NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_ma_dh BIGINT;
    v_mat_hang JSONB;
    v_ma_sp NUMERIC;
    v_so_luong NUMERIC;
BEGIN
    IF jsonb_typeof(p_mat_hang) IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'Danh sách mặt hàng phải là mảng JSONB' USING ERRCODE = '22023';
    END IF;

    IF jsonb_array_length(p_mat_hang) = 0 THEN
        RAISE EXCEPTION 'Đơn hàng phải có ít nhất một mặt hàng' USING ERRCODE = '22023';
    END IF;

    INSERT INTO don_hang AS dh (ma_kh, ma_nv, ngay_dat)
    VALUES (p_ma_kh, p_ma_nv, p_ngay_dat)
    RETURNING dh.ma_dh INTO v_ma_dh;

    FOR v_mat_hang IN SELECT value FROM jsonb_array_elements(p_mat_hang)
    LOOP
        IF jsonb_typeof(v_mat_hang) IS DISTINCT FROM 'object'
            OR jsonb_typeof(v_mat_hang -> 'ma_sp') IS DISTINCT FROM 'number'
            OR jsonb_typeof(v_mat_hang -> 'so_luong') IS DISTINCT FROM 'number' THEN
            RAISE EXCEPTION 'Mỗi mặt hàng cần ma_sp và so_luong dạng số: %', v_mat_hang
                USING ERRCODE = '22023';
        END IF;

        v_ma_sp := (v_mat_hang ->> 'ma_sp')::NUMERIC;
        v_so_luong := (v_mat_hang ->> 'so_luong')::NUMERIC;
        IF v_ma_sp <> trunc(v_ma_sp) OR v_ma_sp NOT BETWEEN 1 AND 2147483647
            OR v_so_luong <> trunc(v_so_luong) OR v_so_luong NOT BETWEEN 1 AND 2147483647 THEN
            RAISE EXCEPTION 'ma_sp và so_luong phải là số nguyên dương kiểu INT: %', v_mat_hang
                USING ERRCODE = '22023';
        END IF;

        -- T5 lấy đơn giá theo ngay_dat. Khóa chính chặn sản phẩm lặp trong cùng đơn.
        INSERT INTO chi_tiet_don_hang (ma_dh, ma_sp, so_luong)
        VALUES (v_ma_dh, v_ma_sp::INT, v_so_luong::INT);
    END LOOP;

    -- Lỗi ở bất kỳ mặt hàng nào sẽ truyền ra CALL và hủy toàn bộ thao tác lập đơn.
    SELECT dh.ma_dh, dh.tong_tien INTO ma_dh, tong_tien
    FROM don_hang AS dh
    WHERE dh.ma_dh = v_ma_dh;
END;
$$;
