# Nhật ký quyết định

ADR-lite: mỗi mục là một quyết định đã chốt, lý do, và hệ quả. **Agent đọc file này trước khi đề xuất** — nhiều thứ ở đây đã được thử và bỏ.

Thêm mục mới bằng [templates/decision.md](templates/decision.md). Không xoá mục cũ; quyết định bị đảo thì thêm mục mới và đánh dấu mục cũ "Thay bởi #N".

## Tóm tắt

| # | Quyết định | Trạng thái |
|---|---|---|
| 1 | Item không bao giờ di chuyển tiền | Thay bởi #12 |
| 2 | Bốn con số, không gộp thành một | Chốt |
| 3 | Không biểu đồ số dư tiền mặt | **Đã bỏ** (2 lần) |
| 4 | Thẻ không có closing day: sao kê đóng hôm nay | Chốt |
| 5 | Backup cục bộ, không iCloud | Sửa bởi #17 |
| 6 | Ledger ghi, không hiện | Chốt |
| 7 | Bỏ card "Richer or poorer?" khỏi Overview | **Đã bỏ** (vẫn đúng trên Home) |
| 8 | Năm tab, không hơn | Tab đổi bởi #14 |
| 9 | Chỉ light mode | Thay bởi #15 |
| 10 | Purchase key = Item + 購入日 + Buy on Market | Chốt |
| 11 | Fresh install hoàn toàn rỗng | Chốt |
| 12 | Ledger giao dịch: số dư = số mở + Σ giao dịch | Chốt (2026-09) |
| 13 | "Until payday" không tính lương của chính ngày đó | Chốt |
| 14 | Tab: Home · Transactions · Add · Belongings · Plan | Thay bởi #24 |
| 15 | Light + dark, font hệ thống | Chốt |
| 16 | Nhập liệu offline: Vision OCR + luật, AI chỉ trên máy | Chốt |
| 17 | Chia sẻ sổ qua iCloud, tắt sau cờ | Chốt |
| 18 | Belonging nói "chi phí thật / tháng", không nói "lời" | Thay bởi #26 |
| 19 | Tên địa danh: sổ trước, Apple Maps sau, tắt được | Chốt (2026-10) |
| 20 | Quét: bấm chụp là sang Check and save, đọc tiếp ở nền | Chốt (2026-10) |
| 21 | Hoá đơn dài / bị cắt: để trống thay vì đoán, quét tiếp phần còn lại | Chốt (2026-10) |
| 22 | Hoá đơn ngoại tệ: đọc tiền trên giấy, quy đổi theo tỉ giá gõ lần trước | Chốt (2026-10) |
| 23 | Hoá đơn nghiêng: dòng theo độ nghiêng của chữ, ảnh được nắn thẳng rồi đọc lại | Chốt (2026-10) |
| 24 | 5 tab thật: Home · Transactions · Wallet · Belongings · Plan; bỏ (+) | Thay bởi #57 |
| 25 | Recurring kiểu Monarch: mọi khoản cố định một chỗ, lọc theo loại, list/lịch | Chốt (2026-10); giờ là Money › Fixed costs (#57) |
| 26 | Belonging theo mục đích: để bán → lời/lỗ nếu bán bây giờ; giữ dùng → chi phí thật/tháng | Chốt (2026-10), thay #18 |
| 27 | Lời của một món tính cả điểm; điểm dùng ở đâu cũng được vào tài sản ròng, điểm khoá thì không | Chốt (2026-10) |
| 28 | Dự báo theo từng tài khoản, gợi ý chuyển tiền giữa tài khoản của mình | Chốt (2026-10) |
| 29 | Safe to spend nhìn tới hết các kỳ thẻ gần nhất, tính lương về trước đó | Chốt (2026-10) |
| 30 | Ngày làm việc Nhật: lương lùi về trước, thẻ và trả góp lùi về sau | Chốt (2026-10) |
| 31 | Tỉ giá, giá vàng, giá crypto tự lấy qua mạng; không gõ tay; tắt được | Tỉ giá: chốt. Giá vàng, crypto: bỏ (#56) |
| 32 | Không kết nối ngân hàng; nhập gần như tự động bằng Apple Pay, email thẻ, share sao kê | Chốt (2026-10) |
| 33 | Pro mua một lần (¥980), không subscription, không quảng cáo | Chốt (2026-10) |
| 34 | Bấm chụp là xong: không đọc lại ảnh sau khi chụp | Chốt (2026-10) |
| 37 | Sổ đi ra/vào bằng file .mochi theo 6 phần; mỗi lần import hỏi thay hay gộp, nói trước rồi mới ghi | Chốt (2026-10), sửa #5 |
| 38 | Màn Profit: lời theo tháng có biểu đồ, món lời/lỗ nhất; ô "Profit this month" trên Belongings và Home | Chốt (2026-10); màn thành Reports › Profit (#57, #61) |
| 36 | Home mở bằng "You have" (tổng tài sản đang có, nguồn chọn trong Settings); bỏ Safe to spend khỏi mọi màn | Thay bởi #58 (tổng tiền đang có vẫn trên Home, không chọn nguồn) |
| 39 | Share › Mochi: link người dùng share được mở một lần trên máy để lấy tên và giá; extension không ghi sổ, app nhận từ hộp chờ | Chốt (2026-10) |
| 42 | Apple Pay tự ghi: tham số tuỳ chọn, Ask me tắt, category và thẻ học từ lần đã duyệt; chỉ cái chưa biết vào To review | Chốt (2026-11), sửa #16 |
| 56 | Mochi là app quản lý bán hàng; bỏ hẳn phần tài chính cá nhân | Chốt (2026-12), thay #31 (giá vàng, crypto) |
| 57 | Bốn tab Home · Stock · Money · Reports, nút ⊕ Mua / Bán trên mọi tab | Chốt (2026-12), thay #24 |
| 58 | Home mở bằng lãi tháng này, rồi việc cần làm | Chốt (2026-12), thay #36 |
| 59 | Mỗi lần mua một dòng, không bao giờ tự gộp | Chốt (2026-12) |
| 60 | Ghi nhanh là mặc định; theo dõi từng bước là tuỳ chọn, tiền đi theo cách ghi | Chốt (2026-12) |
| 61 | Lãi ròng trừ chi phí bán hàng; khoản chưa phân loại để ngoài và nói rõ | Chốt (2026-12), sửa #38 |
| 62 | Trả hàng không phải là hoàn tác | Chốt (2026-12) |
| 63 | Đọc ảnh chụp đơn hàng trên máy; không đăng nhập sàn | Chốt (2026-12) |
| 64 | Sổ cũ mở nguyên vẹn, sao lưu một bản trước lần ghi đầu | Chốt (2026-12) |

## Đã bỏ — đừng đưa lại

Muốn đưa lại một thứ dưới đây → dừng, hỏi người, viết design doc giải thích điều gì đã đổi.

- **Biểu đồ số dư tiền mặt** trên Overview — thử 2 lần, bỏ 2 lần (#3).
- **Card "Richer or poorer?"** + `CashFlowSheet` + `Store.thisMonth` (#7).
- **Card "Sell these to stay above the reserve"** — gợi ý bán item để bù thiếu.
- **Màn hình Activity** (ledger `LedgerEntry`) — bị coi là rối (#6). Transactions (#12) không phải nó: là danh sách chi tiêu người dùng tự sửa, không phải nhật ký thao tác.
- **Toggle iCloud backup** — chưa từng ghi gì (#5).
- **`Store.realCash`, `saleContribution`** — thay bằng 4 con số (#2).
- **Lấy tháng dương lịch thay cho closing day** khi thẻ không có closing day — đếm đôi bill trả thẻ (#4).
- Cost basis, expected margin, điểm, stock trên thẻ ở Overview — là phần tính nháp, đã có chỗ khác.

- **Budget, Goals, đầu tư, vàng, crypto, tiền cho vay, chia bill, "What Home counts"** (#56). Dữ liệu cũ vẫn nằm trong file.

## Chi tiết

### 1. Item không di chuyển tiền
- **Bối cảnh:** sổ có nhiều khoản chi không phải hàng bán lại; tự động trừ ví khi mua sẽ lệch số dư ngân hàng.
- **Quyết định:** thêm / sửa / bán / import item không đụng ví, điểm, nợ thẻ. Số dư gõ tay từ ngân hàng và sao kê.
- **Hệ quả:** `Store.purchases(on:in:)` liệt kê item quẹt thẻ trong tháng để đối chiếu với sao kê.

### 2. Bốn con số
- **Bối cảnh:** một con số "tiền thật" trộn cash, nợ, stock và bị hiểu sai.
- **Quyết định:** `cashNow`, `safeToSpend`, `monthlyCashFlow`, `netWorth` tách hẳn. Khoản vay đồng nằm ngoài cả bốn.
- **Hệ quả:** mỗi con số một hàm, một bộ test.

### 3. Không biểu đồ số dư
- **Bối cảnh:** biểu đồ chỉ trả lời "có thiếu không" nếu người đọc tự trừ; trông như đường tài sản nhưng di chuyển vì lý do không phải tài sản (trả thẻ làm nó giảm mà net worth không đổi; bán lỗ làm nó tăng mà bạn nghèo đi).
- **Quyết định:** Overview trả lời bằng chữ: `paymentsDue` (một dòng mỗi ngày + số dư chạy) và `shortfall`.
- **Hệ quả:** `projectedCashBalance` giữ lại vì `paymentsDue` và Stats dùng chung vòng đi; không đưa lên màn hình.

### 4. Thẻ không closing day
- Xem [design/card-cycle.md](design/card-cycle.md).

### 5. Backup cục bộ
- Xem [design/local-backups.md](design/local-backups.md).

### 6. Ledger ghi, không hiện
- **Bối cảnh:** màn hình Activity bị bỏ vì rối.
- **Quyết định:** vẫn ghi `LedgerEntry` mỗi lần tiền di chuyển (mua/bán là kind `"x"`).
- **Hệ quả:** là bản ghi duy nhất *vì sao* số dư gõ tay đổi, không dựng lại được sau này.

### 7. Bỏ "Richer or poorer?"
- **Bối cảnh:** trước khi có snapshot thứ hai, con số duy nhất hiện được là `planned` — một dự báo — và bị đọc như kết quả thật.
- **Quyết định:** chuyển động thật tháng-qua-tháng thuộc Stats, vẽ từ snapshot (một lần đọc là một điểm, thấy rõ).
- **Hệ quả:** `monthlyCashFlow` và test giữ lại cho màn hình nào hiện nó sau.

### 8. Năm tab
- **Bối cảnh:** iOS gập tab thứ 6 vào "More", chôn Activity và Settings sau một lần chạm.
- **Quyết định:** Overview · Inventory · Stats · Wallet · Settings. Loan book mở từ Wallet.

### 9. Light only
- **Bối cảnh:** palette Organic một giọng (nền kem, chữ mực), không có bản tối. Dark mode làm chữ trắng trên card kem.
- **Quyết định:** `.preferredColorScheme(.light)` + pin interface style.

### 10. Purchase key
- Xem [design/sheet-import.md](design/sheet-import.md).

### 11. Fresh install rỗng
- **Bối cảnh:** người bán Mercari và người trade-in MapCamera cần channel khác nhau, phí khác nhau; list điền sẵn là 4 thứ phải xoá trước thứ thật đầu tiên.
- **Quyết định:** `AppData.empty` không có gì. Settings giải thích channel và đưa nút +.

### 12. Ledger giao dịch
- **Bối cảnh:** #1 giữ số dư gõ tay; muốn thành app tài chính cho nhiều người thì phải biết chi vào đâu. Người dùng: "các app khác làm thế nào" — Monarch, Zaim, Money Forward đều là ledger.
- **Quyết định:** `Transaction` (spend / income / move / refund / asset / adjustment). `Wallet.balance` là số mở; số dư = số mở + Σ ảnh hưởng. Gõ lại số dư = một giao dịch `.adjustment`. Lịch (lương, bill, trả thẻ, trả góp, tích luỹ) tự ghi vào ngày đến hạn. Mua belonging là giao dịch `.asset` gắn `itemID`.
- **Hệ quả:** `ledgerStart` chia sổ cũ/mới — trước ngày đó tính như cũ, nên mở sổ cũ không đổi con số nào (`switchingToTheLedgerChangesNoFigure`). Chu kỳ thẻ tính từ giao dịch, sao kê gõ tay là mỏ neo. `LedgerEntry` vẫn ghi (#6). Chi tiết: [design/transactions.md](design/transactions.md).

### 13. Lương ngày payday
- **Bối cảnh:** "until payday" kết thúc đúng ngày lương; tính lương đó vào làm Safe to spend phình ra bằng một tháng lương.
- **Quyết định:** horizon `.payday` bỏ income rơi đúng ngày cuối. Test `untilPaydayDoesNotCountThatDaysSalary`.

### 14. Tab mới
- **Bối cảnh:** Stats (quá khứ) và Overview (tương lai) chia nhau con số bán hàng; app chung cần chỗ cho giao dịch và kế hoạch. "This pay period" trên Home khó hiểu → tab riêng.
- **Quyết định:** Home · Transactions (+ Spending) · Add (mở capture) · Belongings · Plan (Budget / Goals / Subscriptions). Stats gộp vào Belongings (bán theo kỳ) và Net worth (biểu đồ từ snapshot). Accounts, People, Settings là màn hình đẩy vào, không phải tab.
- **Hệ quả:** biểu đồ có ở Spending và Net worth; biểu đồ số dư tiền mặt vẫn cấm (#3).

### 15. Dark mode, font hệ thống
- **Bối cảnh:** #9 vì palette kem không có bản tối; font hiển thị chỉ Latin-1 nên tiếng Việt/Nhật đã phải rơi về font hệ thống.
- **Quyết định:** mọi token `Color.dynamic(light, dark)`; font hệ thống, số `monospacedDigit`. Tên namespace `Organic` giữ nguyên để không đổi call site.

### 16. Nhập liệu offline
- **Bối cảnh:** người dùng không muốn AI online; nhập tay là lý do số 1 người ta bỏ app tài chính.
- **Quyết định:** VisionKit quét → Vision OCR (ja, en) → `ReceiptParser` (luật, có test) → `Store.guess` (nhớ theo số đăng ký インボイス hoặc tên, thẻ theo 4 số cuối, category theo luật/lịch sử). Foundation Models chỉ iOS 26 và chỉ khi máy có. Vị trí so với nơi đã lưu trước; tên chỗ mới lấy từ Apple Maps (#19). Apple Pay qua Shortcuts automation → To review. CSV sao kê có khớp trùng.
- **Hệ quả:** mọi thứ đoán ra đều nói *vì sao* cạnh ô, và chờ ở To review khi không chắc.

### 17. iCloud chia sẻ
- **Bối cảnh:** hộ gia đình cần hai máy một sổ; #5 bỏ toggle vì nó không ghi gì.
- **Quyết định:** `CloudSync` — cả sổ là một record trong zone riêng, share cả zone. Bản mới hơn thắng, bản bị thay được backup trước. Tắt cho tới khi Info.plist có `MochiCloudSyncEnabled` và container tồn tại ([setup-xcode.md](setup-xcode.md)).
- **Hệ quả:** backup cục bộ của #5 vẫn chạy như cũ.

### 18. Chi phí thật của belonging
- **Bối cảnh:** ở Nhật, app "hỗ trợ resell" dễ bị ghét; nhưng biết một món thực sự tốn bao nhiêu thì ai cũng cần.
- **Quyết định:** belonging hiện (giá mua − tiền bán ròng hoặc giá trị hiện tại) / số tháng giữ. Dưới một tháng thì không hiện. Không có chữ "profit" trên màn hình belonging. `boughtToResell` chỉ đổi lời nhắc 古物商.

### 19. Tên địa danh khi quét
- **Bối cảnh:** "Where you were when you scanned" không nói gì; người dùng muốn thấy tên chỗ. iPhone không đổi toạ độ ra tên được khi offline.
- **Quyết định:** `Store.placeName` hỏi sổ trước (`Finance.placeName`: tên đã lưu trong 80 m, rồi cửa hàng hay trả tiền ở đó), chỉ khi sổ không biết mới hỏi Apple Maps (`CLGeocoder`: landmark, không có thì quận + phường). Tên lưu vào `Transaction.placeName`, lần sau ở gần đó không hỏi lại. `AppData.lookUpPlaceNames` (nil = bật) tắt ở Settings › Your data.
- **Hệ quả:** đây là thứ duy nhất trong luồng quét gửi dữ liệu ra ngoài (toạ độ, không có số tiền hay hoá đơn); màn Check and save ghi rõ "From Apple Maps". Không mạng thì vẫn lưu toạ độ, không có tên. Không phải AI.

### 20. Quét: bấm chụp là sang Check and save
- **Bối cảnh:** chờ đọc xong ảnh (và model on-device) mới rời camera làm bấm chụp có cảm giác treo.
- **Quyết định:** rời camera ngay với những gì đọc được lúc ngắm; ảnh nét đọc ở nền, chỉ điền ô người dùng chưa sửa; Save chờ tới khi đọc xong ảnh. Camera dùng thiết bị nhiều ống kính để tự sang macro.

### 21. Hoá đơn dài, bị cắt, nhiều ngôn ngữ
- **Bối cảnh:** chụp mỗi phần dưới thì tên cửa hàng bị lấy từ một dòng hàng; chụp mỗi phần trên thì "tổng" là món đắt nhất. Vision đọc theo chữ của ngôn ngữ đứng đầu: Nhật trước thì tiếng Việt mất dấu, Việt trước thì tiếng Nhật thành "·160".
- **Quyết định:** parser để trống chứ không đoán (`missingTop` / `missingBottom`); Check and save báo và có "Scan the rest", hai phần ghép bằng `ReceiptDraft.joined` (dòng trùng ở chỗ chồng lên chỉ giữ một), ảnh xếp phần đầu ở trên. Từ khoá Nhật / Anh / Việt có điểm mạnh yếu (総合計 > 合計 > thành tiền), từ Latin dài được sai một chữ. Số tiền đọc theo dấu phân cách (74.700 là nghìn, 25.35 là xu, làm tròn về đơn vị). Đọc theo thứ tự ngôn ngữ của sổ; trông sai chữ thì đọc lại thứ tự kia (`ReceiptReader.otherOrder`), hoà điểm thì giữ bản đọc lại.
- **Hệ quả:** `ReceiptCasesTests` giữ các dòng Vision thật đọc ra (cả bản đọc sai). Hoá đơn ngoại tệ: xem #22.

### 22. Hoá đơn ngoại tệ
- **Bối cảnh:** hoá đơn Việt trong sổ yên bị ghi "¥125,000" và còn được gợi ý làm belonging.
- **Quyết định:** `ReceiptParser.currency` đọc ¥/円, ₫/VND/"d" sau số, $/USD, €/EUR; không có ký hiệu thì chữ Nhật = yên, chữ/từ Việt = đồng; không có gì thì nil (tiền của sổ, không đoán). Khác tiền của sổ: giao dịch giữ `currency` + `foreignAmount` + `rate` (các trường màn sửa giao dịch đã dùng), số trong sổ = `Finance.convert` theo tỉ giá gõ lần trước (`data.rates`); chưa có tỉ giá thì chưa lưu được. Ngưỡng belonging so sau khi quy đổi. "It was in yen" bỏ nhận diện sai.
- **Hệ quả:** không tra tỉ giá online — sao kê thẻ mới có tỉ giá thật. Xu ($4.85) làm tròn về đơn vị như mọi số trong sổ.

### 23. Hoá đơn chụp nghiêng
- **Bối cảnh:** chụp nghiêng thì giá bên phải lệch lên/xuống quá nửa dòng so với tên bên trái; ghép theo toạ độ y ráp "合計" với giá của dòng khác. Khung khoanh chữ nhật thẳng không theo chữ.
- **Quyết định:** ghép dòng theo hướng của chữ (4 góc Vision trả về); cụm ngắn Vision cho hộp vuông nên mượn hướng của cụm dài gần nhất. Khung khoanh vẽ theo 4 góc (`LineOutline`). Sau khi chụp, ảnh được cắt tờ giấy ra và nắn phối cảnh (mô hình tài liệu, và tứ giác lớn nhất — mô hình có lúc khoanh sai), tăng tương phản, đọc lại; giữ bản đọc điểm cao nhất cùng ảnh của nó.
- **Hệ quả:** đọc ảnh lâu hơn (tối đa 3 ảnh × 2 thứ tự ngôn ngữ); Save chờ trong lúc đó.

### 24. Tab Wallet, bỏ (+)
- **Bối cảnh:** tiền nằm ở Accounts (mở từ Home), đầu tư ở Net worth, đồ ở Belongings — người dùng không biết vàng, cổ phiếu, tài khoản thuộc đâu. (+) chiếm một ô tab mà không phải màn hình.
- **Quyết định:** Wallet = "có bao nhiêu, nợ bao nhiêu": net worth ở đầu (biểu đồ bấm vào), rồi tài khoản, điểm, thẻ, trả góp, Every month, People, đầu tư (NISA, cổ phiếu, vàng). Belongings = đồ mua để dùng. Quét hoá đơn vào từ Home, nút nhỏ ở Transactions, widget Scan, Control Center, Action button, Siri. Không thêm tab thứ 6: iPhone gom ô thứ 6 vào "More".
- **Hệ quả:** Settings không còn mục tiền nào; loan book mở từ People. `-tab 2` là Wallet.

### 25. Recurring kiểu Monarch
- **Bối cảnh:** tiền nhà không phải subscription, nhưng người dùng muốn thấy mọi khoản cố định ở một chỗ như Monarch (Rocket Money và Money Forward tách riêng).
- **Quyết định:** Plan › Recurring thay Subscriptions: theo tháng, ô tổng (tiền vào / bills / subscriptions / còn phải trả), lọc All · Bills · Subscriptions · Income, xem List (Upcoming / Done) hoặc Calendar, thêm khoản mới tại đây. Loại suy từ khoản: thu nhập, `category == "subscription"`, còn lại là bill. "Still using it?" giữ cho subscription. Wallet bỏ Every month, chỉ còn một dòng dẫn sang.
- **Hệ quả:** `Finance.recurringDue` / `recurringTotals` / `recurringIncomeByDay` có test; không đổi dữ liệu lưu.

### 26. Belonging theo mục đích
- **Bối cảnh:** #18 cấm chữ "profit" vì sợ app resell bị ghét. Người dùng chính mua bán khoảng 100 món/năm và cần lời/lỗ của từng món (docs/why.md, câu 4–5).
- **Quyết định:** `Item.boughtToResell` quyết định con số chính: món để bán hiện "bán bây giờ lời/lỗ ¥X" (sau phí, ship, phí rút, cộng điểm); món giữ dùng hiện chi phí thật mỗi tháng như #18. Belongings lọc To sell / To use / Sold.
- **Hệ quả:** #18 còn đúng cho món giữ dùng.

### 27. Điểm
- **Bối cảnh:** "Lời phải tính điểm" (phỏng vấn). PayPay dùng như tiền; điểm MapCamera chỉ dùng ở MapCamera.
- **Quyết định:** lời = tiền về − giá mua − phí + điểm (1 điểm = ¥1, chỉnh được theo ví điểm); luôn hiện kèm phần tiền. Ví điểm có cờ "dùng ở đâu cũng được": loại đó vào tài sản ròng, loại khoá thì không. Không điểm nào vào tiền mặt hay Safe to spend.
- **Hệ quả:** CLAUDE.md mục Points sửa theo.

### 28. Dự báo theo tài khoản
- **Bối cảnh:** tổng của hộ đủ nhưng ngân hàng vợ thiếu đúng ngày thẻ vợ trừ; dự báo cộng chung thì báo "ổn".
- **Quyết định:** mỗi tài khoản có dự báo riêng (thẻ trừ từ đâu, lương và rút marketplace vào đâu); thiếu thì gợi ý "chuyển ¥X từ A sang B trước ngày Y"; "Đã chuyển" ghi một giao dịch move. Home vẫn một con số cho cả hộ.

### 29. Safe to spend
- **Bối cảnh:** người dùng: "đủ trả tới 27/10, sau lương 25/10 hay không". "Tới ngày lương" bỏ đúng khoản lương dùng để trả thẻ ngày 27.
- **Quyết định:** horizon mặc định = ngày trả muộn nhất của các kỳ thẻ gần nhất; tính lương và tiền marketplace rút kịp trước ngày đó. Phần đã quẹt chưa vào sao kê hiện riêng, không trừ.

### 30. Ngày làm việc
- **Quyết định:** lịch ngày nghỉ Nhật tính theo luật (ngày cố định, Happy Monday, xuân/thu phân, nghỉ bù, 国民の休日). Lương lùi về ngày làm việc trước; thẻ, trả góp lùi về ngày làm việc sau; rút marketplace đếm ngày làm việc.

### 31. Giá tự lấy
- **Bối cảnh:** người dùng không muốn gõ tỉ giá; có vàng, crypto.
- **Quyết định:** tỉ giá, giá vàng (theo thị trường sẽ bán), giá crypto lấy qua mạng; chỉ gửi mã tiền / loại vàng / tên coin, không gửi số lượng. Offline dùng giá gần nhất và ghi ngày. Tắt được trong Your data. Đầu tư không bao giờ vào tiền mặt hay Safe to spend.
- **Hệ quả:** #22 còn đúng phần đọc tiền trên hoá đơn; phần "không bao giờ tra tỉ giá" bỏ.
- **Đã làm (tỉ giá, 2026-10):** open.er-api.com (ExchangeRate-API, miễn phí, không key, cập nhật một lần một ngày, có VND — ECB/Frankfurter không có). Chỉ gửi mã tiền của sổ. Tra tối đa hai lần một ngày và ngay khi gặp loại tiền chưa có tỉ giá; công tắc "Look up exchange rates" trong Your data. Màn Check and save bỏ ô gõ tỉ giá; không có tỉ giá thì lưu vào To review.
- **Đã làm (vàng, crypto, 2026-10 — .planboard/gold-crypto):** vàng theo **giá thế giới** (gold-api.com, XAU/USD) × tuổi vàng × khối lượng × tỉ giá — trang SJC chặn app bằng kiểm tra chống bot, Tanaka không vào được, nên không có giá tiệm và không có ô chênh lệch (người dùng chọn). Crypto: CoinGecko, 10 coin phổ biến + tìm mọi coin. Vàng tra mỗi ngày, coin mỗi giờ; công tắc riêng "Look up gold and coin prices". Chỉ gửi "XAU" và tên coin.

### 32. Không kết nối ngân hàng
- **Bối cảnh:** Nhật phải đăng ký 電子決済等代行業; thẻ, PayPay không có API cá nhân; aggregator cần server và tiền.
- **Quyết định:** nhập gần như tự động: Apple Pay qua Shortcuts (hỏi category hoặc lưu im), email báo chi tiêu của thẻ qua Shortcuts, share CSV/PDF vào Mochi. Kết nối thật để sau, như Pro, qua bên đã có giấy phép.

### 33. Pro một lần
- **Tạm thời (2026-10):** Pro chưa có trong app; giá vàng/crypto miễn phí tới khi làm Pro (planboard gold-crypto D4).
- **Quyết định:** Pro mua một lần ¥980 (giá riêng theo nước; ¥980 thay ¥1,000 vì giá lẻ dễ mua hơn), Family Sharing, dùng thử 14 ngày bằng món ¥0. Free luôn có: thẻ, Safe to spend, scan, belongings, export. Pro: sổ chung, Buy advice, giá vàng/crypto, import, Ask Mochi. Không quảng cáo, không bán dữ liệu.

### 34. Không đọc lại ảnh sau khi chụp
- **Bối cảnh:** trước đây camera đọc hoá đơn lúc ngắm, bấm chụp xong lại đọc ảnh lần nữa (cắt, làm thẳng, sửa ngôn ngữ) rồi điền đè những ô chưa sửa. Người dùng phải chờ thêm, và lần đọc thứ hai có thể ra số khác với số vừa thấy trong khay, trông như app tự đổi ý.
- **Quyết định:** khay lúc bấm chụp là kết quả. Ảnh chụp chỉ được lưu làm hoá đơn, không đọc lại. Ảnh chọn từ Photos không có lần đọc lúc ngắm nên vẫn được đọc đầy đủ (`ReceiptReader.read`).
- **Hệ quả:** model trên máy (iOS 26) không còn chạy sau khi chụp; vẫn chạy cho ảnh chọn từ Photos. "Scan the rest" vẫn ghép hai lần đọc lúc ngắm.


### 35. Net worth không vẽ "By type"
- **Bối cảnh:** canvas Net worth có nút Net worth | By type. Snapshot tháng chỉ giữ tiền mặt, nợ thẻ, nợ trả góp và net worth; vẽ theo loại nghĩa là vẽ lại đường tiền mặt theo thời gian.
- **Quyết định:** bỏ "By type". Net worth chỉ có một đường; chọn khoảng (This year · 12 months · Every reading) ở thanh trên. Đường tiền mặt vẫn cấm (#3).

### 36. "You have" thay Safe to spend
- **Bối cảnh:** người dùng (comment trên canvas, 2026-10-12) muốn đầu Home là tổng tài sản đang có — tiền mặt, ngân hàng, tiền trong các trang chợ đồ cũ, vàng, crypto — và số phải trả thẻ ngay sau; Safe to spend bỏ hẳn.
- **Quyết định:** `Finance.holdings` cộng các nguồn bật trong Settings › What Home counts (mặc định: bank and cash, marketplace balances, gold, crypto; bật thêm được funds, points, lent). Không trừ nợ — khác net worth ở Wallet. Thẻ "To pay on cards" ngay dưới, có dòng "Left once they are paid" (`Finance.leftAfterCards`). Widget, Siri ("How much do I have"), Assistant đổi theo; widget giữ kind "SafeToSpend", intent giữ tên kiểu để cái đã đặt vẫn chạy.
- **Hệ quả:** #2 còn đúng là không gộp các con số; Home nay đứng đầu bằng "You have". `Finance.safeToSpend` và test giữ lại (Coming up và gợi ý chuyển tiền đi từ tiền mặt của nó) nhưng không hiện ở đâu. Mục tiêu (Goals) không còn "giữ lại khỏi Safe to spend" trên màn nào.

### 37. Export / import theo phần, file .mochi
- **Ngày:** 2026-10-12
- **Bối cảnh:** file export là `.json` nên share sang iPhone không có "mở bằng Mochi"; nút Import thay cả sổ ngay khi chọn file, không hỏi; muốn sửa riêng đồ đạc (làm lại từ Google Sheet) mà không đụng ví, thẻ, giao dịch.
- **Quyết định (.planboard/book-transfer):** đuôi riêng `.mochi` (UTI `com.hoangtuan.mochi.book`, khai trong Info.plist) — không nhận mọi `.json`, để Mochi không hiện trên JSON của app khác; nút Import vẫn nhận `.json` cũ. Sáu phần: Belongings · Wallets, cards and debts · Transactions · Plan · Net worth history · Settings — thẻ đi cùng trả góp, không tách nhỏ hơn. Mỗi lần import chọn Replace (phần đó thành đúng file) hay Merge (theo id, bản trong file thắng khi trùng; Settings luôn thay). Màn Import liệt kê phần, "Book N · file M", chỉ bật sẵn phần khác sổ, dòng nói trước kết quả, rồi hộp xác nhận. Sổ hiện tại luôn được lưu thành bản sao có giờ trước khi ghi.
- **Hệ quả:** `BookTransfer` (Models) thuần, có `BookTransferTests`. `AppData.exportedGroups` chỉ có trên file export; nil = cả sổ. Liên kết tới món đồ không còn (trả góp, giao dịch) về nil như khi xoá một món. Earlier copies vẫn thay cả sổ như cũ.
- **Sửa (2026-12-24, .planboard/mochi-decide D8):** file có 0 mục ở một phần (không có món đồ nào) mà phần đó vẫn bật sẵn, bấm Replace và xác nhận một lần là cả Belongings trong sổ bị xoá trắng. Nay dưới Replace, phần file có 0 mục tắt sẵn và ghi "The file has none" (`BookTransfer.startsOn`, `isEmpty`); vẫn bật tay được, khi đó nút đếm nó như mọi phần (`changing` vẫn có nó). Merge: phần không đổi không đếm vào nút và toast (như trước). Test: `DecisionRulesTests.aPartTheFileHasNoneOfStartsOffUnderReplaceButCanBeTaken`.
- **Sửa (2026-12-24, .planboard/mochi-decide A1):** phần có số mục bằng nhau mà nội dung khác ghi "21 each, some changed" thay cho "Book 21 · file 21" (đọc như không có gì để lấy). Chỉ là chữ, hành vi không đổi.

### 38. Màn Profit
- **Ngày:** 2026-10-12
- **Bối cảnh:** người dùng (comment trên canvas) muốn thấy lời tháng này, bấm vào thì ra lời cả năm theo từng tháng có biểu đồ. #14 đã gộp Stats vào Belongings › Sold và để biểu đồ chỉ ở Spending và Net worth.
- **Quyết định:** ô "Profit this year" trên Belongings và Home đổi thành "Profit this month" (cả điểm, như #27); bấm mở màn Profit (đẩy trong tab Belongings): tổng năm kèm phần tiền và điểm, cột 12 tháng từ đường 0 (lời xanh, phần điểm nhạt hơn ở đỉnh; lỗ đỏ bên dưới), danh sách tháng có bán, 3 món lời nhất và 3 món lỗ nhất; ◀ ▶ đổi năm trong những năm có bán.
- **Hệ quả:** #14 sửa: biểu đồ có ở Spending, Net worth và Profit. Biểu đồ số dư tiền mặt vẫn cấm (#3). `Finance.profitByMonth`, `extremeTrades`, `saleYears` có `ProfitByMonthTests`. Hai số "Profit this month" trên Home và Belongings là cùng một số do người dùng chọn giữ cả hai.

### 39. Share từ Mercari vào Mochi
- **Ngày:** 2026-10-12
- **Bối cảnh:** muốn ghi đồ vừa mua trên Mercari nhanh nhất; Share trong Mercari không có Mochi. Trang item Mercari in sẵn giá (`product:price:amount`) và tên (`og:title`) cho link preview, không cần đăng nhập ([design/share-from-shops.md](design/share-from-shops.md)).
- **Quyết định:** Share Extension `MochiShare`. Link người dùng tự share được mở **một lần, từ máy, đúng URL đó**, chỉ để lấy tên, giá, shop và ảnh; không gửi gì từ sổ đi; tắt bằng "Read links you share" ở Your data (`AppData.lookUpListings`, nil = bật). Đọc không ra hoặc giá ngoại tệ thì ô giá để trống, không đoán. Extension không bao giờ ghi sổ: nó để `SharedEntry` vào `share-inbox/` trong App Group, app nhận lúc mở hoặc quay lại (`Store.takeSharedEntries`) và ghi như thêm tay, nên món có transaction asset ở Transactions.
- **Hệ quả:** thêm một chỗ hỏi mạng bên cạnh #19 và #31. `ListingReader` (Engine, thuần) có `ListingReaderTests`; `ShareInboxTests` giữ luật nhận (id của entry là id của món, nhận hai lần ra một món; tài khoản không còn thì để trống). `MoneyField` đọc tiền của sổ từ `\.bookCurrency` để extension dùng được mà không cần `Store`.

### 40. Lịch không tự ghi tiền; Home bỏ Coming up
- **Ngày:** 2026-10-24
- **Bối cảnh:** người dùng (comment trên canvas): lương, subscription… không được tự cộng trừ vào tài khoản, chúng chỉ là dự định để theo dõi; Coming up trên Home cũng bỏ. Trước đó `Store.postDueSchedules` (lúc mở app và quay lại) tự ghi transaction cho mọi lịch tới ngày.
- **Quyết định:** không lịch nào tự ghi: mục Every month, tiền trả thẻ (`payFrom`), trả góp, đầu tư định kỳ. `Finance.duePostings` giờ chỉ *đề xuất* những gì đã tới ngày mà sổ chưa có (cùng lịch, cùng ngày), trong 62 ngày gần nhất (`confirmWindowDays`); Plan › Recurring có mục "To confirm", mỗi dòng một nút Paid / Received (`Store.confirmSchedule`) ghi đúng transaction đó vào ngày của nó. Mục Every month chỉ "Done" khi đã được ghi (`RecurringDue.toConfirm`). Dự tính (cảnh báo tài khoản thiếu, gợi ý chuyển tiền) vẫn tính lương và bill sắp tới: đó là dự tính, không đụng số dư. Transaction đã tự ghi trước đây giữ nguyên. Home bỏ Coming up và danh sách thẻ trong ô "To pay on cards".
- **Hệ quả:** khi chưa xác nhận, số dư không đổi nhưng vài con số tính theo ngày vẫn đi tiếp: thẻ quá ngày trả được coi là đã trả, nợ trả góp giảm theo lịch. Bỏ qua lâu thì "You have" cao hơn thực tế cho tới khi bấm xác nhận. `AppData.postedThrough` thành field chết, giữ để đọc sổ cũ. Sổ mẫu ghi sẵn các lịch cũ hơn 7 ngày, để lại tuần gần nhất trong To confirm. Test: `LedgerTests.aScheduleWaitsToBeConfirmedAndMovesNoMoneyOnItsOwn`, `anUnconfirmedScheduleDropsOffAfterTheWindow`.

### 41. Màn rộng: ít nhất 2 cột, cả dọc lẫn ngang
- **Ngày:** 2026-10-25
- **Bối cảnh:** người dùng (comment trên canvas, Budget — iPad): nhiều màn để một cột 680 pt giữa iPad và máy gập, phí chỗ; phải theo cách Apple làm, ít nhất 2 cột cả khi xoay ngang hay dọc. Trước đó chỉ Home, Wallet, Belongings, Buy advice có 2 cột (docs/design/adaptive-layout.md bản 2026-10-02: "danh sách và form giữ một cột đọc được"). Chốt qua planboard (.planboard/wide-layout).
- **Quyết định:** 2 cột mỗi khi size class ngang là regular (iPad dọc, ngang, máy gập mở, chia màn mà app chiếm phần lớn); compact giữ bố cục iPhone. Transactions, Belongings, Settings: danh sách | dòng đang chọn (`ListDetail`), form sửa giao dịch nằm ngay ở cột phải. Plan: bỏ chọn phần, Budget + Goals | Recurring. Wallet: bỏ ba tab, Net worth + Accounts + Invested | Cards and plans. Spending, Net worth, Profit, People, Investments: `AdaptiveColumns`. Form ngắn giữ 1 cột trong form sheet; Check and save (ảnh | trường), thêm/sửa món, Import items 2 cột trong sheet cỡ trang. Thanh tab giữ trên cùng.
- **Đã cân nhắc:** Transactions danh sách | Spending (người dùng chọn kiểu chi tiết); Plan giữ chọn phần và chia 2 cột trong mỗi phần; luôn 2 cột trên iPad kể cả khi chia màn hẹp (cột ~200 pt, số bị cắt); mọi form 2 cột toàn màn.
- **Hệ quả:** `readableWidth` chỉ còn cho form một cột. Một trang mở trong cột phải không có thanh điều hướng riêng: `SheetScaffold` và `ItemDetailView` tự vẽ hàng tiêu đề khi có `closePane`. Canvas có artboard iPad ngang và dọc, sáng và tối cho mỗi màn.
- **Sửa 2026-12-25** (D6, .planboard/mochi-duo): người dùng chọn một cột khi cầm dọc màn trong của máy gập, dù trái quy tắc trên. Cầm dọc mỗi cột hẹp hơn màn ngoài: tên shop xuống 2–3 dòng, chip bị cắt. `ListDetail` giờ chỉ chia khi size class là regular **và** bề ngang đo được của màn ≥ `Organic.listDetailFrom` (720 pt; `ListDetail.splits`), không theo loại máy. Dưới ngưỡng: bố cục điện thoại, bấm dòng mở trang mới (Belongings, Settings: push như trước; Transactions: form của cột phải thành một trang push, Close để quay lại; điện thoại giữ sheet). iPad dọc (744 pt trở lên) và màn trong cầm ngang vẫn hai cột. Một trạng thái chọn cho cả hai bố cục (A1): gập, mở, xoay giữ nguyên mục đang mở (push ⇄ cột phải ⇄ sheet). Cùng ngưỡng cho các màn tổng quan: `AdaptiveColumns` (và `TwoColumnsByWidth` ở Wallet, Plan) chỉ hai cột khi bề ngang của nó ≥ `Organic.twoColumnsFrom` (680 pt), nên Home, Wallet, Plan, Spending và các trang được push cũng một cột khi cầm dọc màn trong.

### 42. Apple Pay tự ghi, không hỏi
- **Ngày:** 2026-11-13
- **Bối cảnh:** người dùng: automation Wallet "không tự động, còn bắt nhập". Ba chỗ chặn: Ask me mặc định bật (luôn hỏi category); Amount và Merchant là tham số bắt buộc nên Shortcuts dừng lại hỏi khi Wallet để trống; tắt Ask me thì mọi lần chạm vẫn vào To review, và category chỉ lấy từ rule, không học từ lịch sử. iOS không cho app tạo automation, không có API đọc giao dịch Wallet ở Nhật (FinanceKit chỉ Apple Card/Cash và vài ngân hàng UK), nên Shortcuts vẫn là đường duy nhất (#32).
- **Quyết định:** mọi tham số tuỳ chọn, Ask me mặc định tắt. `Finance.tapGuess`: category theo rule rồi theo lần chi đã duyệt gần nhất ở cùng shop; tài khoản theo lần chạm gần nhất cùng tên thẻ Wallet (`Transaction.walletCard`, mới, Optional) đã được duyệt. Đủ số tiền, tài khoản và category, không có rule hỏi → ghi xong luôn (`tapIsSettled`). Thiếu gì → To review như trước; không có số tiền → ¥0 trong To review. Sổ đọc lỗi → không ghi.
- **Hệ quả:** #16 sửa phần "Apple Pay → To review": chỉ cái chưa biết mới vào To review. Một lần sửa ở To review dạy cho lần sau. Test: `TapGuessTests`.

### 43. Đồ để dùng tính vào net worth, theo giá trị
- **Ngày:** 2026-12-24
- **Bối cảnh:** mua một máy ảnh để dùng bằng thẻ thì khoản nợ thẻ vào net worth còn cái máy thì không (`liquidation` chỉ cộng đồ để bán), net worth tụt cả giá máy; màn Track as a belonging lại hứa "Net worth = worth − giá". Chốt qua .planboard/mochi-decide (D1).
- **Quyết định:** `Finance.keptAtWorth` = Σ `estimatedPrice` của món `keep` chưa bán; `NetWorth.kept` là một dòng riêng trong Assets ("Things you use, at worth"), không trừ phí kênh vì không định bán. Dòng Belongings giữ nguyên là đồ để bán theo giá bán được. Câu xem trước của Track as a belonging lấy từ `Finance.belongingEffect(transaction:worth:toResell:)`: To use tính theo worth, To sell on theo số kênh đầu tiên trả về (kênh điểm = 0), đúng như net worth sẽ giữ.
- **Hệ quả:** mua đồ dùng bằng thẻ thì net worth chỉ đổi phần chênh (quy tắc đã ghi ở CLAUDE.md nay đúng cả cho đồ dùng). Snapshot tháng đầu tiên sau thay đổi sẽ nhảy lên bằng tổng đồ đang dùng: snapshot cũ không tính lại. Giá trị đồ dùng phải tự cập nhật thỉnh thoảng. Test: `DecisionRulesTests` (#43).

### 44. "Left once they are paid" chỉ tính tiền trả thẻ được
- **Ngày:** 2026-12-24
- **Bối cảnh:** `leftAfterCards` = holdings − cardsDue (#36) gồm cả vàng và coin, nên có thể dương lớn trong khi ngay dưới một tài khoản báo thiếu tiền trả thẻ. Chốt qua .planboard/mochi-decide (D2, A4).
- **Quyết định:** `Finance.leftAfterCards` = ngân hàng và tiền mặt + ví sàn − cardsDue, dù Settings › What Home counts chọn gì. "You have" giữ nguyên theo Settings. Siri "How much do I have" / "How much can I spend" (giữ câu cũ) trả lời "You have ¥X; ¥Y is left once the cards are paid".
- **Hệ quả:** hai con số trên một thẻ Home đếm hai cách, nên nhãn đổi thành "Cash left once they are paid"; widget và Ask Mochi đổi theo. #36 sửa phần `leftAfterCards`. Test: `HoldingsTests.theCardsDueAreShownApartAndTakenOffWhatIsLeft`, `DecisionRulesTests.leftAfterCardsCountsOnlyTheMoneyThatPaysThem`.

### 45. Safety reserve là mức báo thiếu
- **Ngày:** 2026-12-24
- **Bối cảnh:** Safety reserve sửa được trong Settings nhưng từ #36 không màn nào dùng; cảnh báo thiếu ở Home đo so với 0. Chốt qua .planboard/mochi-decide (D11, A5).
- **Quyết định:** `Finance.shortfall(_:reserve:)` đo so với reserve: báo thiếu từ ngày đầu tiên số dư cả hộ xuống dưới `safetyBuffer`, số thiếu = reserve − ngày thấp nhất. `Store.shortfall`, `cardRound` (.householdShort) và widget dùng reserve; từng tài khoản (`accountShortfalls`, gợi ý chuyển tiền) vẫn đo so với 0, vì đó là lúc lệnh trừ tiền thật sự hỏng. `DueDay.shortfall` vẫn là thiếu so với 0. Ask Mochi và Siri "What do I pay next?" thêm câu cảnh báo của Home khi đang thiếu (`Store.cardRoundLine`), kèm việc cần chuyển tiền.
- **Hệ quả:** cảnh báo có thể báo sớm hơn trước (sổ mẫu reserve ¥100,000). Thông báo "Short of cash" đổi theo; câu ở Home nói rõ "…, keeping the ¥X safety reserve" để không đọc nhầm khi ngân hàng vẫn còn tiền. Household ở Settings hiện nhưng không bấm được khi chưa bật chia sẻ iCloud (`CloudSync.isEnabled`): trang sửa mở ra mà không làm gì được. Test: `DecisionRulesTests.theShortfallIsMeasuredFromTheReserve`, `theHouseholdVerdictKeepsTheReserveAndAnAccountKeepsZero`.

### 46. Dòng Budget mở các khoản chi tạo nên nó
- **Ngày:** 2026-12-24
- **Bối cảnh:** "Household ¥64,940 of ¥10,000" mà không xem được khoản nào làm vượt. Chốt qua .planboard/mochi-decide (D3).
- **Quyết định:** `Finance.transactions(_:in:filter:search:category:)` lọc theo category đúng như `spendingByCategory` gom ("Other" là chưa có category; refund tính, belonging không); `BudgetStatus.Line.count` đếm bằng chính bộ lọc đó cho "See the N spends", mở Transactions lọc theo category và kỳ lương. Không thêm case vào `TransactionFilter`: đó là các chip trên màn, category là một tham số riêng.
- **Hệ quả:** danh sách và con số của dòng budget luôn khớp. Transactions nhận `Router.Scope` (category + kỳ): thay chỗ tháng và các chip bằng tên category và kỳ, × để quay về tháng. Test: `DecisionRulesTests.aCategoryListsExactlyWhatItsBudgetLineAddsUp`.

### 47. Tìm giao dịch theo tên tài khoản
- **Ngày:** 2026-12-24
- **Bối cảnh:** muốn xem một ví đã chi gì phải sang Transactions, mà ô tìm không tìm theo tài khoản. Chốt qua .planboard/mochi-decide (D9).
- **Quyết định:** `Finance.matches(_ t: Transaction, search:)` — một chỗ cho ô tìm Transactions — tìm trong shop, ghi chú, category và cả `account` / `toAccount`.
- **Hệ quả:** gõ "PayPay" ra cả khoản chi bằng PayPay và lần nạp vào PayPay. Test: `DecisionRulesTests.searchFindsTheAccountsATransactionMovesBetween`.

### 48. To review: vuốt "Looks right" nhận đoán
- **Ngày:** 2026-12-24
- **Bối cảnh:** một lần chạm Apple Pay chờ trong To review với "Transport?" đã đoán sẵn vẫn phải mở ra, bấm Done. Chốt qua .planboard/mochi-decide (D4).
- **Quyết định:** trong chip To review, vuốt một dòng sang phải quá ~110 pt là nhận đoán như nó đang có (`Store.settleAsIs` → `markReviewed`). Chỉ dòng không thiếu gì mới vuốt được: có số tiền khác 0, tài khoản có trong sổ, category đã đoán (`Finance.canSettleAsIs`); dòng thiếu thì phải mở. Hàng trong card của `ScrollView`, không phải `List`, nên `swipeActions` không dùng được: thêm `View.swipeAction` (Layout.swift) bằng `DragGesture`, có trong menu hành động của VoiceOver.
- **Đã cân nhắc:** nút nhỏ "Transport ✓" trên dòng (dòng chật); giữ như cũ.
- **Hệ quả:** vuốt khó khám phá; banner To review và chip không đổi. Test: `FlowsDecisionTests.onlyARowWithNothingMissingCanBeTakenAsItStands`, `looksRightKeepsTheGuessAndTakesTheRowOutOfToReview`.

### 49. Split this bill gợi ý người đã có, khớp tên gần giống
- **Ngày:** 2026-12-24
- **Bối cảnh:** chỉ gõ tên; "linh" thay vì "Linh" thành người thứ hai, khoản nợ ghi sang người mới. Chốt qua .planboard/mochi-decide (D5).
- **Quyết định:** `Finance.splitCandidates`: mọi người trong People (người có dòng lịch sử mới nhất trước), rồi partner của Household nếu chưa có; Split this bill hiện 4 người đầu thành chip "From People", chạm là thêm; người khác thì gõ tên. So tên bằng `Finance.personKey` (bỏ hoa/thường, dấu, full-width, đ→d): tên gõ tay lấy cách viết đã có trong sổ (`knownSpelling`), và `Store.split` cộng vào khoản nợ của cùng người dù gõ khác chữ.
- **Hệ quả:** hai người thật sự khác nhau chỉ vì dấu ("Lan" và "Lân") thành một người: hiếm hơn nhiều so với gõ sai hoa/thường, và tên vẫn sửa được trong People. Test: `FlowsDecisionTests` (#49).

### 50. Check and save luôn cho chọn "This is a belonging"
- **Ngày:** 2026-12-24
- **Bối cảnh:** lựa chọn biến một dòng hoá đơn thành đồ dùng chỉ hiện khi Large spend bật và có dòng vượt ngưỡng; tắt Large spend là mất. Chốt qua .planboard/mochi-decide (D6).
- **Quyết định:** khi không có dòng nào được gợi ý sẵn, cuối màn luôn có một dòng "This is a belonging": menu chọn cả hoá đơn hoặc một dòng đã đọc (`CaptureGuess.lines`, đã đổi sang tiền của sổ); không đọc được dòng nào thì bấm là chọn cả hoá đơn. Thẻ Track as a belonging hiện ra như khi được gợi ý, có "Change" để chọn dòng khác. Ngưỡng (rule của shop, hoặc Large spend khi bật) chỉ còn quyết định dòng nào được gợi ý sẵn.
- **Lệch so với plan:** plan nói tách ngưỡng khỏi công tắc Large spend. Công tắc đó không gửi thông báo nào, việc duy nhất của nó là gợi ý này; tách ra thì công tắc thành vô dụng. Nên giữ: công tắc bật/tắt gợi ý sẵn, còn lựa chọn thì luôn có.
- **Hệ quả:** Test: `FlowsDecisionTests.everyLineReadIsOfferedWhateverTheLargeSpendSwitchSays`; `HomeNetWorthAppTests.theLargeSpendSwitchStopsTheBelongingOffer` vẫn đúng cho gợi ý sẵn.

### 51. Buy advice: thanh "Pay at most" ẩn khi thẻ kết quả đang hiện
- **Ngày:** 2026-12-24
- **Bối cảnh:** kéo xuống tới thẻ kết quả thì cùng một số ¥ hiện hai lần, trong thẻ và trên thanh ghim. Chốt qua .planboard/mochi-decide (D7).
- **Quyết định:** thanh ở đáy ẩn khi quá nửa thẻ kết quả nằm trong vùng cuộn (`onScrollVisibilityChange`, iOS 18+); cuộn lên thì hiện lại. iOS 17 không hỏi được nên thanh luôn hiện như cũ.
- **Hệ quả:** ô tên sản phẩm (Buy advice, Add a belonging, Track as a belonging, cả tên đồ ở Check and save) không tự viết hoa chữ đầu (A3, `FormField(capitalises: false)`); ô tên shop và người giữ nguyên.

### 52. Tài khoản có trang riêng, như thẻ
- **Ngày:** 2026-12-24
- **Bối cảnh:** bấm thẻ ra trang xem trước, bấm tài khoản chỉ ra form sửa; muốn biết một ví đã chi gì phải sang Transactions tự lọc. Chốt qua .planboard/mochi-decide (D9).
- **Quyết định:** Wallet › Accounts: chạm một tài khoản tiền mở `WalletDetailView` — câu của dòng (lương vào, trả gì, thiếu ngày nào, `AccountWords`), số dư, "¥X in · ¥Y out this month", hạn chuyển/rút tiền, nút Edit account; bên phải (màn rộng) hoặc bên dưới: giao dịch tháng này chạm vào tài khoản (`Finance.walletMonth`: chi từ nó, tiền vào nó, move ở cả hai đầu, correction cũng tính), 5 dòng rồi "+ N more". Ví điểm vẫn mở form. Ô tìm Transactions tìm cả tên tài khoản (#47). docs/design/wallet-detail.md.
- **Hệ quả:** form sửa tài khoản xa thêm một chạm. `-open wallet` (với `-tab 2`) mở trang tài khoản đầu tiên. Test: `ScreensDecisionTests`.

### 53. Lịch Recurring chấm ở ngày tiền thật sự đi
- **Ngày:** 2026-12-24
- **Bối cảnh:** lịch đã chấm theo ngày làm việc trong cùng tháng, nhưng khi ngày làm việc rơi sang tháng khác thì giữ chấm ở ngày gõ (một khoản ngày 31/12, ngày nghỉ ngân hàng, vẫn chấm ngày 31 dù tiền đi ngày 4/1); ô ngày trong danh sách dưới lịch vẫn ghi ngày gõ. Chốt qua .planboard/mochi-decide (A6).
- **Quyết định:** `Finance.recurringCalendar(_:month:today:)` lấy các khoản của tháng trước, tháng này, tháng sau và chấm mỗi khoản vào ngày `paidOn` nếu ngày đó thuộc tháng đang xem. Dòng dưới lịch: ô ngày là ngày tiền đi, dòng phụ "moved from Sun 20" (kèm tháng nếu khác tháng). Danh sách (List) và các ô tổng giữ khoản ở tháng nó được gõ. `RecurringDue.calendarDay` bỏ.
- **Hệ quả:** tháng 12 không còn chấm ngày 31 cho khoản ngân hàng; tháng 1 có. Lương ngày 1 rơi vào Chủ nhật hiện ở thứ Sáu cuối tháng trước. Test: `LedgerTests.theRecurringCalendarDotsABillOnTheDayItsMoneyMoves`, `aSalaryPaidEarlyIsDottedInTheMonthItLands`.

### 54. Tên gọi: mỗi tên một chỗ, nhãn nói đúng việc nó làm
- **Ngày:** 2026-12-24
- **Bối cảnh:** "Your data" và "Data" là hai trang khác nhau; nhóm "Automatic" chứa Categories và Notifications; "Categories" là tên của hai màn; "Why you bought it" ở trang món đồ không đổi danh sách nào, ở Share và Track as a belonging lại chọn danh sách; ô số nợ thẻ có hai tên. Chốt qua .planboard/mochi-decide (D10, D12, A2).
- **Quyết định:** Settings: "Data" → "Start over", nhóm "Automatic" → "Capture and alerts", "Categories" → "Spending categories"; bên Belongings "Belonging categories". Trang món đồ: "Bought to resell?" (No / Yes); Track as a belonging và Share › Mochi: "Which list?" (To sell / To use). Hai form thẻ: "Last statement"; form thêm thẻ thêm dòng "No statement yet? Type what the card owes now."
- **Hệ quả:** không đổi dữ liệu; key lưu trữ giữ nguyên.

### 55. Màn trong của máy gập: trang tài khoản/thẻ, form món đồ, lịch, biểu đồ
- **Ngày:** 2026-12-25
- **Bối cảnh:** trên màn trong, trang một tài khoản / một thẻ trống nửa dưới, form món đồ là sheet hẹp hai cột chen chúc, lịch Recurring chỉ có chấm, biểu đồ cao cố định. Chốt qua .planboard/mochi-duo (D3, D4, D5, A2, A3).
- **Quyết định:** (D3) khi hai cột, trang tài khoản và trang thẻ có "Coming up" của riêng nó (`Finance.comingUp(of:)`: khoản vào/ra trong 45 ngày như dòng của Wallet, còn lại sau mỗi khoản, điểm thấp nhất, khoản cần chuyển; thẻ: các kỳ trả từ tài khoản trả và hoá đơn sẽ tính vào thẻ) và danh sách giao dịch lùi được từng tháng (`walletMonth(month:)`), thẻ lùi từng kỳ sao kê (`cardCharges(cyclesBack:)`; không có ngày chốt thì từng tháng), tới tháng sổ bắt đầu ghi giao dịch. (D4) thêm/sửa món đồ và Import belongings mở toàn màn khi regular (`formCover`). (D5) ô lịch ≥ 60 pt ghi số tiền ròng của ngày (`Finance.recurringNetByDay`). (A2) biểu đồ cao theo bề rộng từ 380 pt, tối đa 1,6 lần. (A3) Warranties tiêu đề lớn.
- **Lệch so với plan:** D3 chỉ khi hai cột — điện thoại và màn ngoài giữ trang như cũ (yêu cầu không đổi điện thoại). D4: form món đồ không có ảnh (Item không lưu ảnh), nên cột trái là tên, giá, mua ở đâu. D5 và A2 trên màn trong ít khi thấy: lịch và biểu đồ nằm trong nửa cột hẹp hơn ngưỡng; thấy rõ trên iPad.
- **Hệ quả:** Test: `AccountComingUpTests`, `LedgerTests.theRecurringPageListsEveryFixedItemOfTheMonth`.

> #56–#64 chốt cùng một lần qua .planboard/seller-pivot (hai vòng, 2026-12-25). Đặc tả: [design/seller-pivot.md](design/seller-pivot.md).

### 56. Mochi là app quản lý bán hàng
- **Ngày:** 2026-12-25
- **Bối cảnh:** app quá thiên về tài chính cá nhân; người dùng mua đồ rồi bán lại trên các chợ đồ cũ, Amazon, sàn thương mại điện tử và cần biết lãi lỗ, kho, tiền.
- **Quyết định:** bỏ hẳn budget, goals, đầu tư, giá vàng và crypto, tiền cho vay, chia bill, khỏi màn hình và khỏi mọi con số. Giữ tên Mochi.
- **Hệ quả:** `AppData` giữ nguyên mọi key nên file đọc vào ghi ra không mất gì; bill đã chia vẫn chỉ tính `myShare`. `WhoOwesMeIntent` giữ tên kiểu, không còn được mời dùng. App không hỏi giá vàng, crypto qua mạng nữa. Test: `RemovedFeaturesTests`.

### 57. Bốn tab và nút ⊕
- **Quyết định:** Home · Stock · Money · Reports. Hai việc chính là mua và bán nên có một nút nổi trên cả bốn tab: Buy, Sell, rồi Add an expense, Scan a receipt. Không có tab Orders: đơn bán là món trong kho đã bán, nằm ở Stock › Sold.
- **Hệ quả:** Budget và Goals mất tab; To confirm chuyển sang Money › Fixed costs. Belongings không còn là chữ trên màn hình: đồ để bán là Stock, đồ giữ dùng là Mine. Test: `RouterTests`.

### 58. Home mở bằng lãi tháng này
- **Quyết định:** lãi ròng của tháng và các dòng cộng thành nó; việc cần làm; thẻ sắp trừ; tiền đang có; kho. Điểm ghi bên cạnh, không cộng vào lãi.
- **Hệ quả:** setting "What Home counts" bỏ; tiền đang có luôn là tài khoản cộng số dư các sàn.

### 59. Mỗi lần mua một dòng
- **Bối cảnh:** hàng đồ cũ gần như luôn là 1 cái, giá và nơi mua mỗi lần một khác.
- **Quyết định:** app không tự gộp. `Item.quantity` chỉ cho nhiều cái mua cùng một lần, nằm trong More details. Bán k trong n cái thì tách dòng theo tỉ lệ, chung `lotID`; một giao dịch mua trả cho tất cả.
- **Hệ quả:** giá vốn = giá mua + `purchaseCosts`. Test: `SellerTests`.

### 60. Ghi nhanh, hoặc theo từng bước
- **Bối cảnh:** các sàn đã nhắc gửi hàng và báo ngày tiền về; bắt nhập lại là thừa. Có người vẫn muốn theo dõi.
- **Quyết định:** mặc định một form là xong, tiền vào ngay. Settings › Follow each order (`AppData.tracksOrders`) bật To ship → Shipped → Waiting for money → Done; khi đó tiền chỉ vào sổ ngày sàn trả, trước đó là `Finance.awaitingPayout`, có trong net worth, không có trong tiền mặt.
- **Hệ quả:** lãi tính theo ngày bán ở cả hai cách.

### 61. Lãi ròng trừ chi phí bán hàng
- **Quyết định:** bán − hàng − phí sàn − ship − chi phí bán hàng (`Finance.businessResult`). Một khoản chi là business, personal hoặc chưa nói (`Finance.isBusiness`: dấu của chính nó, rồi khoản cố định, rồi category). Chưa nói thì để ngoài, Reports ghi số khoản và số tiền kèm "Sort them". Phí rút là chi phí. Mua hàng không phải chi phí cho tới khi bán.
- **Hệ quả:** món lãi nhất, lỗ nhất xếp theo tiền, không tính điểm. Không làm giấy tờ thuế.

### 62. Trả hàng không phải là hoàn tác
- **Quyết định:** món quay về kho, lần bán giữ ở `Item.pastSales`, tiền hoàn là giao dịch âm ngày trả, ship chiều về là chi phí. Hoàn một phần làm giảm số bán được. Undo chỉ để sửa ghi nhầm.

### 63. Ảnh chụp đơn hàng đọc trên máy
- **Quyết định:** form Buy và Sell đọc một ảnh chụp trang đơn (`OrderParser`, `OrderFill`), điền các ô, người dùng bấm mới lưu. Không đăng nhập sàn, không API. Nhập file của sàn chờ có file thật.
- **Hệ quả:** bố cục trang trong test viết theo hiểu biết, chưa có ảnh thật.

### 64. Sổ cũ mở nguyên vẹn
- **Quyết định:** mọi trường mới là Optional; trước lần ghi đầu của bản này, app giữ một bản sao có giờ (`AppData.sellerBook`, `Store.openSellerBook`).
- **Hệ quả:** snapshot tháng cũ còn tính khoản vay và đầu tư, nên đường net worth có thể nhảy ở tháng chuyển với sổ từng có chúng.
