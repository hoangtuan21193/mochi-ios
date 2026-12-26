# Automatic capture — Design doc

Trạng thái: **đã triển khai** · Code: `Finance.captureStatus`, `Store.captureStatus`, `AutomaticCaptureView` / `ApplePayCaptureView` / `CardEmailCaptureView` (`Features/Settings/AutomationViews.swift`), `NumberedStep` · Test: `CaptureStatusTests` (trong `TapGuessTests.swift`)

## Context and motivation

Hai automation Shortcuts (Wallet, Email) là đường nhập gần như tự động duy nhất (#32), nhưng cách cài chỉ nằm trong docs/setup-xcode.md §4, và automation chạy ở chỗ không ai thấy: Amount chưa gán thì mọi lần chạm vào To review ¥0 mà người dùng không biết vì sao. Planboard mochi-ux D7 (làm trong app), PLAN 3.5.

Goals:
- Settings › Automatic capture: danh sách (Apple Pay, Card emails), mỗi cái một trang: ba bước đánh số, nút Open Shortcuts (`shortcuts://`), một dòng trạng thái từ lần ghi gần nhất.
- Dòng trạng thái nói được ô nào trong Shortcuts chưa gán (Amount, Card).

Non-goals (v1):
- Không tạo automation hộ (iOS không cho).
- Không công tắc "Ask me / Save quietly" trong app: đó là ô của action trong Shortcuts, app không đọc được (luật 8). Trang chỉ nói "để Ask me tắt" (#42).
- Không có hàng Statements (share CSV/PDF) trong danh sách; không nút "Copy sender" cho email (app không biết địa chỉ gửi của từng hãng).

## Nằm ở màn hình nào

| Con số / UI | Màn hình | Vì sao ở đó |
|---|---|---|
| Lần chạm / email gần nhất, số trong tháng | Settings › Automatic capture | quá khứ gần: dùng để kiểm tra cài đặt, không phải con số tiền |

## Implementation considerations

- **Thứ đã bị bỏ liên quan:** #16 (Apple Pay luôn vào To review) đã bị #42 sửa; canvas AutoCapture/AutoApplePay còn chữ cũ ("Each lands in To review", hai lựa chọn Ask me / Save quietly). Chữ trên trang theo #42 và setup-xcode.md §4.
- **Tương thích lưu trữ:** không có field mới. Đọc `Transaction.source`, `walletCard`, `needsReview`, `foreignAmount`.

| Lựa chọn | Được | Mất |
|---|---|---|
| Lưu "lần chạy gần nhất" trong intent | biết cả lần chạy không ghi gì | field mới, ghi sổ cả khi không có tiền |
| **Đọc transaction gần nhất của nguồn đó (chọn)** | không lưu gì thêm; đúng cái người dùng thấy ở Transactions | lần chạy bị từ chối (sổ đọc lỗi) không hiện |

## High-level behavior

1. Settings › Capture and alerts (đầu nhóm) › Automatic capture. Hàng: Apple Pay, Card emails; dòng phụ "N this month", "Not used yet", hoặc (đỏ) "The last tap came without an amount / a card".
2. Trang Apple Pay: lời mở, thẻ trạng thái, "Three steps, once in Shortcuts" (Automation › + › Wallet, mọi thẻ, Run Immediately · action Add an Apple Pay spend, Ask me tắt · Amount, Merchant, Card từ Shortcut Input), Open Shortcuts, "What Mochi fills in" (số tiền và shop từ Wallet; thẻ theo tên Wallet đã chọn lần trước; category theo rule hoặc lần trước ở shop đó), và hai dòng lý do.
3. Trang Card emails: tương tự (Automation › + › Email, người gửi, Run Immediately · Read a card email · Subject, Body từ Shortcut Input), các hãng đọc được (`CardEmailParser.issuers`).
4. Dòng trạng thái (`Finance.captureStatus`), theo transaction `spend` mới nhất của nguồn:
   - Apple Pay, ¥0 và không phải ngoại tệ → "The last tap came without an amount: set Amount to Shortcut Input › Amount" (cảnh báo).
   - Apple Pay, không có tên thẻ Wallet và không có tài khoản → "…without a card: set Card to Shortcut Input › Card or Pass".
   - Đã duyệt → "Last tap: ¥648 at LAWSON, saved as Groceries" (dấu ✓).
   - Còn trong To review → "Last tap: … in To review: <lý do>" — thiếu tỉ giá, thiếu tài khoản, rule hỏi mỗi lần, shop mới (thiếu category), hoặc chỉ chờ xem.
   - Chưa có gì → "No Apple Pay tap has reached Mochi yet."

## Công thức

```swift
static func captureStatus(_ source: TransactionSource, _ data: AppData, today: Date = .now) -> CaptureStatus
// last: lần mới nhất (saved / waiting(lý do) / noAmount / noCard), thisMonth: số trong tháng lịch của today
```

- Đếm: transaction `kind == .spend` có `source` đó.
- **Không** đếm: nguồn khác; noAmount / noCard chỉ cho Apple Pay.

## Error handling and UX

| Loại | Ví dụ | Xử lý / copy |
|---|---|---|
| Ô chưa gán | Amount không nối Shortcut Input | dòng cảnh báo chỉ đúng ô cần sửa |
| Đã sửa ở To review | gõ số tiền sau | lần đó thành "saved"; lần chạm sau lại báo nếu vẫn chưa gán |

## Testing approach

- Unit (`CaptureStatusTests`, today cố định): saved, noAmount, noCard (và hết báo khi đã chọn tài khoản), từng lý do chờ, mỗi nguồn chỉ đọc của nó.
- Manual: `-demo 1`, Home › gear › Automatic capture › Apple Pay, sáng và tối.

## Acceptance criteria

- [x] Given lần chạm mới nhất ¥648 ở LAWSON đã duyệt là Groceries, then trang Apple Pay nói "Last tap: ¥648 at LAWSON, saved as Groceries".
- [x] Given lần chạm mới nhất ¥0, then trang nói đặt Amount thành Shortcut Input › Amount; một lần chạm ngoại tệ chưa có tỉ giá thì **không** báo thiếu số tiền.
- [x] Given email thẻ, then trang Card emails **không** đọc lần chạm Apple Pay.
