# Product brief

Câu chuyện người dùng và các câu hỏi app phải trả lời: [why.md](why.md). File này là bản tóm tắt cho người làm.

## Vấn đề

Người ở Nhật mua đồ rồi bán lại trên Mercari, Yahoo!フリマ, Rakuma, Amazon, eBay. Tiền hàng trả bằng nhiều thẻ của nhiều người, tiền bán nằm ở số dư của sàn, phí và ship mỗi nơi một khác. Không chỗ nào trả lời: **tháng này lãi hay lỗ, còn hàng gì, có đủ tiền cho kỳ thẻ tới không?**

## Người dùng

- Người bán cá nhân và cửa hàng nhỏ, một mình hoặc vợ chồng chung một sổ. Mỗi món thường chỉ có một cái, giá mua mỗi lần một khác.
- Bán ở nhiều nơi; nơi bán, phí, tiền tệ đều do người dùng cài.
- Nhiều thẻ, nhiều chủ thẻ, trừ vào những ngân hàng khác nhau.

## Goals

- Ghi một lần mua hoặc một lần bán trong một màn, không phải cuộn.
- Lãi ròng theo tháng, năm và từng nơi bán, đã trừ phí, ship và chi phí chung.
- Biết còn gì trong kho, vốn bao nhiêu, món nào chưa đăng, món nào nằm quá 90 ngày.
- Biết thẻ sắp trừ bao nhiêu, **ở tài khoản nào** thiếu, chuyển bao nhiêu từ đâu.
- Không bao giờ mất sổ: backup mỗi ngày, sổ cũ luôn mở được.

## Non-goals

- Budget, mục tiêu tiết kiệm, đầu tư, tiền cho vay (#56).
- Đăng nhập hay kết nối sàn, ngân hàng, thẻ. Đăng bán từ app.
- Giấy tờ thuế (chưa làm).
- AI qua API trả phí; chỉ Foundation Models trong máy.

## Nguyên tắc sản phẩm

| Nguyên tắc | Hệ quả |
|---|---|
| **Mọi lần tiền đi là một giao dịch** | Mua một món ghi giao dịch `asset` trên tài khoản đã trả (#12, thay "item không di chuyển tiền"). |
| **Điểm không bao giờ là tiền mặt** | Điểm không vào cash và Safe to spend. **Đang xem lại:** người dùng muốn lời của một món tính cả điểm, và điểm dùng ở đâu cũng được (PayPay) vào tài sản ròng — xem why.md. |
| **Recurring là cam kết, không phải nợ** | Tiền nhà năm sau không nằm trong tài sản ròng. |
| **Nói điều sẽ xảy ra trước nút bấm** | Form kết thúc bằng dòng preview; thao tác phá huỷ qua alert. |
| **Control chỉ khi có lựa chọn** | Không menu một mục; nói kết quả bằng chữ. |

## 4 tab và nút ⊕

| Tab | Trả lời | Nội dung chính |
|---|---|---|
| **Home** | "Tháng này lãi bao nhiêu, cần làm gì?" | lãi tháng, To do, thẻ sắp trừ, tiền đang có, kho |
| **Stock** | "Còn gì, đã bán gì?" | In stock (chưa đăng / đã đăng / quá 90 ngày) · Sold · Mine |
| **Money** | "Tiền ở đâu, nợ bao nhiêu?" | Accounts · Transactions · Cards and plans · Fixed costs |
| **Reports** | "Lãi từ đâu, chi vào đâu?" | Profit (tháng, năm, từng nơi bán) · Expenses (business / personal) |

⊕ nổi trên cả bốn tab: **Buy**, **Sell**, Add an expense, Scan a receipt. Settings mở từ bánh răng ở Home.

## Thuật ngữ

| Từ | Nghĩa trong Mochi |
|---|---|
| **Book** | toàn bộ dữ liệu, một file JSON (`AppData`) |
| **Wallet** | tiền thật: ngân hàng, số dư marketplace, tiền giấy |
| **Point wallet** | điểm (PayPay, Rakuten…) — không bao giờ là tiền |
| **Card debt** | số sao kê kỳ gần nhất, gõ tay |
| **Unbilled** | đã quẹt thẻ nhưng chưa vào sao kê |
| **Closing day** | ngày thẻ chốt sổ (締め日) |
| **Instalment** | kế hoạch trả góp (分割), thường 0% |
| **Recurring** | lương, tiền nhà, subscription — số tiền + ngày + trả bằng ví/thẻ nào |
| **Channel** | nơi bán: phí % (tiền) hoặc bonus % (điểm) |
| **Stock** | đồ mua để bán, chưa bán |
| **Mine** | đồ giữ lại dùng (`Item.keep`), ngoài kho và ngoài lãi lỗ |
| **Business / Personal** | dấu trên một khoản chi: có trừ vào lãi hay không |
| **Awaiting payout** | đã bán, sàn chưa trả tiền (chỉ khi theo dõi từng đơn) |
| **Horizon** | Safe to spend nhìn tới đâu: 30 ngày, 60 ngày, hoặc ngày lương |
| **Safety buffer** | tiền cố ý giữ lại, trừ khỏi Safe to spend |
| **Snapshot** | ảnh chụp cash + tài sản ròng mỗi tháng — lịch sử duy nhất |

## Ngôn ngữ & tiền tệ

- UI nguồn tiếng Anh; tiếng Việt và tiếng Nhật qua `Localizable.xcstrings`.
- Đổi ngôn ngữ có hiệu lực lần mở app sau.
- Tiền tệ hiển thị đổi được.
