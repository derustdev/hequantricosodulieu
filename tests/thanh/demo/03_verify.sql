-- Sau A COMMIT và B ROLLBACK. Chạy SELECT trước và chụp ảnh.
SELECT l.ma_lsg, l.ma_sp, l.gia_ban, l.hieu_luc_tu, l.hieu_luc_den, l.ly_do
FROM lich_su_gia l JOIN san_pham sp USING (ma_sp)
WHERE sp.ten_sp = 'DT20_THANH_DEMO_CONCURRENCY'
ORDER BY l.hieu_luc_tu;
-- Kỳ vọng 2 dòng: mức giá do A INSERT + khoảng mở do T1 khởi tạo.
-- Chạy dọn riêng phần dưới sau khi chụp minh chứng:
