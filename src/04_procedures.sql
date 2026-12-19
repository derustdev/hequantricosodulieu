-- ============================================================================
-- File: 04_procedures.sql — Thủ tục lưu trữ (CLO2)
-- Đã hoàn thành (Tín): P1 - sp_doi_gia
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


-- ============================================================================
-- P1: Thu tuc doi gia san pham
-- Tac gia: Nguyễn Tín
-- ============================================================================

CREATE OR REPLACE PROCEDURE sp_doi_gia(
    IN p_ma_sp INT,
    IN p_gia_moi NUMERIC,
    IN p_ma_nv INT,
    INOUT p_gia_cu NUMERIC,
    IN p_ly_do VARCHAR DEFAULT 'Dieu chinh gia'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_gia_san NUMERIC;
    v_vai_tro VARCHAR(30);
    v_phan_tram NUMERIC;
BEGIN
    -- Lay gia cu va khoa san pham
    SELECT gia_hien_tai, gia_san
    INTO p_gia_cu, v_gia_san
    FROM san_pham
    WHERE ma_sp = p_ma_sp
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'San pham % khong ton tai', p_ma_sp;
    END IF;

    -- Kiem tra nhan vien
    SELECT vai_tro INTO v_vai_tro
    FROM nhan_vien
    WHERE ma_nv = p_ma_nv
      AND trang_thai = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Nhan vien % khong hop le', p_ma_nv;
    END IF;

    IF v_vai_tro NOT IN ('quan_tri', 'quan_ly_gia') THEN
        RAISE EXCEPTION 'Nhan vien % khong co quyen doi gia', p_ma_nv;
    END IF;

    -- Kiem tra gia moi
    IF p_gia_moi IS NULL
       OR p_gia_moi <= 0
       OR p_gia_moi <> TRUNC(p_gia_moi) THEN
        RAISE EXCEPTION 'Gia moi phai la so nguyen duong';
    END IF;

    IF p_gia_moi = p_gia_cu THEN
        RAISE EXCEPTION 'Gia moi phai khac gia cu';
    END IF;

    -- R5: Gia moi khong duoc thap hon gia san
    IF p_gia_moi < v_gia_san THEN
        RAISE EXCEPTION 'Gia moi (%) thap hon gia san (%)',
            p_gia_moi, v_gia_san;
    END IF;

    -- Tinh phan tram thay doi bang Function F3
    v_phan_tram := fn_phan_tram_thay_doi(
        p_gia_cu, p_gia_moi
    );

    -- R5: Khong cho phep thay doi qua 50%
    IF p_gia_moi > p_gia_cu * 1.5
       OR p_gia_moi < p_gia_cu * 0.5 THEN
        RAISE EXCEPTION 'Muc thay doi gia vuot qua 50%%: %',
            v_phan_tram;
    END IF;

    IF p_ly_do IS NULL OR BTRIM(p_ly_do) = ''
       OR LENGTH(p_ly_do) > 200 THEN
        RAISE EXCEPTION 'Ly do doi gia khong hop le';
    END IF;

    -- Truyen thong tin cho Trigger T1
    PERFORM set_config('app.ma_nv', p_ma_nv::TEXT, TRUE);
    PERFORM set_config('app.ly_do', p_ly_do, TRUE);

    -- Cap nhat gia san pham
    UPDATE san_pham
    SET gia_hien_tai = p_gia_moi,
        gia_cap_nhat_luc = clock_timestamp()
    WHERE ma_sp = p_ma_sp;

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE 'Loi khi doi gia: %', SQLERRM;
        RAISE;
END;
$$;

