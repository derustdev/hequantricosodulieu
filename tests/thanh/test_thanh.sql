-- Test T3/T4, sau khi chạy schema/functions/triggers/data của nhóm.
-- Chỉ chạy trên CSDL test. Dữ liệu thử được ROLLBACK (sequence có thể tăng).
-- Tac gia: Thanh
SET timezone = 'Asia/Ho_Chi_Minh';
BEGIN;
DO $$
DECLARE
    p1 INT;
    p2 INT;
    l1 BIGINT;
    l2 BIGINT;
    sold BIGINT;
    dh_id BIGINT;
    dem INT;
    ten_rb TEXT;
    msg TEXT;
BEGIN
    -- Dùng dữ liệu tham chiếu hiện có; tạo sản phẩm riêng, không sửa SP101-103.
    INSERT INTO san_pham(ma_dm, ten_sp, gia_hien_tai, gia_san, gia_cap_nhat_luc)
    VALUES ((SELECT min(ma_dm) FROM danh_muc), 'TEST Thanh A', 30000, 10000, '2025-01-01 00:00+07')
    RETURNING ma_sp INTO p1;
    INSERT INTO san_pham(ma_dm, ten_sp, gia_hien_tai, gia_san, gia_cap_nhat_luc)
    VALUES ((SELECT min(ma_dm) FROM danh_muc), 'TEST Thanh B', 30000, 10000, '2025-01-01 00:00+07')
    RETURNING ma_sp INTO p2;
    -- T1 tạo khoảng mở bắt đầu 01/01/2025.

    INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
    VALUES (p1, 20000, '2024-10-01 00:00+07', '2024-11-01 00:00+07')
    RETURNING ma_lsg INTO l1;
    INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
    VALUES (p1, 22000, '2024-11-01 00:00+07', '2025-01-01 00:00+07')
    RETURNING ma_lsg INTO l2;
    RAISE NOTICE 'PASS TH01 T3: Hai khoảng liền kề hợp lệ';

    INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
    VALUES (p2, 21000, '2024-10-01 00:00+07', '2025-01-01 00:00+07');
    RAISE NOTICE 'PASS TH02 T3: Khoảng giống thời gian của SP khác hợp lệ';

    BEGIN
        INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
        VALUES (p1, 25000, '2024-10-15 00:00+07', '2024-11-15 00:00+07');
        RAISE EXCEPTION 'FAIL TH03: INSERT chồng lấn được chấp nhận';
    EXCEPTION WHEN exclusion_violation THEN
        GET STACKED DIAGNOSTICS msg = MESSAGE_TEXT;
        IF msg NOT LIKE 'Khoảng giá chồng lấn:%' THEN
            RAISE EXCEPTION 'FAIL TH03: không phải thông báo của T3: %', msg;
        END IF;
        RAISE NOTICE 'PASS TH03 T3: INSERT chồng lấn -> 23P01';
    END;

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_den = '2024-11-15 00:00+07' WHERE ma_lsg = l1;
        RAISE EXCEPTION 'FAIL TH04: UPDATE chồng lấn được chấp nhận';
    EXCEPTION WHEN exclusion_violation THEN
        GET STACKED DIAGNOSTICS msg = MESSAGE_TEXT;
        IF msg NOT LIKE 'Khoảng giá chồng lấn:%' THEN
            RAISE EXCEPTION 'FAIL TH04: không phải thông báo của T3: %', msg;
        END IF;
        RAISE NOTICE 'PASS TH04 T3: UPDATE chồng lấn -> 23P01';
    END;

    UPDATE lich_su_gia SET ly_do = 'TEST Thanh ghi chú' WHERE ma_lsg = l1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL TH05: dòng cần cập nhật không tồn tại'; END IF;
    RAISE NOTICE 'PASS TH05 T3: UPDATE không tự xung đột với chính dòng OLD';

    BEGIN
        INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den)
        VALUES (p1, 25000, '2024-09-01 00:00+07', '2024-09-01 00:00+07');
        RAISE EXCEPTION 'FAIL TH06: khoảng rỗng được chấp nhận';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'ck_lsg_khoang_hop_le' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH06 T3: Khoảng rỗng -> 23514';
    END;

    BEGIN
        INSERT INTO lich_su_gia(ma_sp, gia_ban, hieu_luc_tu)
        VALUES (p1, 25000, '2025-06-01 00:00+07');
        RAISE EXCEPTION 'FAIL TH07: hai khoảng mở được chấp nhận';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'PASS TH07 T3: Hai khoảng mở -> 23P01';
    END;

    UPDATE lich_su_gia SET gia_ban = 23000 WHERE ma_lsg = l2;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL TH08: không sửa được dòng chưa có đơn'; END IF;
    DELETE FROM lich_su_gia WHERE ma_lsg = l1;
    IF NOT FOUND THEN RAISE EXCEPTION 'FAIL TH08: không xóa được dòng chưa có đơn'; END IF;
    RAISE NOTICE 'PASS TH08 T4: Cho phép sửa/xóa lịch sử chưa dùng trong đơn';

    SELECT ma_lsg INTO STRICT sold FROM lich_su_gia WHERE ma_sp = p2 AND hieu_luc_den IS NULL;
    INSERT INTO don_hang(ma_kh, ma_nv, ngay_dat)
    VALUES ((SELECT min(ma_kh) FROM khach_hang), (SELECT min(ma_nv) FROM nhan_vien), '2025-02-15 10:00+07')
    RETURNING ma_dh INTO dh_id;
    INSERT INTO chi_tiet_don_hang(ma_dh, ma_sp, so_luong)
    VALUES (dh_id, p2, 2); -- T5 chốt đơn giá 30000.

    IF (SELECT don_gia FROM chi_tiet_don_hang WHERE ma_dh = dh_id AND ma_sp = p2) IS DISTINCT FROM 30000 THEN
        RAISE EXCEPTION 'FAIL: dữ liệu thiết lập đơn hàng không đúng';
    END IF;

    BEGIN
        UPDATE lich_su_gia SET gia_ban = 31000 WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH09: sửa được giá đã bán';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH09 T4: Chặn sửa giá đã bán -> 23514';
    END;

    BEGIN
        DELETE FROM lich_su_gia WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH10: xóa được giá đã bán';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH10 T4: Chặn xóa giá đã bán -> 23514';
    END;

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_den = '2025-02-15 10:00+07' WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH11: đóng khoảng loại mất đơn hàng ở biên phải';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH11 T4: Không đóng khoảng tại đúng giờ đơn hàng -> 23514';
    END;

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_tu = '2025-01-02 00:00+07' WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH12: sửa được mốc bắt đầu đã bán';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH12 T4: Chặn sửa mốc bắt đầu của giá đã bán';
    END;

    -- Đổi giá hiện hành bằng luồng T1 của Chinh; T2 của Tín có thể đã bật.
    UPDATE san_pham SET gia_hien_tai = 31000, gia_cap_nhat_luc = clock_timestamp() WHERE ma_sp = p2;
    IF (SELECT gia_ban FROM lich_su_gia WHERE ma_sp = p2 AND hieu_luc_den IS NULL) IS DISTINCT FROM 31000
       OR (SELECT hieu_luc_den FROM lich_su_gia WHERE ma_lsg = sold) IS NULL
       OR (SELECT gia_ban FROM lich_su_gia WHERE ma_lsg = sold) IS DISTINCT FROM 30000
       OR (SELECT don_gia FROM chi_tiet_don_hang WHERE ma_dh = dh_id AND ma_sp = p2) IS DISTINCT FROM 30000 THEN
        RAISE EXCEPTION 'FAIL TH13: đổi giá làm sai snapshot hoặc khoảng lịch sử';
    END IF;
    SELECT count(*) INTO dem FROM lich_su_gia WHERE ma_sp = p2 AND hieu_luc_den IS NULL;
    IF dem <> 1 THEN RAISE EXCEPTION 'FAIL TH13: số khoảng mở=%', dem; END IF;
    RAISE NOTICE 'PASS TH13 T4 + T1: đóng giá cũ hợp lệ, mở giá mới, snapshot vẫn 30000';

    BEGIN
        UPDATE lich_su_gia SET hieu_luc_den = hieu_luc_den - interval '1 second' WHERE ma_lsg = sold;
        RAISE EXCEPTION 'FAIL TH14: sửa được mốc kết thúc khoảng đã đóng có đơn';
    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS ten_rb = CONSTRAINT_NAME;
        IF ten_rb IS DISTINCT FROM 'trg_lsg_bao_ve' THEN RAISE; END IF;
        RAISE NOTICE 'PASS TH14 T4: bảo vệ mốc kết thúc của khoảng đã đóng có đơn';
    END;
    RAISE NOTICE 'HOAN TAT: 14/14 ca kiem thu PASS neu tat ca thong bao tren xuat hien';
END;
$$;
ROLLBACK;
