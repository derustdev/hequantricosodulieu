# Bản nháp báo cáo cá nhân ĐT20 — Thanh
**Đề tài:** Lịch sử giá theo thời gian | **Môi trường:** PostgreSQL 18 | **Đóng góp dự kiến:** 15%

## 4.4. Bẫy sự kiện (CLO4) — T3 và T4

### 4.4.1. Trigger chặn chồng lấn khoảng hiệu lực (T3)
Đối tượng: `trg_lsg_chan_chong_lan` và `trgfn_lsg_chan_chong_lan()`. Trigger BEFORE INSERT OR UPDATE, FOR EACH ROW, trên lich_su_gia. Quy tắc R1: với cùng ma_sp, tại một thời điểm không được có hai giá cùng hiệu lực.

Dữ liệu sử dụng: ma_lsg (PK), ma_sp (FK), gia_ban, hieu_luc_tu, hieu_luc_den. Khoảng thời gian kiểu tstzrange được biểu diễn [từ, đến), gồm biên trái và loại biên phải. hieu_luc_den NULL biểu thị chưa có giới hạn trên. Hai khoảng [01/10, 01/11) và [01/11, 01/12) hợp lệ; [01/10, 01/11) và [15/10, 15/11) giao nhau.

Thuật toán:
1. Nếu UPDATE, lấy OLD.ma_lsg để không đối chiếu dòng đang sửa với chính nó.
2. Kiểm tra khoảng không rỗng, kết thúc sau bắt đầu khi có kết thúc.
3. Tìm dòng cùng sản phẩm có khoảng giao nhau với NEW bằng toán tử &&. Nếu có, RAISE EXCEPTION 23P01, thông báo mã sản phẩm và dòng xung đột.
4. RETURN NEW nếu hợp lệ. EXCLUDE USING gist của schema vẫn hoạt động khi trigger cho qua.

Điểm cốt lõi: SELECT của trigger chỉ nhìn thấy dữ liệu khả kiến của giao dịch; hai phiên có thể cùng đi qua bước kiểm tra trước khi một phiên commit. Do đó không bỏ ràng buộc EXCLUDE. Trigger dùng để báo lỗi nghiệp vụ có ngữ cảnh còn ràng buộc GiST là lớp bảo vệ bắt buộc.

### 4.4.2. Trigger bảo vệ lịch sử đã được dùng trong đơn hàng (T4)
Đối tượng: `trg_lsg_bao_ve` và `trgfn_lsg_bao_ve()`. BEFORE UPDATE OR DELETE, FOR EACH ROW, trên lich_su_gia. Quy tắc R6: không được làm biến đổi lịch sử giá đã được sử dụng trong một đơn hàng.

Xác định lịch sử được sử dụng bằng EXISTS, nối chi_tiet_don_hang với don_hang qua ma_dh, lọc ct.ma_sp = OLD.ma_sp và khoảng giá cũ chứa dh.ngay_dat bằng toán tử @>. Theo cách triển khai thận trọng, mọi dòng đơn hàng có liên quan đều được xét (kể cả đơn hủy nếu vẫn còn chi tiết); nếu nhóm muốn loại đơn hủy phải xác nhận nghiệp vụ R6 trước.

Khi DELETE, nếu đã có đơn dùng khoảng đó, phát sinh lỗi 23514; nếu chưa, RETURN OLD. Khi UPDATE, nếu đã có đơn, không sửa mã lịch sử, sản phẩm, giá hoặc mốc bắt đầu. Khoảng đã đóng không được sửa mốc kết thúc. Khoảng đang mở có thể đóng nếu mốc kết thúc mới nằm sau tất cả thời điểm đặt hàng thuộc khoảng cũ; nếu một đơn đúng biên kết thúc thì cũng phải chặn vì khoảng [từ, đến) không bao gồm biên phải. Trường hợp hợp lệ RETURN NEW.

T1 của Chinh có thể đóng khoảng đang mở khi đổi giá rồi tạo khoảng mới trong cùng giao dịch. Giá bán đã ghi trong chi tiết đơn hàng không thay đổi. T3 và T4 chỉ kiểm tra, không tự UPDATE bảng lich_su_gia, nên không tạo vòng lặp kích hoạt.

### 4.4.3. Bảng kiểm thử
Các ca được triển khai trong tests/thanh/test_thanh.sql. Ca lỗi bắt SQLSTATE dự kiến; nếu không bị chặn hoặc sai thông báo/ràng buộc thì phát sinh FAIL. Dữ liệu test được rollback sau khi hoàn thành.

| Mã | Đối tượng | Tình huống | Mong đợi | Thực tế |
|---|---|---|---|---|
| TH01 | T3 | Hai khoảng liền kề cùng SP | Thành công | Chờ chạy |
| TH02 | T3 | Hai SP có cùng khoảng | Thành công | Chờ chạy |
| TH03 | T3 | INSERT giao nhau | 23P01, thông báo T3 | Chờ chạy |
| TH04 | T3 | UPDATE tạo giao nhau | 23P01, thông báo T3 | Chờ chạy |
| TH05 | T3 | UPDATE ghi chú | Không tự xung đột | Chờ chạy |
| TH06 | T3 | Khoảng rỗng | 23514 | Chờ chạy |
| TH07 | T3 | Hai khoảng mở | 23P01 | Chờ chạy |
| TH08 | T4 | Sửa/xóa lịch sử chưa bán | Thành công | Chờ chạy |
| TH09 | T4 | Sửa giá lịch sử có đơn | 23514 | Chờ chạy |
| TH10 | T4 | Xóa lịch sử có đơn | 23514 | Chờ chạy |
| TH11 | T4 | Đóng khoảng đúng thời điểm đặt hàng | 23514 | Chờ chạy |
| TH12 | T4 | Sửa mốc bắt đầu có đơn | 23514 | Chờ chạy |
| TH13 | T4 + T1 | Đổi giá hiện tại sau khi bán | Giá cũ 30000, giá hiện hành 31000; đơn giá cũ 30000 | Chờ chạy |
| TH14 | T4 | Sửa mốc kết thúc của khoảng đã đóng có đơn | 23514 | Chờ chạy |

**Minh chứng cần bổ sung sau khi chạy:** ảnh danh sách hai trigger ở trạng thái O, ảnh NOTICE PASS, lỗi có SQLSTATE 23P01, lỗi bảo vệ 23514, ảnh trước/sau khi đóng giá cũ. Không ghi số ca PASS khi chưa chạy thật.

## 5.3. Chống chồng lấn và kiểm thử hai phiên đồng thời

### 5.3.1. Ràng buộc cấp CSDL
Schema của nhóm trưởng đã bật extension btree_gist và tạo:
```sql
CONSTRAINT ex_lsg_khong_chong_lan EXCLUDE USING gist (
    ma_sp WITH =,
    tstzrange(hieu_luc_tu, hieu_luc_den, '[)') WITH &&
)
```
Cấm đồng thời ma_sp bằng nhau và khoảng giao nhau. Không cấm hai sản phẩm khác nhau có cùng thời gian và không cấm hai khoảng chỉ tiếp xúc biên.

### 5.3.2. Kịch bản kiểm chứng
Tạo sản phẩm demo riêng với T1 tạo giá ban đầu từ 01/01/2025. A và B kết nối CSDL test độc lập, READ COMMITTED. A chèn khoảng 01/01/2024–01/03/2024 nhưng chưa commit; B chèn khoảng 01/02/2024–01/04/2024 cho cùng sản phẩm. T3 của B chưa thấy bản ghi chưa commit của A; kiểm tra loại trừ của PostgreSQL chờ giao dịch A. Khi A commit, B nhận lỗi exclusion_violation (23P01), sau đó rollback. Kiểm tra cuối cho thấy chỉ dữ liệu A được ghi, ngoài khoảng mở giá ban đầu. Sau minh chứng dọn fixture.
Đây là kịch bản kỳ vọng, cần điền kết quả thực tế và chèn ảnh 2 phiên trước/sau commit.

### 5.3.3. Nhận xét và giới hạn
Cách tiếp cận hai lớp bảo vệ R1 bằng hai cơ chế bổ trợ: T3 đưa lỗi nghiệp vụ dễ hiểu; GiST ngăn dữ liệu chồng lấn khi giao dịch cạnh tranh. T4 bảo vệ lịch sử đã dùng bởi đơn hàng nhìn thấy tại thời điểm kiểm tra. T4 không tự khóa phối hợp với trigger đơn hàng của Hải; để bảo đảm R6 khi đồng thời sửa lịch sử và tạo đơn, cần thống nhất cơ chế khóa/transaction và kiểm thử liên bảng riêng. Các thao tác trực tiếp trên lịch sử chưa bán có thể tạo khe hở mặc dù không chồng lấn; vận hành nên đổi giá qua thủ tục của Tín và T1 để giữ R2/R3.

### Tài liệu tham khảo
- PostgreSQL 18 — Range Types, mục Constraints on Ranges: https://www.postgresql.org/docs/18/rangetypes.html
- PostgreSQL 18 — PL/pgSQL Trigger Functions: https://www.postgresql.org/docs/18/plpgsql-trigger.html
- Mã nguồn nhóm: https://github.com/derustdev/hequantricosodulieu

## Chuẩn bị vấn đáp
1. OLD là gì? Bản ghi trước UPDATE/DELETE. NEW là bản ghi mới INSERT/UPDATE.
2. Vì sao BEFORE? Kiểm tra và từ chối dữ liệu sai trước khi ghi; RETURN NEW/OLD để cho phép thao tác.
3. && khác @> thế nào? && kiểm tra giao nhau giữa hai khoảng; @> kiểm tra khoảng chứa thời điểm.
4. Vì sao [từ, đến)? Không tính trùng mốc đổi giá; hai khoảng liền kề hợp lệ.
5. Vì sao cần cả T3 lẫn EXCLUDE? Kiểm tra đọc trước không nhìn thấy hàng chưa commit của phiên khác; EXCLUDE thực thi quy tắc ở CSDL.
6. Tại sao loại OLD.ma_lsg? UPDATE không được so sánh với chính dòng cũ.
7. Tại sao T4 không chặn tất cả UPDATE của dòng đã bán? T1 cần đóng khoảng mở hợp lệ sau tất cả đơn hàng đã bán. Giá cũ/snapshot vẫn được bảo toàn.
8. Nếu A rollback thì B ra sao? Khi không còn xung đột khác, B có thể ghi thành công; phải kiểm chứng nếu trình bày.
9. 23P01 và 23514 là gì? SQLSTATE lỗi exclusion_violation và check_violation, được dùng để bắt chính xác trong test.
