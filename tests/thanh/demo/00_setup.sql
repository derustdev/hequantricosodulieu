-- CHỈ chạy trên CSDL test. Phiên A chạy, rồi kết thúc transaction trước demo.
-- T1 phải đang bật. Tạo một SP riêng để tránh sửa dữ liệu báo cáo.
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM san_pham WHERE ten_sp = 'DT20_THANH_DEMO_CONCURRENCY') THEN
        RAISE EXCEPTION 'Fixture đã tồn tại. Dọn demo cũ trước.';
    END IF;
    INSERT INTO san_pham(ma_dm, ten_sp, gia_hien_tai, gia_san, gia_cap_nhat_luc)
    VALUES ((SELECT min(ma_dm) FROM danh_muc), 'DT20_THANH_DEMO_CONCURRENCY', 30000, 10000, '2025-01-01 00:00+07');
END;
$$;
SELECT ma_sp, ten_sp FROM san_pham WHERE ten_sp = 'DT20_THANH_DEMO_CONCURRENCY';
SELECT conname, pg_get_constraintdef(oid)
FROM pg_constraint WHERE conrelid = 'lich_su_gia'::regclass AND conname = 'ex_lsg_khong_chong_lan';
