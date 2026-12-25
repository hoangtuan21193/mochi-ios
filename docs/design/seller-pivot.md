# Mochi for people who sell

> 2026-12-25 · size L · settled with the owner on a planboard in two rounds
> (`.planboard/seller-pivot/`). Decisions #56–#64 in `docs/decisions.md`.

## Problem

Mochi opened as a personal finance app with selling on its third shelf. The
people it is for buy things and sell them on — フリマ apps, Amazon, eBay — and
ask: did I make money this month, what is still in stock, whose card paid for
it, and is there cash for the next card debit.

## What it is now

| | |
|---|---|
| **Tabs** | Home · Stock · Money · Reports, and a ⊕ over every tab: **Buy** and **Sell** |
| **Home** | This month's profit and how it is made up; To do; Cards to pay; money you have |
| **Stock** | In stock (unlisted / listed) · Sold. Things kept to use sit under Mine, shown only when there are any |
| **Money** | Accounts · Transactions · Cards and plans · Fixed costs (with To confirm) |
| **Reports** | Net profit of a month or year, by channel, best and worst trades, business expenses, all spending |
| **Gone** | Budget, goals, investments, gold and coins, money lent, bill splitting. Out of the app and every figure; what was typed stays in the file |

## Rules

1. **One purchase, one row.** The app never merges rows. `Item.quantity` (nil = 1)
   is for several bought at once and lives under More details. Every figure on a
   row is for the whole row. Selling k of n splits the row in proportion; the
   parts share `lotID`, one purchase transaction pays for them all.
2. **Cost is what it took to get it here**: `Finance.cost = buyPrice + purchaseCosts`.
3. **Quick by default.** Sold is one form and done, money lands at once.
   Settings › Follow each order (`AppData.tracksOrders`) turns on To ship →
   Shipped → Waiting for money → Done. Then the money is booked the day it is
   paid; until then it is `Finance.awaitingPayout`, in net worth, not in cash.
   Profit counts on the day it sold either way. Sales from before are Done.
4. **Net profit** (`Finance.businessResult`) = sales − goods − marketplace fees −
   postage − business expenses. A spend is business, personal or not said
   (`Finance.isBusiness`: its own mark, then its fixed cost's, then its
   category's). Not-said spends stay out and Reports says how many and how much.
   Withdrawal fees are business. A purchase of stock is never an expense: it is
   a cost when it sells.
5. **Points** are shown beside net profit, never inside it.
6. **A return is not an undo.** The thing goes back to stock, the sale is kept in
   `Item.pastSales`, the refund is a negative income on its day, postage back is
   a business expense. A partial refund lowers what the sale made.
7. **Things kept to use** (`Item.keep`) are personal: never in stock, never in profit.
8. **A screenshot of an order is read on the phone** (`OrderParser`), fills the
   Sell form, and is saved only by the user. No marketplace is signed in to.
9. **Old books open untouched.** Every field is optional. A timed copy is kept
   before the first save by this version.

## Stored fields

`Item`: quantity, purchaseCosts, place, listedOn, lotID, pastSales ·
`SaleRecord`: tracked, shippedOn, completedOn, paidOn, payInto, incomeID, refund,
refundID, returnedOn · `Transaction.business` · `Recurring.business` ·
`SpendingCategory.business` · `AppData`: tracksOrders, sellerBook. All optional.

## Not now

Tax papers, marketplace file import (waits for real sample files), signing in to
marketplaces, listing from the app, SKU.

## Screens

English source strings. "Stock", "Buy", "Sell", "Money", "Reports" are the words;
"belonging" is gone from the screen. A thing kept to use is "Mine".
Every figure is a `Store` property over `Finance`. design.md's rules hold
(tokens, one primary action, one hero figure, 44 pt, two columns from 680 pt,
list + page from 720 pt).

**Shell.** `Router.Tab`: home 0, stock 1, money 2, reports 3. Four tabs, and
`AddButton`, a round 56 pt accent-filled ⊕ floating above the tab bar at the
trailing edge of the four tab roots (not on pushed pages, not over sheets, not
while a search field has the keyboard); content gets bottom room so the last row
is never under it. It opens a small sheet: two big buttons **Buy** ("Something you
bought to sell") and **Sell** ("Something from your stock"), then two quiet rows,
**Add an expense** and **Scan a receipt**. `Router.add` holds what is open:
`.menu, .buy, .sell(itemID?)`. On a wide screen the same button and sheet.

**Home.** Header (date, Home, gear). Left column: 1 *Profit in December*: hero =
`businessThisMonth.profit` signed and coloured, then the lines Sales, Goods,
Fees and postage, Refunds (only when any), Business expenses; "+N pt in points"
as a note; compared with last month; opens Reports. Says "Nothing sold yet this
month" rather than a row of zeros. 2 *To do* (`sellerToDo`): only non-zero rows,
each opens its filtered list: N to ship, N to confirm, N to review, N not listed
yet, N over 90 days in stock; all done = one line. Right column: 3 *Cards to pay*
as today (verdict per account, move suggestion). 4 *Money you have*: bank and
cash, marketplace balances, and Waiting to be paid when any; the hide-amounts eye
stays and covers every amount. 5 *Stock*: units, cost, would bring. A fresh book
shows Start here: add an account or card, add a place you sell, buy or import.

**Stock** (`InventoryView` → `StockView`). Search; chips *In stock N · Sold ·
Mine* (Mine only when there are any); under In stock small chips *All · Not listed
· Listed · Over 90 days*; under Sold, only while `tracksOrders`, *All · To ship ·
Shipped · Waiting for money*, plus the period and sort menus. Summary line: units,
cost, would bring (Sold: sales, profit). Row: name (×N when N > 1), "Bought 3 Dec ·
Yahoo!フリマ" and "Rakuten Card · Linh", cost and a badge (Not listed / Listed /
To ship…); sold rows show price and profit. Swipe: in stock → Sell, Listed; followed
sale → next step. Menu: Import, Categories, Buy advice.

**Item page.** Status first: in stock, *Sell* is the primary button (opens the
Sell form) with Listed / Not listed beside it; days in stock; what it cost
(price, costs to get it, card and whose, points), expected profit. Sold: price, fee,
postage, refund, arrived, profit; for a followed sale the four steps with dates and
one button for the next; More: Buyer returned it, Give some money back, Undo the
sale. Earlier returned sales listed. Then details, place, photo, plan.

**Buy** (`ItemEditorView`). One screen without scrolling on a phone: What it is ·
Price + Bought on · Bought from · Paid with (card and whose — built). Then *More
details* collapsed with a summary of what is in it: quantity (stepper, 1; "The price is
for all 3"), postage and other costs, points, category, selling price expected, sell
on, place, photo/receipt, link, condition, accessories, details, warranty, "Keep it
for myself". Outcome line, then **Add to stock**. New things are to sell.
Editing opens with More details open. "Read a screenshot" at the top fills it.

**Sell** (`Features/Sell/SellView`). Which item (search over stock; preset when
opened from an item) · how many when more than one · Where (channel chips) · Price ·
Fee (filled from the channel, editable, "Mercari 10%") + Postage · Paid into · Date.
Result card: profit, with the sum it comes from. Outcome line. **Sold**. "Read a
screenshot" picks an order picture, `OrderParser` fills the fields and proposes the
item from stock by name; nothing is saved without the button. A loss is allowed.

**Money** (`WalletView` → `MoneyView`). Head: money you have and what the cards take
next. Segments: *Accounts* (bank, cash, marketplaces with withdraw, points; Waiting to
be paid) · *Transactions* (the list as today, plus each spend's Business / Personal
mark; To review asks for it) · *Cards and plans* · *Fixed costs* (Recurring: To
confirm first, then the month; each cost can be Business). Net worth stays one row at
the foot of Accounts.

**Reports** (from `ProfitView` + `SpendingSection`). Segments *Profit · Expenses*.
Profit: month / year stepper; net profit hero; the lines, each adding up; "N spends,
¥X, not marked business or personal → Sort them"; twelve columns of the year; By
channel; best and worst trades. Expenses: the Spending screen with *Business ·
Personal · All*, business first.

**Settings.** Selling first: Places you sell (fee %, fixed fee, search link), Follow
each order (off), Default postage, Withdrawal fee, Target profit. Then Accounts and
people, Automatic capture, Rules, Notifications, Your data, App.

**Notifications, check-in, Ask Mochi, widgets, Siri.** About selling and card cover:
stock over 90 days, orders to ship (when followed), cards short. New widget *Profit this
month*. Widget kinds and intent type names stay; Who owes me is no longer offered.

## What leaves

Budget, Goals, Investments, gold and coin prices (no more price requests), People,
loans, Split a bill, the "What Home counts" setting. `AppData` keeps every key, so a file
round-trips. Forecast, net worth, notices and widgets stop reading them. A
transaction already split keeps counting only your share.
