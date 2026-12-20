-- ============================================================================
-- File: 04_procedures.sql — Thủ tục lưu trữ (CLO2)
-- Đã hoàn thành đủ 3 thủ tục:
--   + P1: sp_doi_gia (Nguyễn Quốc Tín)
--   + P2: sp_doi_gia_theo_danh_muc (Lê Văn Mạnh)
--   + P3: sp_tao_don_hang (Lê Dương Hoàng Hải)
-- ============================================================================

-- ============================================================================
-- P1: Thủ tục đổi giá 1 sản phẩm (có IN, INOUT, DEFAULT, xử lý lỗi EXCEPTION)
-- ============================================================================

-- Tac gia: Nguyễn Quốc Tín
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


-- ============================================================================
-- P2: Thủ tục điều chỉnh giá hàng loạt theo danh mục (LOOP + EXCEPTION rollback)
--     Tỷ lệ tính theo phần trăm, ví dụ 10 hoặc -5. Trigger T1 tự ghi lịch sử.
-- ============================================================================

-- Tac gia: Lê Văn Mạnh
CREATE OR REPLACE PROCEDURE sp_doi_gia_theo_danh_muc(
    IN p_ma_dm INT,
    IN p_phan_tram NUMERIC,
    IN p_ma_nv INT,
    IN p_ly_do TEXT DEFAULT 'Điều chỉnh giá theo danh mục'
)
LANGUAGE plpgsql AS $$
DECLARE
    sp RECORD;
    muc_giam NUMERIC;
    gia_moi NUMERIC;
    n INT := 0;
    nv_cu TEXT := current_setting('app.ma_nv', TRUE);
    ly_do_cu TEXT := current_setting('app.ly_do', TRUE);
BEGIN
    SELECT ty_le_giam_toi_da INTO muc_giam
    FROM danh_muc
    WHERE ma_dm = p_ma_dm
    FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không có danh mục %', p_ma_dm;
    END IF;

    IF p_phan_tram IS NULL OR p_phan_tram = 0 OR p_phan_tram < -muc_giam
       OR p_phan_tram > 50 OR p_phan_tram >= 'Infinity'::NUMERIC THEN
        RAISE EXCEPTION 'Tỷ lệ không hợp lệ. Giảm tối đa % phần trăm, tăng tối đa 50 phần trăm', muc_giam;
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM nhan_vien
        WHERE ma_nv = p_ma_nv
          AND trang_thai
          AND vai_tro IN ('quan_tri', 'quan_ly_gia')
    ) THEN
        RAISE EXCEPTION 'Mã nhân viên không phù hợp để đổi giá';
    END IF;

    IF COALESCE(LENGTH(TRIM(p_ly_do)), 0) NOT BETWEEN 1 AND 200 THEN
        RAISE EXCEPTION 'Lý do phải dài từ 1 đến 200 ký tự';
    END IF;

    PERFORM set_config('app.ma_nv', p_ma_nv::TEXT, TRUE);
    PERFORM set_config('app.ly_do', TRIM(p_ly_do), TRUE);

    FOR sp IN
        SELECT * FROM san_pham
        WHERE ma_dm = p_ma_dm AND trang_thai = 'dang_ban'
        ORDER BY ma_sp
        FOR UPDATE
    LOOP
        gia_moi := ROUND(sp.gia_hien_tai * (100 + p_phan_tram) / 100);
        IF gia_moi < sp.gia_san THEN
            RAISE EXCEPTION 'SP % có giá mới % dưới sàn %', sp.ma_sp, gia_moi, sp.gia_san
                USING ERRCODE = 'P2001';
        END IF;
        IF gia_moi = sp.gia_hien_tai THEN
            CONTINUE;
        END IF;

        -- Bảo đảm mốc mới luôn lớn hơn mốc cũ ngay cả khi 2 lệnh CALL chạy sát micro-giây trên Windows
        UPDATE san_pham
           SET gia_hien_tai = gia_moi,
               gia_cap_nhat_luc = GREATEST(clock_timestamp(), sp.gia_cap_nhat_luc + INTERVAL '1 microsecond')
         WHERE ma_sp = sp.ma_sp;

        n := n + 1;
    END LOOP;

    PERFORM set_config('app.ma_nv', COALESCE(nv_cu, ''), TRUE);
    PERFORM set_config('app.ly_do', COALESCE(ly_do_cu, ''), TRUE);
    RAISE NOTICE 'Danh mục % đã đổi giá % sản phẩm', p_ma_dm, n;
EXCEPTION
    WHEN OTHERS THEN
        -- PostgreSQL tự hoàn tác mọi thay đổi trong khối BEGIN trước khi vào EXCEPTION
        RAISE NOTICE 'Đã hoàn tác đợt đổi giá danh mục %', p_ma_dm;
        RAISE;
END;
$$;


-- ============================================================================
-- P3: Thủ tục phức tạp lập đơn hàng từ danh sách JSONB (giao dịch nguyên tử, OUT)
-- ============================================================================

-- Tac gia: Lê Dương Hoàng Hải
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
