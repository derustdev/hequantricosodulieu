-- PHIÊN B: phải dùng kết nối khác A, không dùng chung phiên Query Tool.
BEGIN ISOLATION LEVEL READ COMMITTED;
SET LOCAL lock_timeout = '60s';
INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ly_do)
SELECT ma_sp, 22000, '2024-02-01 00:00+07', '2024-04-01 00:00+07', 'Thanh demo B'
FROM san_pham WHERE ten_sp = 'DT20_THANH_DEMO_CONCURRENCY';
-- Kỳ vọng B chờ A kết thúc (chụp ảnh).
-- Sau khi A COMMIT, B nhận lỗi exclusion constraint, SQLSTATE 23P01.
-- Thực thi riêng ROLLBACK; ở phiên B.
