# Màn rộng: iPhone gập và iPad — Design doc

Trạng thái: **đã triển khai** (2026-10-02, làm lại 2026-10-25 theo decision #41, sửa 2026-12-25: cầm dọc màn trong một cột) · Code: `DesignSystem/Layout.swift` (`AdaptiveColumns`, `ListDetail`, `readableWidth`, `wideSheet`), `DesignSystem/Containers.swift` (`SheetScaffold` trong cột), `App/MochiApp.swift` (`RootTabView`) · Canvas: `iPad*` (ngang), `iPad*Portrait` (dọc), `FoldInner*`, `FoldOuter*` · Plan: `.planboard/wide-layout/`

## Context and motivation

App chạy trên iPhone, iPhone gập (màn ngoài hẹp, màn trong gần vuông) và iPad. Bản đầu (2026-10-02) chỉ chia 2 cột ở các màn tổng quan; danh sách và form là một cột 680 pt giữa màn. Người dùng thấy phí chỗ: trên iPad và máy gập mở, mọi màn phải có ít nhất 2 cột, cả khi dọc lẫn ngang, theo cách các app của Apple làm (Mail, Notes, Cài đặt).

Goals:
- Mọi màn dùng được ở 3 độ rộng: hẹp (màn ngoài), điện thoại, rộng (màn trong, iPad dọc và ngang).
- Rộng: hai cột ở chỗ bề ngang đo được đủ cho hai cột (#41 sửa 2026-12-25): nội dung trang từ `Organic.twoColumnsFrom` (680 pt), danh sách mở dòng đang chọn bên cạnh khi màn từ `Organic.listDetailFrom` (720 pt). Dưới ngưỡng (máy gập mở cầm dọc) một cột như điện thoại, bấm dòng đẩy sang trang mới. Chia theo size class và bề ngang đo được, không theo loại máy.
- iPhone không đổi.

Non-goals:
- Không có nhiều cửa sổ, không có menu bàn phím.
- Widget không đổi.

## Implementation considerations

- **Thứ đã bị bỏ liên quan:** quy tắc "danh sách và form giữ một cột đọc được" (bản 2026-10-02). Mở sẵn thanh bên: ở iPad dọc nó che nửa màn, nên thanh tab vẫn ở trên cùng.
- **Tương thích lưu trữ:** không có field mới.
- Chia theo `horizontalSizeClass`, không theo máy: iPad chia màn hẹp về compact và dùng bố cục iPhone, giống app của Apple.

| Lựa chọn | Được | Mất |
|---|---|---|
| `NavigationSplitView` cho từng tab | Đúng API của Apple | Phải viết lại điều hướng của 5 tab; ở dọc cột trái thành lớp phủ |
| **`ListDetail` tự dựng trong `NavigationStack` của tab (chọn)** | Hai cột luôn hiện ở dọc lẫn ngang; điện thoại giữ nguyên đường đi | Trang mở trong cột phải không có thanh điều hướng riêng: tự vẽ hàng tiêu đề |
| Mọi form 2 cột toàn màn | Một kiểu | Form 4 ô cũng phải chia đôi |
| **Form ngắn 1 cột trong form sheet; form có ảnh hoặc dài 2 cột trong sheet cỡ trang (chọn)** | Đúng cách Apple | Hai kiểu sheet |

## High-level behavior

1. `AdaptiveColumns { trái } trailing: { phải }`: compact → một cột (trái rồi phải, nên thứ tự trên điện thoại là đọc hai cột từ trên xuống); regular → hai cột, mỗi cột tự cao, chỉ khi bề ngang của chính nó đo được ≥ `Organic.twoColumnsFrom` (680 pt; màn trong cầm dọc khoảng 640 pt nên một cột). Wallet và Plan, có bố cục hẹp riêng (nút chọn phần), dùng `TwoColumnsByWidth { rộng } narrow: { hẹp }` cùng luật. Trong cột của `ListDetail` hoặc sheet đã đo (`measuresPaneWidth`), chỉ bề ngang đo được quyết định: hai cột từ 720 pt trong cột `ListDetail`, từ 600 pt trong sheet đã đo (`\.twoColumnsFrom`; sheet trang trên màn trong của máy gập rộng khoảng 650 pt và báo compact); size class chỉ quyết định khi không có số đo.
   Ở regular không có thanh điều hướng, như Home: trên màn trong của máy gập các nút của thanh đứng ở dải hệ thống sát mép phải, xa màn chúng tác động. Màn `ListDetail` vẽ tên và nút của mình ở `ListDetailHeading(…) { nút }` đầu cột danh sách; trang được đẩy vào (Card, Account, Net worth, Buy advice) có `.pageHeader(…)`: nút quay lại, tên, nút của trang, ghim trên đầu. Ở compact thanh và toolbar giữ nguyên.
2. `ListDetail { danh sách } detail: { chi tiết }` chỉ khi `ListDetail.splits(sizeClass, width:)`: regular và bề ngang đo được của màn ≥ `Organic.listDetailFrom` (720 pt; decision #41 sửa 2026-12-25). Màn trong của máy gập cầm dọc dưới ngưỡng: một cột như điện thoại, bấm dòng mở trang mới (Transactions: form với hàng Close, không thanh điều hướng). Mỗi màn giữ một trạng thái chọn (`open`) cho cả ba cách hiện — cột phải, trang push, sheet điện thoại — nên gập, mở, xoay không làm mất mục đang mở. Khi chia: danh sách 42% bề ngang, dưới 1000 pt tới 58% mà chừa chi tiết 380 pt, không dưới một nửa (cột chi tiết ở đó đằng nào cũng một cột; một nửa của 924 pt vẫn làm tên cửa hàng xuống dòng) (360–540 pt; ở 460 pt tên dòng có số bên phải bị xuống dòng và hàng chip bị cắt, hẹp hơn danh sách của chính điện thoại); cột chi tiết giữ 720 pt ở mọi chỗ danh sách 460 pt từng để lại đủ, nên iPad không rơi về một cột (`ListDetail.listWidth(for:)`), chi tiết phần còn lại, mỗi bên cuộn riêng. Chưa chọn dòng nào: phần tổng quan của tab, không bao giờ một câu bảo chọn dòng (Transactions: `MonthSpendingOverview` — tháng đang xem tóm tắt, bấm mở Spending; Belongings: Buy advice và các ô tổng). Chọn một dòng thì thay chỗ đó.
3. Từng màn:
   - Home: You have, thẻ phải trả | 4 ô số, nút nhập (chia lại 2026-12-25: nút nhập sang cột phải cho hai cột cao gần bằng nhau; điện thoại giữ thứ tự cũ qua `.onlyWhen(twoColumns:)`).
   - Transactions: danh sách | giao dịch đang chọn (form sửa ngay đó); chưa chọn: tháng đang xem tóm tắt (vòng category, so với tháng trước, 3 shop), bấm mở Spending. Spending: biểu đồ chỗ tiền đi, 6 tháng | danh sách category (hoặc shop, nơi) cạnh biểu đồ, dòng belongings (2026-12-25).
   - Wallet: Net worth, Accounts | Cards and plans, Invested (2026-12-25); không có ba tab.
   - Belongings: chip, search, danh sách | món đang chọn (tự 2 cột khi cột ≥ 720 pt); chưa chọn: Buy advice và các ô số.
   - Plan: Budget | Recurring, Goals (2026-12-25); không có chọn phần.
   - Settings: menu (các trang và cấu hình của sổ) | trang đang chọn.
   - Net worth: ô số, đường | có và nợ. Profit: năm và cột | từng tháng, các vụ. People, Investments: tổng | danh sách.
   - Check and save: ảnh hoá đơn | các trường. Thêm/sửa món: mua | bán và thuộc tính. Import items: dán sheet | ví dụ (trước khi dán), rồi xem trước. Thêm/sửa món và Import items mở toàn màn khi regular (`formCover`, D4 2026-12-25), điện thoại và màn ngoài vẫn là sheet.
   - Trang một tài khoản / một thẻ (2026-12-25, D3): số dư (hoặc kỳ sao kê) và Coming up của riêng nó (`Finance.comingUp`: khoản vào/ra 45 ngày, còn lại sau mỗi khoản, điểm thấp nhất, khoản cần chuyển) | giao dịch theo tháng (thẻ: theo kỳ sao kê) với nút lùi tháng. Chỉ khi hai cột; điện thoại giữ như cũ.
   - Lịch Recurring: ô ngày ≥ `Organic.calendarAmountsFrom` (60 pt) ghi số tiền ròng của ngày; hẹp hơn giữ chấm (D5). Trên màn trong của máy gập lịch nằm nửa cột nên ô vẫn hẹp hơn ngưỡng.
   - Biểu đồ (Spending, Net worth, Profit) cao theo bề rộng từ 380 pt, tối đa 1,6 lần (`ChartFrame`, A2).
   - Form ngắn (thẻ, ví, giao dịch mới…): một cột trong form sheet.
4. Màn ngoài hẹp (≤ 360 pt): bố cục iPhone; dòng dài xuống dòng thay vì cắt.

## Test

- Build cho iPhone và iPad simulator; chụp mỗi tab ở iPad dọc và ngang, iPhone 17.
- design-check so với các artboard `iPad*`, `iPad*Portrait`, `FoldInner*`.
