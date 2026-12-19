-- ============================================================================
-- File: 06_triggers.sql — Hệ thống Trigger (CLO4)
-- Phần đã hoàn thành: T1 (Chinh), T2 (Tín), T5 (Hải)
-- T2: Kiểm tra đổi giá theo quy tắc R4 và R5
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





-- DT20 | T3 + T4 | Thanh
-- Chèn khối này vào vị trí TODO T3/T4 trong src/06_triggers.sql.
-- Giữ nguyên các trigger T1, T2, T5 và ràng buộc EXCLUDE của nhóm trưởng.

-- T3: R1 - Chặn khoảng hiệu lực chồng lấn của cùng sản phẩm.
-- Tac gia: Thanh
CREATE OR REPLACE FUNCTION trgfn_lsg_chan_chong_lan()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_bo_qua BIGINT;
    v_xung_dot BIGINT;
BEGIN
    -- Không đọc OLD khi INSERT. Khi UPDATE, loại chính dòng đang sửa.
    IF TG_OP = 'UPDATE' THEN
        v_bo_qua := OLD.ma_lsg;
    END IF;

    -- Để NOT NULL xử lý trường hợp thiếu trường bắt buộc.
    IF NEW.ma_sp IS NULL OR NEW.hieu_luc_tu IS NULL THEN
        RETURN NEW;
    END IF;

    IF NEW.hieu_luc_den IS NOT NULL
       AND NEW.hieu_luc_den <= NEW.hieu_luc_tu THEN
        RAISE EXCEPTION 'Khoảng hiệu lực không hợp lệ: thời điểm kết thúc phải sau thời điểm bắt đầu'
            USING ERRCODE = '23514', CONSTRAINT = 'ck_lsg_khoang_hop_le';
    END IF;

    SELECT l.ma_lsg INTO v_xung_dot
    FROM lich_su_gia AS l
    WHERE l.ma_sp = NEW.ma_sp
      AND (v_bo_qua IS NULL OR l.ma_lsg <> v_bo_qua)
      AND tstzrange(l.hieu_luc_tu, l.hieu_luc_den, '[)')
          && tstzrange(NEW.hieu_luc_tu, NEW.hieu_luc_den, '[)')
    ORDER BY l.ma_lsg
    LIMIT 1;

    IF FOUND THEN
        RAISE EXCEPTION 'Khoảng giá chồng lấn: sản phẩm %, dòng lịch sử xung đột %',
            NEW.ma_sp, v_xung_dot
            USING ERRCODE = '23P01',
                  CONSTRAINT = 'ex_lsg_khong_chong_lan';
    END IF;

    -- EXCLUDE USING gist vẫn là lớp bảo vệ cuối khi hai phiên chạy đồng thời.
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_lsg_chan_chong_lan ON lich_su_gia;
-- Tac gia: Thanh
CREATE TRIGGER trg_lsg_chan_chong_lan
BEFORE INSERT OR UPDATE ON lich_su_gia
FOR EACH ROW
EXECUTE FUNCTION trgfn_lsg_chan_chong_lan();

-- T4: R6 - Bảo vệ khoảng lịch sử đã được sử dụng trong đơn hàng.
-- Tac gia: Thanh
CREATE OR REPLACE FUNCTION trgfn_lsg_bao_ve()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_da_ban BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM chi_tiet_don_hang AS ct
        JOIN don_hang AS dh ON dh.ma_dh = ct.ma_dh
        WHERE ct.ma_sp = OLD.ma_sp
          AND tstzrange(OLD.hieu_luc_tu, OLD.hieu_luc_den, '[)') @> dh.ngay_dat
    ) INTO v_da_ban;

    IF TG_OP = 'DELETE' THEN
        IF v_da_ban THEN
            RAISE EXCEPTION 'R6: Không được xóa lịch sử giá % đã dùng trong đơn hàng', OLD.ma_lsg
                USING ERRCODE = '23514', CONSTRAINT = 'trg_lsg_bao_ve';
        END IF;
        RETURN OLD;
    END IF;

    IF NOT v_da_ban THEN
        RETURN NEW;
    END IF;

    -- Khi đã có đơn hàng, không đổi định danh, sản phẩm, giá hay mốc bắt đầu.
    IF NEW.ma_lsg IS DISTINCT FROM OLD.ma_lsg
       OR NEW.ma_sp IS DISTINCT FROM OLD.ma_sp
       OR NEW.gia_ban IS DISTINCT FROM OLD.gia_ban
       OR NEW.hieu_luc_tu IS DISTINCT FROM OLD.hieu_luc_tu THEN
        RAISE EXCEPTION 'R6: Không được sửa giá, sản phẩm hoặc mốc bắt đầu của lịch sử % đã dùng trong đơn hàng', OLD.ma_lsg
            USING ERRCODE = '23514', CONSTRAINT = 'trg_lsg_bao_ve';
    END IF;

    IF NEW.hieu_luc_den IS DISTINCT FROM OLD.hieu_luc_den THEN
        -- Cho T1 đóng khoảng mở, nhưng không được loại bất kỳ đơn hàng nào
        -- khỏi khoảng cũ. Các khoảng đã đóng và có đơn hàng không đổi mốc kết thúc.
        IF OLD.hieu_luc_den IS NOT NULL OR NEW.hieu_luc_den IS NULL THEN
            RAISE EXCEPTION 'R6: Không được đổi mốc kết thúc khoảng đã đóng có đơn hàng (%)', OLD.ma_lsg
                USING ERRCODE = '23514', CONSTRAINT = 'trg_lsg_bao_ve';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM chi_tiet_don_hang AS ct
            JOIN don_hang AS dh ON dh.ma_dh = ct.ma_dh
            WHERE ct.ma_sp = OLD.ma_sp
              AND dh.ngay_dat >= OLD.hieu_luc_tu
              AND dh.ngay_dat >= NEW.hieu_luc_den
        ) THEN
            RAISE EXCEPTION 'R6: Mốc kết thúc mới loại đơn hàng đã sử dụng lịch sử %', OLD.ma_lsg
                USING ERRCODE = '23514', CONSTRAINT = 'trg_lsg_bao_ve';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_lsg_bao_ve ON lich_su_gia;
-- Tac gia: Thanh
CREATE TRIGGER trg_lsg_bao_ve
BEFORE UPDATE OR DELETE ON lich_su_gia
FOR EACH ROW
EXECUTE FUNCTION trgfn_lsg_bao_ve();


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
