-- PHIÊN A: chạy cả file, KHÔNG COMMIT.
BEGIN ISOLATION LEVEL READ COMMITTED;
INSERT INTO lich_su_gia (ma_sp, gia_ban, hieu_luc_tu, hieu_luc_den, ly_do)
SELECT ma_sp, 20000, '2024-01-01 00:00+07', '2024-03-01 00:00+07', 'Thanh demo A'
FROM san_pham WHERE ten_sp = 'DT20_THANH_DEMO_CONCURRENCY';
-- Kỳ vọng INSERT 0 1. Chuyển sang B; chạy 02_session_B.sql.
-- Trong khi B đang chờ, quay lại A và thực thi riêng câu:
-- COMMIT;
