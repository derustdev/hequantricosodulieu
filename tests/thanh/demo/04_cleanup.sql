-- Chỉ chạy khi phiên A/B đã kết thúc và đã chụp ảnh.
BEGIN;
DELETE FROM lich_su_gia WHERE ma_sp IN
    (SELECT ma_sp FROM san_pham WHERE ten_sp = 'DT20_THANH_DEMO_CONCURRENCY');
DELETE FROM san_pham WHERE ten_sp = 'DT20_THANH_DEMO_CONCURRENCY';
COMMIT;
