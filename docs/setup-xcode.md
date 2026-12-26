# Cài đặt Xcode cho máy thật

Simulator chạy được ngay. Máy thật cần team và ba capability. Làm một lần.

## 1. Team và bundle id

| Target | Bundle id | Entitlements |
|---|---|---|
| Mochi | `com.hoangtuan.mochi` | `Resources/Mochi.entitlements` (App Group) · `Resources/Mochi-iCloud.entitlements` (App Group + iCloud, chỉ team trả phí) |
| MochiWidgets | `com.hoangtuan.mochi.widgets` | `Resources/MochiWidgets.entitlements` |

- Xcode → target → Signing & Capabilities → chọn Team cho **cả hai** target.
- Đổi bundle id thì đổi cả App Group và container bên dưới, và `CloudSync.containerID`, `WidgetSnapshot` group id trong code.

## 2. App Group (widget đọc Safe to spend)

- Cả hai target: + Capability → App Groups → `group.com.hoangtuan.mochi`.
- App ghi `widget.json` vào group mỗi lần save; widget chỉ đọc file đó, không mở sổ.
- Thiếu group: widget hiện "Open Mochi once".

## 3. iCloud (chia sẻ sổ — tắt mặc định)

**Team cá nhân (Apple ID miễn phí) không có iCloud**: Xcode báo "Personal development teams … do not support the iCloud capability". Vì vậy `Mochi.entitlements` không có iCloud, app vẫn ký và chạy được trên máy; chỉ phần chia sẻ sổ không có. Khi có Apple Developer Program:

0. Build Settings của target Mochi → `CODE_SIGN_ENTITLEMENTS` = `Resources/Mochi-iCloud.entitlements`.
1. Target Mochi: + Capability → iCloud → CloudKit → container `iCloud.com.hoangtuan.mochi`.
2. Chạy một lần trên máy thật đã đăng nhập iCloud để tạo schema (record type `Book`, zone `Book`).
3. CloudKit Console: deploy schema lên Production trước khi phát hành.
4. Bật: thêm vào `Resources/Info.plist`
   ```xml
   <key>MochiCloudSyncEnabled</key><true/>
   ```
- **Bật cờ mà chưa có entitlement iCloud thì app crash** khi chạm CloudKit — hai thứ đi cùng nhau.
- Chưa bật cờ → `CloudSync.isEnabled` false, Household nói "not invited yet", không gọi mạng.

## 4. Apple Pay → Mochi tự ghi (người dùng tự làm trên máy)

iOS không cho app tự tạo automation, nên bước này làm tay một lần.

1. Shortcuts → Automation → + → **Wallet** (trước iOS 26 tên là **Transaction**) → chọn mọi thẻ → **Run Immediately** (không phải "Run After Confirmation"). Tắt "Notify When Run" nếu không muốn thông báo.
2. New Blank Automation → Add Action → Mochi → **Add an Apple Pay spend**. Gán từng ô từ Shortcut Input (bấm ô → Shortcut Input → bấm bong bóng lần hai để chọn trường): **Amount** = Amount, **Merchant** = Merchant, **Card** = Card or Pass. Ô **Wallet transaction** = Shortcut Input chỉ là dự phòng: khi đưa vào ô chữ, giao dịch Wallet có thể chỉ còn tên shop, nên thiếu Amount thì mọi lần chạm vào To review ¥0. iOS 27 chỉ hiện các trường đó khi khối **Receive** ở đầu shortcut chỉ nhận **Transactions**. Để **Ask me** tắt.
3. Mỗi lần chạm Apple Pay (thanh toán tại quầy; mua online và trong app không kích hoạt automation): Mochi ghi ngay với category và thẻ nó đã học. Chỉ chi tiêu ở shop mới, thẻ chưa khớp, rule "ask every time" hoặc không có số tiền mới vào To review — chọn một lần ở đó, lần sau tự ghi.
4. Action cũ còn "Ask me" bật thì sẽ hỏi category mỗi lần: mở automation, tắt Ask me.

## 5. Kiểm tra

- Widget: giữ màn hình chính → + → Mochi → Safe to spend.
- Siri: "How much can I spend in Mochi".
- Control Center (iOS 18+): nút Scan receipt.
- Thông báo: Settings → Notifications → bật; iOS hỏi quyền lần đầu.
