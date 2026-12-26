# Trang tài khoản — Design doc

Trạng thái: **đã triển khai** (2026-12-24, decision #52) · Code: `Features/Accounts/WalletDetailView.swift`, `Finance.walletMonth` (`Engine/Finance+Wallet.swift`), `Store.walletMonth` · Test: `ScreensDecisionTests` · Canvas: cần artboard `WalletDetail` / `WalletDetailDark` (chưa có) · Plan: `.planboard/mochi-decide` D9

## Context and motivation

Bấm một thẻ trong Wallet mở trang xem trước (số nợ, các khoản đã quẹt; `CardDetailView`), còn bấm một tài khoản chỉ mở form sửa. Muốn biết một ví đã chi gì phải sang Transactions và tự lọc.

Goals:
- Một chạm từ Wallet › Accounts ra số dư, tài khoản để làm gì, và giao dịch tháng này của đúng tài khoản đó.
- Form sửa là một nút trên trang, như thẻ.

Non-goals (v1):
- Không có biểu đồ số dư (#3: biểu đồ tiền mặt đã bỏ hai lần).
- Không chọn tháng khác: tháng trước xem ở Transactions (ô tìm tìm cả tên tài khoản, #47).
- Ví điểm (`PointWallet`) vẫn mở form sửa: không có giao dịch.

## Nằm ở màn hình nào

| Con số / UI | Màn hình | Vì sao ở đó |
|---|---|---|
| Số dư một tài khoản | Wallet › Accounts (dòng) và trang tài khoản | hiện tại; trang là cùng một số, phóng to |
| Vào / ra tháng này của một tài khoản | Trang tài khoản | quá khứ gần; chỉ có ở đây |
| Giao dịch tháng này của tài khoản | Trang tài khoản | Transactions là mọi tài khoản; đây là một |

## Implementation considerations

- **Thứ đã bị bỏ liên quan:** biểu đồ số dư (#3), không đưa lại. Thẻ: trang đọc trước, form là nút (D6 của mochi-ux).
- **Tương thích lưu trữ:** không có field mới.
- Dòng phụ dưới tên (lương vào đây, trả thẻ nào, thiếu ngày nào, rút trước ngày nào) là câu của dòng ở Wallet (`AccountNote`), chuyển sang `AccountWords` để hai chỗ nói một câu.

| Lựa chọn | Được | Mất |
|---|---|---|
| Chỉ cho tìm theo tài khoản ở Transactions | Nhỏ | Ví vẫn khác thẻ |
| **Trang tài khoản + tìm theo tài khoản (chọn)** | Giống thẻ, một chạm | Thêm một màn (code + artboard) |

## High-level behavior

1. Wallet › Accounts: chạm một tài khoản tiền → đẩy trang tài khoản (trước: mở sheet sửa).
2. Tiêu đề: tên tài khoản. Dòng phụ: câu của dòng ở Wallet (hoặc ghi chú đã gõ).
3. Thẻ số dư: "Balance", số lớn, "¥X in · ¥Y out since 1 Dec"; hạn chuyển/rút tiền (nếu có) màu cảnh báo; nút "Edit account" mở `WalletEditorView`.
4. "This month": giao dịch chạm vào tài khoản (chi từ nó, tiền vào nó, chuyển đi và chuyển đến), mới nhất trước, 5 dòng rồi "+ N more"; chạm một dòng mở `TransactionEditor`.
5. Xoá tài khoản trong form → trang tự đóng.
6. Màn rộng (#41): `AdaptiveColumns` — số dư bên trái, danh sách bên phải; điện thoại một cột.

## Công thức

```swift
static func walletMonth(_ wallet: Wallet, _ data: AppData, today: Date) -> WalletMonth
// transactions: account == tên, hoặc move có toAccount == tên; từ ngày 1 của tháng tới hết hôm nay
// moneyIn / moneyOut: như effect(on:) — move tính ở cả hai đầu, correction cũng tính
```

- **Không** đếm: giao dịch sau hôm nay; tháng trước.

## Error handling and UX

| Loại | Ví dụ | Xử lý / copy |
|---|---|---|
| Tháng chưa có gì | ngày 1 | "Nothing on this account since 1 Dec." |
| Tài khoản bị xoá khi đang mở | Delete trong form | trang đóng |

## Testing approach

- Unit: `ScreensDecisionTests.anAccountsMonthHoldsEveryTransactionThatTouchesIt`, `aMoveCountsOutOfTheAccountItLeftAndNothingAheadOfTodayIsListed`.
- Manual: `xcrun simctl launch <udid> com.hoangtuan.mochi -demo 1 -tab 2 -wallet.part accounts -open wallet`.

## Acceptance criteria

- [x] Given một lần nạp từ SMBC vào PayPay, when mở trang PayPay, then lần nạp nằm trong danh sách và trong "in".
- [x] Given một giao dịch ngày mai, when mở trang, then **không** có nó.
- [x] Given iPad, when mở trang, then hai cột.
