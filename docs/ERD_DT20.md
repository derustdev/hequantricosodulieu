# Sơ đồ ERD & Thiết kế CSDL — Đề tài 20: Lịch sử giá theo thời gian

**Tác giả:** Chinh (Nhóm trưởng) — phục vụ **Mục 3 (Thiết kế CSDL)** trong báo cáo cuối kỳ.

## 1. Sơ đồ ERD (7 bảng)

```mermaid
erDiagram
    danh_muc ||--o{ san_pham : "phân loại"
    san_pham ||--o{ lich_su_gia : "có lịch sử giá"
    nhan_vien ||--o{ lich_su_gia : "cập nhật giá"
    khach_hang ||--o{ don_hang : "đặt hàng"
    nhan_vien ||--o{ don_hang : "lập đơn"
    don_hang ||--|{ chi_tiet_don_hang : "gồm chi tiết"
    san_pham ||--o{ chi_tiet_don_hang : "được bán trong"

    danh_muc {
        int ma_dm PK
        varchar ten_dm UK
        numeric ty_le_giam_toi_da
        text mo_ta
    }
    nhan_vien {
        int ma_nv PK
        varchar ho_ten
        varchar vai_tro
        varchar email UK
        boolean trang_thai
    }
    khach_hang {
        int ma_kh PK
        varchar ho_ten
        varchar sdt UK
        varchar email
        varchar dia_chi
    }
    san_pham {
        int ma_sp PK
        int ma_dm FK
        varchar ten_sp
        varchar don_vi_tinh
        numeric gia_hien_tai
        numeric gia_san
        timestamptz gia_cap_nhat_luc
        varchar trang_thai
    }
    lich_su_gia {
        bigint ma_lsg PK
        int ma_sp FK
        numeric gia_ban
        timestamptz hieu_luc_tu
        timestamptz hieu_luc_den
        int ma_nv FK
        varchar ly_do
        timestamptz created_at
    }
    don_hang {
        bigint ma_dh PK
        int ma_kh FK
        int ma_nv FK
        timestamptz ngay_dat
        numeric tong_tien
        varchar trang_thai
    }
    chi_tiet_don_hang {
        bigint ma_dh PK,FK
        int ma_sp PK,FK
        int so_luong
        numeric don_gia
    }
```

## 2. Giải thích các ràng buộc toàn vẹn chính
* **Khoảng nửa mở `[hieu_luc_tu, hieu_luc_den)`:** Tránh trùng biên tại đúng thời điểm đổi giá và tránh khe hở thời gian.
* **`ex_lsg_khong_chong_lan` (`EXCLUDE USING gist` với `btree_gist`):** Bảo đảm quy tắc **R1** ở mức CSDL — không cho phép hai khoảng hiệu lực của cùng một `ma_sp` giao nhau (`&&`), an toàn ngay cả khi có nhiều giao dịch đồng thời.
* **`ck_sp_gia_khong_duoi_san`:** Đảm bảo `gia_hien_tai >= gia_san`.
* **`ck_lsg_khoang_hop_le`:** Đảm bảo `hieu_luc_den IS NULL OR hieu_luc_den > hieu_luc_tu` (không cho khoảng rỗng hoặc đảo ngược).
* **Snapshot `chi_tiet_don_hang.don_gia`:** Bảo đảm giá bán lịch sử trên hóa đơn cũ không bị thay đổi khi sản phẩm cập nhật giá mới.
