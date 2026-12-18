-- ============================================================================
-- File: 06_triggers.sql — Hệ thống Trigger (CLO4)
-- Phần đã hoàn thành: T1 (Chinh), T5 (Hải)
-- Đã viết hàm xử lý T2 (Tín), chờ kích hoạt Trigger
-- Phần chờ thành viên bổ sung: T3 & T4 (Thanh)
-- ============================================================================

-- ============================================================================
-- T1: Tự động ghi lịch sử giá và đóng khoảng hiệu lực cũ khi thêm/đổi giá SP
--     Đáp ứng yêu cầu trọng tâm (1) của DT20, quy tắc R2 & R3.
--     Đảm bảo KHÔNG lặp vô hạn: chỉ ghi sang lich_su_gia, không UPDATE san_pham.
-- ============================================================================

-- Tac gia: Chinh
CREATE OR REPLACE FUNCTION trgfn_sp_ghi_lich_su_gia()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ma_nv INT;
    v_ly_do VARCHAR(200);
BEGIN
    -- Đọc thông tin ngữ cảnh từ phiên giao dịch (nếu thủ tục gọi set_config)
    v_ma_nv := NULLIF(current_setting('app.ma_nv', TRUE), '')::INT;
    v_ly_do := COALESCE(
        NULLIF(current_setting('app.ly_do', TRUE), ''),
        CASE TG_OP
            WHEN 'INSERT' THEN 'Giá khởi tạo'
            ELSE 'Cập nhật giá bán'
        END
    );

    IF TG_OP = 'UPDATE' THEN
        -- Nếu giá không thực sự thay đổi -> bỏ qua để tránh sinh dòng lịch sử rác
        IF NEW.gia_hien_tai IS NOT DISTINCT FROM OLD.gia_hien_tai THEN
            RETURN NULL;
        END IF;

        -- Bước 1 (BẮT BUỘC làm trước): Đóng khoảng hiệu lực cũ tại đúng mốc mới [cũ, mốc_mới)
        UPDATE lich_su_gia
           SET hieu_luc_den = NEW.gia_cap_nhat_luc
         WHERE ma_sp = NEW.ma_sp
           AND hieu_luc_den IS NULL;
    END IF;

    -- Bước 2: Mở khoảng hiệu lực mới [mốc_mới, NULL)
    INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ma_nv, ly_do)
    VALUES (NEW.ma_sp, NEW.gia_hien_tai, NEW.gia_cap_nhat_luc, NULL, v_ma_nv, v_ly_do);

    RETURN NULL; -- AFTER trigger bỏ qua giá trị trả về
END;
$$;

-- Tac gia: Chinh
DROP TRIGGER IF EXISTS trg_sp_ghi_lich_su_gia ON san_pham;
CREATE TRIGGER trg_sp_ghi_lich_su_gia
AFTER INSERT OR UPDATE OF gia_hien_tai ON san_pham
FOR EACH ROW
EXECUTE FUNCTION trgfn_sp_ghi_lich_su_gia();


-- ============================================================================
-- 
-- ============================================================================
-- T2: Kiem tra doi gia san pham (R4, R5)
-- ============================================================================

-- Tac gia: Nguyễn Tín
CREATE OR REPLACE FUNCTION trgfn_sp_kiem_tra_doi_gia()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_phan_tram NUMERIC;
BEGIN
    -- Khong cho sua moc gia neu gia khong thay doi
    IF NEW.gia_hien_tai IS NOT DISTINCT FROM OLD.gia_hien_tai THEN
        IF NEW.gia_cap_nhat_luc IS DISTINCT FROM OLD.gia_cap_nhat_luc THEN
            RAISE EXCEPTION 'Khong duoc doi moc thoi gian khi gia khong doi';
        END IF;

        RETURN NEW;
    END IF;

    -- R5: Gia moi khong duoc thap hon gia san
    IF NEW.gia_hien_tai < NEW.gia_san THEN
        RAISE EXCEPTION 'Gia moi (%) thap hon gia san (%)',
            NEW.gia_hien_tai, NEW.gia_san;
    END IF;

    -- Su dung Function F3
    v_phan_tram := fn_phan_tram_thay_doi(
        OLD.gia_hien_tai,
        NEW.gia_hien_tai
    );

    -- R5: Khong duoc thay doi qua 50%
    IF NEW.gia_hien_tai > OLD.gia_hien_tai * 1.5
       OR NEW.gia_hien_tai < OLD.gia_hien_tai * 0.5 THEN
        RAISE EXCEPTION 'Muc thay doi gia vuot qua 50%%: %',
            v_phan_tram;
    END IF;

    -- R4: Kiem tra thoi diem doi gia
    IF NEW.gia_cap_nhat_luc = OLD.gia_cap_nhat_luc THEN
        NEW.gia_cap_nhat_luc := clock_timestamp();
    ELSE
        IF NEW.gia_cap_nhat_luc < statement_timestamp() THEN
            RAISE EXCEPTION 'Khong duoc doi gia hoi to';
        END IF;
    END IF;

    IF NEW.gia_cap_nhat_luc <= OLD.gia_cap_nhat_luc THEN
        RAISE EXCEPTION 'Moc gia moi phai sau moc gia cu';
    END IF;

    RETURN NEW;
END;
$$;

-- Tao Trigger T2
DROP TRIGGER IF EXISTS trg_sp_kiem_tra_doi_gia
ON san_pham;

-- Tac gia: Nguyễn Tín
CREATE TRIGGER trg_sp_kiem_tra_doi_gia
BEFORE UPDATE ON san_pham
FOR EACH ROW
EXECUTE FUNCTION trgfn_sp_kiem_tra_doi_gia();

-- Tam tat T2 de nap du lieu lich su mau
ALTER TABLE san_pham
DISABLE TRIGGER trg_sp_kiem_tra_doi_gia;



-- ============================================================================
-- TODO (Thanh): T3 - trg_lsg_chan_chong_lan (BEFORE INSERT OR UPDATE ON lich_su_gia)
--   Kiểm tra chồng lấn khoảng hiệu lực với thông báo lỗi rõ ràng (R1 - Yêu cầu 3 DT20)
-- ============================================================================

-- ============================================================================
-- TODO (Thanh): T4 - trg_lsg_bao_ve (BEFORE UPDATE OR DELETE ON lich_su_gia)
--   Chặn xóa hoặc sửa giá các khoảng lịch sử đã có đơn hàng bán theo (R6)
-- ============================================================================

-- ============================================================================
-- T5: Chốt đơn giá theo ngay_dat (R7) và cộng tiền khi dòng đã được chèn (R8).
-- ============================================================================

-- Tac gia: Hải
CREATE OR REPLACE FUNCTION trgfn_ctdh_ap_gia()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_ngay_dat TIMESTAMPTZ;
BEGIN
    SELECT dh.ngay_dat INTO v_ngay_dat
    FROM don_hang AS dh
    WHERE dh.ma_dh = NEW.ma_dh;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Đơn hàng % không tồn tại', NEW.ma_dh USING ERRCODE = '23503';
    END IF;

    NEW.don_gia := fn_gia_tai_thoi_diem(NEW.ma_sp, v_ngay_dat);
    IF NEW.don_gia IS NULL THEN
        RAISE EXCEPTION 'Sản phẩm % chưa có giá tại %', NEW.ma_sp, v_ngay_dat
            USING ERRCODE = 'P0002';
    END IF;

    RETURN NEW;
END;
$$;

-- Tac gia: Hải
DROP TRIGGER IF EXISTS trg_ctdh_ap_gia ON chi_tiet_don_hang;
CREATE TRIGGER trg_ctdh_ap_gia
BEFORE INSERT ON chi_tiet_don_hang
FOR EACH ROW
EXECUTE FUNCTION trgfn_ctdh_ap_gia();

-- Tac gia: Hải
CREATE OR REPLACE FUNCTION trgfn_ctdh_cong_tien()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE don_hang AS dh
       SET tong_tien = dh.tong_tien + NEW.so_luong * NEW.don_gia
     WHERE dh.ma_dh = NEW.ma_dh;

    RETURN NULL;
END;
$$;

-- Tac gia: Hải
DROP TRIGGER IF EXISTS trg_ctdh_cong_tien ON chi_tiet_don_hang;
CREATE TRIGGER trg_ctdh_cong_tien
AFTER INSERT ON chi_tiet_don_hang
FOR EACH ROW
EXECUTE FUNCTION trgfn_ctdh_cong_tien();
