-- ============================================================================
-- File: 04_procedures.sql — Thủ tục lưu trữ (CLO2)
-- TODO (Tín):  P1 - sp_doi_gia (IN, INOUT gia_cu, DEFAULT, RAISE + EXCEPTION)
-- Mạnh: P2 - sp_doi_gia_theo_danh_muc (LOOP + EXCEPTION rollback)
-- ============================================================================

-- Tac gia: Le Van Manh
-- P2. Tỷ lệ tính theo phần trăm, ví dụ 10 hoặc -5. T1 ghi lịch sử.
CREATE OR REPLACE PROCEDURE sp_doi_gia_theo_danh_muc(
    IN p_ma_dm int, IN p_phan_tram numeric, IN p_ma_nv int,
    IN p_ly_do text DEFAULT 'Điều chỉnh giá theo danh mục'
)
LANGUAGE plpgsql AS $$
DECLARE
    sp record;
    muc_giam numeric;
    gia_moi numeric;
    n int := 0;
    nv_cu text := current_setting('app.ma_nv', true);
    ly_do_cu text := current_setting('app.ly_do', true);
BEGIN
    SELECT ty_le_giam_toi_da INTO muc_giam FROM danh_muc
    WHERE ma_dm=p_ma_dm FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Không có danh mục %',p_ma_dm; END IF;
    IF p_phan_tram IS NULL OR p_phan_tram=0 OR p_phan_tram < -muc_giam
       OR p_phan_tram >= 'Infinity'::numeric THEN
        RAISE EXCEPTION 'Tỷ lệ không hợp lệ. Giảm tối đa % phần trăm',muc_giam;
    END IF;
    IF NOT EXISTS (SELECT FROM nhan_vien WHERE ma_nv=p_ma_nv AND trang_thai
                   AND vai_tro IN ('quan_tri','quan_ly_gia')) THEN
        RAISE EXCEPTION 'Mã nhân viên không phù hợp để đổi giá';
    END IF;
    IF coalesce(length(trim(p_ly_do)),0) NOT BETWEEN 1 AND 200 THEN
        RAISE EXCEPTION 'Lý do phải dài từ 1 đến 200 ký tự';
    END IF;
    PERFORM set_config('app.ma_nv',p_ma_nv::text,true);
    PERFORM set_config('app.ly_do',trim(p_ly_do),true);
    FOR sp IN SELECT * FROM san_pham WHERE ma_dm=p_ma_dm AND trang_thai='dang_ban'
              ORDER BY ma_sp FOR UPDATE
    LOOP
        gia_moi := round(sp.gia_hien_tai*(100+p_phan_tram)/100);
        IF gia_moi < sp.gia_san THEN
            RAISE EXCEPTION 'SP % có giá mới % dưới sàn %',sp.ma_sp,gia_moi,sp.gia_san
                USING ERRCODE='P2001';
        END IF;
        IF gia_moi=sp.gia_hien_tai THEN CONTINUE; END IF;
        UPDATE san_pham SET gia_hien_tai=gia_moi,gia_cap_nhat_luc=clock_timestamp()
        WHERE ma_sp=sp.ma_sp;
        n := n+1;
    END LOOP;
    PERFORM set_config('app.ma_nv',coalesce(nv_cu,''),true);
    PERFORM set_config('app.ly_do',coalesce(ly_do_cu,''),true);
    RAISE NOTICE 'Danh mục % đã đổi giá % sản phẩm',p_ma_dm,n;
EXCEPTION WHEN OTHERS THEN
    -- PostgreSQL tự hoàn tác mọi thay đổi trong khối trước khi vào EXCEPTION.
    RAISE NOTICE 'Đã hoàn tác đợt đổi giá danh mục %',p_ma_dm;
    RAISE;
END;
$$;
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
