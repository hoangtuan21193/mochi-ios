# Mochi — design system (namespace `Organic`)

A neutral page, white cards with a thin border, ink text, one warm accent,
green for money arriving and profit, red for money owed and loss, blue for information. Light and
dark from the same tokens. Every screen is assembled from the components in
`Mochi/DesignSystem/`. A view file never draws its own chrome.

The namespace kept its old name when the look changed (2026-09), so no call
site had to change; only the values did.

Source of truth: `Mochi/DesignSystem/Tokens.swift` (values) and
`Mochi/DesignSystem/*.swift` (parts, one file per family: Containers, Buttons, Selection, Fields, DataDisplay, Layout). This document says how to use them.

## 1. Rules

1. **No raw numbers for type, colour, radius.** `.font(.system(size:))`,
   `Color(hex:)`, `cornerRadius: 14` do not appear outside `Tokens.swift`.
   Use `Organic.title`, `Organic.n600`, `Organic.rInner`.
2. **No hand-drawn chrome.** A capsule with a stroke is a `FormField`, a
   `DropdownPill` or a `SecondaryButton`. A tiny uppercase tag is a `Badge`. A
   1-pt line is a `Hairline`. Label-over-value is a `Metric`. If none fits,
   add a variant to the matching `DesignSystem/` family file with a name — never inline it.
3. **One primary action per screen or sheet.** `PrimaryButton` is the accent
   and full width; everything else is `SecondaryButton`, `AddPill`,
   a chip or a link.
4. **Add to a list is the round `+` in its `SectionHeader`, outside the card.** It
   turns into × while the inline form is open. Never inside a card, never a
   full-width "Add …". One exception: buying and selling are what the app is
   for, so the four tab roots carry a floating `+` (`.addButton()`) that opens
   Buy, Sell, Add an expense and Scan a receipt.
5. **Colour means something.**
   - Warm (`a*`): debt, urgency, destructive, "NEW". `a700` is the red an owed
     figure is printed in.
   - Green (`s*`): money in, a profit, settled, "cash covers it", positive.
   - Blue (`info*`): information: Listed, goods bought ("not an expense"), a
     place you have been.
   - Amber (`warn*`): a field the scan was not sure of; something to look at.
   - Neutral (`n*`): everything else. `n600` is the default secondary text.
   - The accent is spent only on the primary button, the floating `+`, the small
     confirm pills, a switch that is on, the active tab and link labels. **It never means "good"** — a green
     button read as "this is safe", which is why the primary is not green.
   - Charts take `Organic.chartColor(i)` (nine, differing in lightness as well
     as hue); a category keeps its `colorIndex` on every chart.
6. **Hierarchy through weight and size from the scale, not through extra
   sizes.** Seven sizes exist. If two texts need to differ, change weight or
   colour first.
7. **Lists of the user's own things are never a wall of chips.** Go through
   `ChipPicker`; it turns into a dropdown past four options on its own.
8. **Controls appear only where there is a choice.** A `Menu` with one option,
   a picker with one chip, a "Change" link with nothing to change to — remove
   it and state the outcome as text.
9. **Say what happens before it happens.** Forms end with a preview line
   ("¥30,000 goes onto card debt now · in 5 days") in `Organic.meta`.
10. **Proper nouns are not prose.** Every name field uses `FormField(_:text:)`
   which disables autocorrect.
11. **Light and dark.** Every token is `Color.dynamic(light, dark)`; the app
    follows the system. A colour written outside `Tokens.swift` is wrong in one
    of the two, which is the practical reason for rule 1.
12. **Money is typed through `MoneyField`.** It binds to the number, so a view
    never parses digits out of a string; the grouping, the symbol and the
    arithmetic come with it for free and look the same on every screen.
13. **Copy is `LocalizedStringKey`; the user's words are `String`.** A component
    parameter that carries the app's own words is typed `LocalizedStringKey`
    (or `String.LocalizationValue` where UIKit needs a resolved `String`, as in
    `MoneyField`), so the literal at the call site reaches
    `Localizable.xcstrings`. A parameter that carries a name the user typed —
    a wallet, a category, an owner, a formatted figure — stays `String` and is
    drawn with `Text(verbatim:)`, so it is never looked up as a key. Where one
    slot takes both (`Badge`, `SheetScaffold`, `Chip`, `DropdownPill`,
    `InlineMenu`) the component takes a `Text` or offers a `verbatim` init, and
    the caller says which it has. **A `String` holding copy never reaches the
    catalogue**: `Text(someString)` is the verbatim initialiser, so it renders
    in English and no build ever warns. A helper that returns a sentence
    returns `LocalizedStringKey`; one that joins pieces builds them with
    `String(localized:)` and joins after.
14. **A picker's options are identity, not words.** `ChipPicker.options` and
    `selection` are compared and written into the book, so they stay the stored
    English raw values; a picker whose options are the app's own words passes a
    `display:` closure that turns each one into a `Text`.

## 2. Tokens (`Organic`)

### Type scale

The system face throughout (it has every kana, kanji and Vietnamese tone mark);
figures use `monospacedDigit` so columns line up. The old display face was
Latin-1 only and has gone.

**Every token follows the phone's text size (Dynamic Type), with a cap**
(decision D3). The sizes below are at the default size ("Large"); each one
grows and shrinks like the text style beside it (`Organic.scaled`). The app
root, its window (a sheet reads the phone's own size again) and the share
sheet cap it at `Organic.maxTextSize` (accessibility 1):
past it a hero figure and a two-column row no longer fit a phone, so the
larger accessibility sizes draw as that one. `MoneyField` scales its UIKit
font for the same capped size (`Organic.UIType`); bar titles take the size
at launch. `DynamicTypeTests` holds that the default size draws exactly what
the fixed sizes did.

At an accessibility size a row lays out differently only where it would
otherwise break mid-word: `LeadMark` grows with the text up to a third
larger, its corner word stops growing at xLarge (it is a tag on a picture),
`ListRow` puts its figure under the name, `SegmentedTabs` slides sideways,
Buy stacks Price and Bought on, and Money › Fixed costs › To confirm puts Mark
paid under the row. Anything new is checked
at the cap: `xcrun simctl ui <udid> content_size accessibility-extra-large`,
then `large` again.

| Token | Size / weight | Scales like | Use |
|---|---|---|---|
| `hero` | 36 bold | largeTitle | The one number a screen is about (Profit in December, Net profit, Pay at most). At most one a screen. |
| `display(n)` | n bold | largeTitle | Big numbers on sheets (a transaction's amount, what a plan still owes). |
| `screenTitle` | 28 bold | title | Large navigation titles. |
| `title` | 15 semibold | headline | Card titles, section headers, sheet headings. |
| `statValue` | 20 semibold | title3 | The figure in a `Tile`, `Metric(large:)`; the figure heading a card under a hero (Home's cards to pay and Money you have). |
| `icon` | 20 regular | title3 | A glyph on its own: `HeaderLink`, the floating `+`, Buy and Sell in its menu. |
| `body` | 14 regular | body | Paragraphs, field text. |
| `row` | 14 medium | body | List row labels. |
| `rowValue` | 14 semibold | body | Row figures, **every button label**. |
| `value` / `valueStrong` | 13 regular / semibold | subheadline | Secondary figures, chip text. |
| `caption` / `captionStrong` | 12 regular / semibold | caption | Help text, sublines, link labels. |
| `meta` / `metaStrong` | 11 regular / semibold | caption2 | Labels over values, dates, preview lines. |
| `badge` | 10 bold | caption2 | Uppercase tags. |
| `glyph` | 10 semibold | caption2 | Chevrons and arrows inside controls. |
| `mono` | 12 monospaced | caption | Receipt text, sheet previews. |

### Colour

Roles: `bg` page, `n100` card, `surface` a block inside a card, `text` ink,
`accent` primary; `accentFill` is the accent under white text (the primary button, Scan), the same in both themes so white on it stays readable. Ramps `n100…n900`, `a100…a900`, `s100…s900` — light to dark
in light mode; in dark mode each resolves to its own value, not an inversion.
`info`/`infoSoft`/`infoInk`, `warn`/`warnSoft`/`warnInk` for the two tinted
strips. Fill with `*100`/`*Soft`, text with `*700`/`*Ink`.
`alertSoft`/`alertInk` for something that fails unless you act (a debit an account cannot pay).

### Radius

`rCard` 16 (cards) · `rInner` 14 (tiles, buttons, blocks) · `rSmall` 10 (fields, strips).
`buttonHeight` for every full-width button.

### Spacing (`Organic.Space`)

`xs` 4 · `s` 6 · `m` 8 (between controls) · `row` 10 (row vertical padding) ·
`l` 12 (between cards) · `card` 16 (card padding) · `gutter` 16 (screen edge).

## 3. Components

### Containers
- `Card { }` — white card with a hairline border (dark: raised grey). `Card(padding: .list)` for a card whose rows carry
  their own padding. `Card(fill: Organic.a100)` for a warning card,
  `Organic.s100` for a positive one.
- `InnerBlock { }` — a group inside a card (form block, nested list).
- `SheetScaffold(title:) { }` — every sheet. Close on the left, Done above the keyboard.
- `SheetScaffold(title:, isDirty:)` — a sheet that edits says whether its form holds a change
  (`FormBaseline`: `mark` the fields once filled in, `isDirty` them after). While it does,
  a swipe down no longer closes the sheet, and Close, the swipe and a `leading` or `trailing`
  way out (Retake) ask **Discard changes?** (Discard / Keep editing) first. A change typed back to what it was is
  no change; a field the app fills on its own (a place name, a rate) never counts. Save and
  Delete leave without asking.

### Headers — two card shapes, and only two
- **List section**: `SectionHeader(title:, subtitle:, isOpen:, onAdd:)` *outside*
  the card, then the optional inline add form as its own `Card`, then
  `Card(padding: .list)` holding `RowButton` rows. Accounts, cards, plans,
  point wallets, fixed costs, owners, places you sell, a category's details all
  look like this. The + lives in the `SectionHeader` and nowhere else. `title`
  is left out where the page already carries the list's name (Settings › Places
  you sell).
- **Form card**: `Card { CardHeader(title:, subtitle:); controls… }` for
  prose, settings and numbered questions (Backups, Postage, Target profit, Buy
  advice's three cards). No +.

### Buttons
- `PrimaryButton(title:, icon:)` — one per screen. Under `.disabled(…)` it draws grey (`n300` fill, `n500` text) instead of accent: give it `.disabled(!canSave)` wherever the action cannot run, with the line above saying what is missing — never a tap that silently returns, and never an `.opacity` on top.
- `SecondaryButton(title:, icon:, style: .quiet | .warm | .outlined, height:)` (`height: Organic.buttonHeight` beside a `PrimaryButton`; disabled it prints grey by itself, never an `.opacity` on top; outlined is border only, no fill) —
  quiet in a card (Mark as listed, Put it in Stock); warm for ending something
  (I've cancelled it); outlined when it sits on the page (Move money, Edit account).
- `DeleteButton(title:)` — destructive, always after a confirm alert.
- `FloatingAddButton`, put on a screen with `.addButton()` (`Features/Add/AddMenu.swift`) — the 56 pt accent `+` at the foot of a tab's root, at the trailing edge, VoiceOver "Buy or sell". The modifier goes on the root inside its `NavigationStack`, so a pushed page does not have it, and never on a sheet; it leaves room under the content, so the last row is never behind it, and steps aside while the keyboard is up. `.addButton(.list(width))` stands it at the end of a `ListDetail`'s list while a row is open beside it (on the page it covered figures and buttons); `.hidden` while a row is open as a page of its own.
- `AddMenu` — what the `+` opens, a short sheet: two big ways in side by side (Buy, Sell), then two quiet rows (Add an expense, Scan a receipt). It closes before what was picked opens.
- `AddButton` / `AddPill` — the + of a `SectionHeader` and the confirm inside an inline form. `AddPill`, `MiniButton(.accent)` and any white-on-accent fill use `Organic.accentFill`, never `Organic.accent`: the paler dark-mode accent under white is 2.5:1.
- **Touch targets are 44 pt (`Organic.minTap`) even when the drawing is smaller.** `Chip` (34 drawn), `MiniButton` (~25 drawn, `Space.tapSlop`) and the `PeriodStepper`/`MonthStepper` chevrons (32 drawn) pad their hit area with `contentShape` and take the padding back, so layout is unchanged.
- `MiniButton(title:, style: .accent | .quiet)` — a small pill inside a row or form: `.accent` when it books or saves something (Mark paid, Received), `.quiet` otherwise (Withdraw, Business / Personal, + Add detail).
- `ReadScreenshotButton(selling:, note:, fill:)` (`Features/Capture/`) — the strip at the top of Buy and Sell: a `Banner` that picks a picture of the order page, reads it on the phone and fills the form around it, with a `HelpText` under it saying what to check. It never saves.
- `RemoveButton` — round × for a row in a form: a 28pt circle in a 44pt tap area. Pass `label` with what it removes ("Remove the photo"); VoiceOver reads it instead of the symbol's "Close".
- `ExternalLinkButton(title:, url:)` — a site opened in Safari, an outlined
  pill with the leave-the-app arrow (Buy advice's sold-price searches).
- `HideFiguresButton(hidden:)` — a bare eye after a figure's caption label that swaps the figures for dots (Home's "Money you have", where tapping the figure does the same). It covers every amount on Home, the profit, the verdicts and the move included: one readable figure defeats it. Remembered on the phone, not in the book.
- `OwnChromeItem { IconButton… }` — the toolbar item for anything that draws
  its own circle or pill (`IconButton`, `IconMenu`, `AddButton`,
  `DropdownPill`). iOS 26 wraps bar items in one shared glass capsule; this
  keeps each button on its own, as the canvas draws them. A plain
  `ToolbarItem` / `ToolbarItemGroup` is for text buttons only (Close, Edit).
- `IconButton(symbol:, label:, filled:)` — a toolbar circle; `label` is what VoiceOver reads ("Import a statement"), required so no icon is read as its symbol's name.
- `IconMenu(symbol:, label:) { items }` — `IconButton`'s circle opening a menu, for the few things a screen keeps in reach but out of the way (Stock's Import, Categories, Warranties and Buy advice; a sale's Buyer returned it).
- `HeaderLink(symbol:, label:) { destination }` — a 44 pt circle beside a screen's own title (Home's gear to Settings), pushing a screen; larger than `IconButton` because it stands beside a 28 pt title, not in a toolbar.
- `LinkLabel("Change")` — the label of a `Menu` offering a correction.
  `LinkLabel("Cancel", chevron: false)` for a link that just does the thing;
  the chevron promises a menu.

### Selection
- `Chip(label:, selected:, tint:)` — the pill. Only for fixed, short sets the
  user knows by heart: Bill / Income, Skip them / Import anyway. It carries the `.isSelected`
  trait when selected, so every picker built on it is read as "Selected" by
  VoiceOver; a hand-made pill would lose that.
- `ChipPicker(label:, options:, selection:, accentOptions:, onPick:)` — the
  single-select for every data-driven list (accounts, cards, channels, owners,
  categories). Draws chips up to `ChipPicker.chipLimit` (4) options and a
  `DropdownPill` beyond that. Callers never choose the form; the count does,
  so the whole app switches at the same point. `accentOptions` marks a
  "create new" entry (no picker has one now).
- `ChoiceOrText(label:, options:, selection:, accentOptions:, onPick:)` — a
  `ChipPicker` for a choice where the book may hold only one option (Move
  money's To, Sell's Sold on and Paid into). With one option it states it as
  a `FieldLabel` and the name ("To  SMBC") and picks it, rule 8; with none it
  draws nothing. Never a single chip that cannot be un-chosen.
- `PaidFromPicker(options:, selection:)` — the account a card's statements or
  a plan's debits leave, where none is a real answer (nothing to confirm on
  the due day). Chips with several accounts; with one, a switch naming it
  ("Paid from SMBC"), since a lone chip cannot be un-chosen and picking it
  unasked would start the schedule. With none it draws nothing.
- `ToggleRow(title:, detail:, isOn:, enabled:)` — a switch with what it covers
  under its name ("Stock and sales · Book 9 · file 644"), one per row in a
  `Card(padding: .list)` with a `Hairline` between: parts to take or leave
  (Export book, Import book), or a single choice that needs its line (Follow
  each order, Keep it for myself). `enabled: false` greys it and `detail` says why.
- `BusinessSwitch(business:)` (`Features/Accounts/RecurringSection.swift`) — the
  `ToggleRow` that makes a fixed cost a business cost. Left alone it stays not
  said, so Reports asks rather than taking an untouched switch for an answer.
- `ToggleChip(label:, tint:)` — a two-state chip that is always "selected"
  (Cash / Point in an import, Still running / Marked paid off).
- `DropdownPill(value:) { menu items }` — for lists too long for chips; a small down chevron after the value, as everywhere a menu opens. Opening it puts the keyboard away. `compact: true` beside chips or a stepper (Stock's sort, Reports' Month / Year).
- `DropdownRow(label:, value:) { }` — Settings row with a pill on the right (Language, Currency).
- `InlineMenu(label:, value:) { }` — "Item  Not linked ⌄" inside a form.
- `SegmentedTabs(options:, selection:, label:)` (chosen segment in `Organic.raised`, lighter than its track in light and dark) — the parts of one
  screen (Money: Accounts / Transactions / Cards / Fixed costs; Reports: Profit /
  Expenses). Exactly one always shows, so tabs, not chips. Segments are as wide
  as each other while every word fits that way; else each takes its own word's
  width and the rest is shared out, so "Transactions" is not cut to give "Cards"
  room. Where even that does not fit (a large text size, a longer language) the
  row slides sideways, the chosen one kept in sight; a word never breaks. The
  switch stays in the same place on every part: what stands over it is the same.
- `SegmentedTabs(…, compact: true)` — the small one beside a card's title (Where it went | Categories Shops Places) or over a list (Fixed costs: List / Calendar), as wide as its words.
- `SegmentedTabs(…, detail:)` — a figure under each tab's name. No screen uses it now.
- `PeriodStepper(title:, back:, forward:)` — `MonthStepper` for any period (a pay period, a year, a card's statement); `forward` nil greys ▶, `back` nil greys ◀ (an account's page before the book kept transactions).
- `IconSegments(options:, selection:, symbol:, label:)` — a choice of *how to draw* the same figures (ring · columns, and flow under All): symbols, the chosen one on a quiet square. A choice of data is `SegmentedTabs`.
- `MonthStepper(month:, allowsFuture:)` — ◀ September 2026 ▶, never past this
  month unless `allowsFuture` (Fixed costs looks ahead). The window for
  Transactions and Fixed costs; `spread: true` puts the arrows at the edges
  (Fixed costs). Reports steps with `PeriodStepper`.
- `CalendarMonth(month:, marks:, labels:, selected:)` — a month grid, Monday
  first, a coloured dot per thing on a day, a short figure under it, today
  ringed, one day selectable. Fixed costs' calendar; name the dots with a
  `ChartLegend`. `net:` (with `short:`) says each day's in less out ("−¥12K")
  in place of the figure where a cell is `Organic.calendarAmountsFrom` (60 pt)
  or wider, or `calendarAmountsFromRegular` (48 pt) at regular width (a split
  screen's column) — never on a phone; a figure too long for its cell falls back.
- `FilterChips(options:, selection:, label:)` — a sideways-scrolling row of
  filters (Transactions: All · To review · Not marked · No category · Purchases;
  Stock: In stock · Sold · Mine, then All · Not listed · Listed · Over 90 days
  under it; Expenses: Business · Personal · All). Unlike
  `ChipPicker` the options are the app's own and fixed, so the count never
  turns it into a menu.

### Fields
- `FormField("Placeholder", text:, numeric:, decimal:, label:, capitalises:)` — the capsule field
  for text and for plain counts (due day, months, a percentage). `capitalises: false` for a
  product's name ("iPhone 15", not "IPhone 15"); shops and people keep the capital.
  `FormField { any view }` to wrap a custom control.
- `MoneyField("Placeholder", value: $int, unit:, prominent:, alignment:, style:)` —
  `style: .hero` is the figure a screen is about, typed in place (a scanned
  total): `hero` size, no capsule, a small pencil beside it so it reads as
  editable. The default `.field` —
  **every amount**. `MoneyField("Paid", value: $double, unit:, fractionDigits:)`
  is the same field for a figure paid in another currency: the keypad gains
  the locale's decimal mark and keeps at most `fractionDigits` after it
  (`Currency.fractionDigits("USD")` is 2; yen and đồng stay whole). Groups digits as they are typed, shows the symbol inside
  the capsule, and evaluates `+ − × ÷` live ("12,000×3−1,500  = ¥34,500").
  While it has focus a rounded panel of five keys, `+ − × ÷ =`, floats a
  little above the number pad (`OperatorKeyRow`, a UIKit `inputAccessoryView`;
  the field is therefore a `UITextField`, `MoneyKeypadField`). It is drawn in
  the keyboard's own greys and key shape from `Organic.Keypad`, whose colours
  are dynamic and resolve against the keyboard's light or dark trait, so it
  reads as one more row of keys. `=` settles the sum and puts the keyboard
  away; `SheetScaffold` hides its Done for the duration (via
  `MoneyFieldFocusKey`) so there is never a second row. Over a phone's
  number pad in a wide window (a foldable's inner screen) the panel is held
  to `Keypad.rowMaxWidth` (500 pt, the pad's own width), centred over the
  pad, and gains a sixth key, `keyboard.chevron.compact.down` ("Hide
  keyboard"), which does what `=` does. An iPad's full keyboard keeps the
  row across its width, as before.
  Binds to `Int` (0 = blank) or `Int?` (nil = blank, 0 = zero). `unit` is
  `.book` (default; the currency comes from `\.bookCurrency`, which the app sets
  from the book and the share extension from its snapshot), `.currency(…)` for a receipt in another currency, `.suffix("pt")` for points,
  `.none` for a bare number. A `TextField` with `.numberPad` for money is a bug.
- `SearchField("Search by name", text:, autofocus:)` — the one search field: a
  magnifier, the query, a × to clear. A `FormField` capsule like every other
  field, with autocorrect and capitalisation off, because what gets typed into
  it is "200mm f2.8". The matching itself is `Finance.matches(_:search:)`,
  never a `contains` in a view.
- `SearchDock("Search by name", text:, note:, onCancel:)` — that field docked
  at the bottom through `.safeAreaInset(edge: .bottom)`, riding up with the
  keyboard, with an optional `note` under it and Cancel beside it. A screen
  only gives up room for searching while something is being looked for: the
  way in is a magnifier `IconButton` in the toolbar, `filled:` while a query
  is in force so the shortened list has something to explain it, and Cancel
  clears the query as well as closing the dock. Transactions has one. Stock
  is the exception: a `SearchField` sits over its list all the time, above the
  chips, because looking a thing up is half of what that tab is opened for, and
  it searches in stock, sold and mine at once. Sell has one over the stock it
  picks from.
- `MenuField(value:) { menu items }` — a menu in a field's capsule: the value,
  cut at the end when long, and the small down chevron every menu shows. For a
  choice that sits in a row of fields (Buy advice's Buy at and Sell on). With
  `label:` it takes a line of its own, named inside like a filled `FormField`
  (Buy's Paid with: every account in a `Section` per owner, `AccountMenuItems`,
  then Instalments and New credit card…, whose `NewCardForm` opens under it;
  Sell's Paid into, the same without the cards). The whole capsule answers the
  tap. Opening the menu puts the keyboard away: laid out over it, its last rows
  could not be reached. A bare `Menu` in a `FormField` reads as a text field.
- `MonthPicker(label:, year:, month:)` — a month and its year, as a menu of
  years each holding its twelve. For a figure printed as a month ("2025/03"):
  a text field would take "2025/13", a `DatePicker` would ask for a day. Wrap
  it in `FormField { }` to sit in a row of capsules.
- `LineRow(label:, value:, tone:, onDark:, total:)` — one line of a breakdown,
  label left, figure right, no box: a stack of them reads as a sum (sales −
  goods − fees and postage − business expenses = the profit over them). `tone` colours the figure only. `total` for
  the line the others add up to. Not for a list of things — that is a row
  with a `Hairline`.
- `SuggestionBox { rows }` — what the book already knows, right under a field while it is typed in (names sold before); rows are buttons that fill the field.
- `DateRow("Date sold", selection: $date, components: .date, latest: nil)` — a date in a form: the name as a `FieldLabel` on the left, lined up with a dropdown `ChipPicker`'s "Category", and the compact system picker on the right (labels hidden). Never a hand-built `Text` + `DatePicker("")`, never `DatePicker("When")` with its own label. `latest` caps the range (a sale is not dated tomorrow). Inside a two-column field group a date sits under a `FieldLabel` in a `FormField { }` like its neighbours (Buy's Price and Bought on).
- `FieldLabel("Owner")` (12 pt regular, `n600`) above a field or group; `HelpText("…", tone: .quiet | .warning | .positive)` below.
- **A filled field keeps its name.** `FormField(_:text:)`, `MoneyField` and `NumberField` draw the placeholder's words small (`Organic.meta`, `n600`) at the top of the capsule once there is a value — the words before an example in brackets or a dash ("Paid on day (26)" → "Paid on day"; `floatingLabel(fromPlaceholder:)`), or `label:` when given. A placeholder that is only an example ("0") floats nothing. Where a `FieldLabel` already names the field from outside, `.floatingLabelHidden()` on the group keeps it from saying the word twice. `FormField(label:, filled:) { custom }` for a wrapped control.
- `NumberField("Paid on day (26)", value: $int?, count: 2)` — a whole number (days, payments, business days); `NumberField("Last 4 digits", digits: $string, count: 4)` keeps the digits as text, leading zero and all. Digits only (full-width ones too), at most `count`; a view never does `Int(text.filter(\.isNumber))`.
- A day of the month is typed in a `NumberField` and read with `dayOfMonth(_:)` (nil outside 1–31): the form says so in a `.warning` `HelpText` and disables Save, never clamps. It is written back with `ordinal(_:)` ("the 22nd"; the bare number in Japanese and Vietnamese, whose lines carry 日 / ngày), never `"\(day)th"`.

### Rows
- `.swipeAction("Looks right", symbol:, enabled:) { }` — the one action a row in a card can be
  swiped right for, when it is all the row could need (To review taking a guess as it stands;
  in Stock the next step of that row: Listed, then Sell, or a followed sale's next step).
  The row slides over a soft strip naming the action (`n200`, `s200` once past
  `SwipeAction.reach`); short of it, nothing happens. VoiceOver lists it as the row's action.
  Rows sit in cards in a `ScrollView`, so `swipeActions` (a `List`'s) does not reach them.

### Wide screens (iPad, foldable inner screen)
A screen has two columns where its measured width allows them (decision #41 as amended 2026-12-25): regular width and the page's content at least `Organic.twoColumnsFrom` (680 pt) wide, a list beside its row from `Organic.listDetailFrom` (720 pt). Below that — compact, or a foldable's inner screen held upright — it is one column, the phone's layout. Split by size class and measured width, never by device model.
- `AdaptiveColumns { leading } trailing: { trailing }` — two columns at regular width where its own width reaches `Organic.twoColumnsFrom`, one otherwise (leading, then trailing — so the phone's order is the two columns read top to bottom). `leadingWidth:` fixes the first column's width (nil is half): Money gives it its list's width on every part, so its two tiles and its switch do not move from one part to the next. `TwoColumnsByWidth { wide } narrow: { narrow }` is the same rule for a screen whose narrow form is not just its columns stacked; only `AdaptiveColumns` uses it now. Where a parent measured the width (`\.paneWidth`: a `ListDetail` column, a sheet with `.measuresPaneWidth()`) the width alone decides — two columns from 720 pt in a `ListDetail` column and from 600 pt in a measured sheet (`\.twoColumnsFrom`; a page-size sheet on a foldable's inner screen is about 650 pt), whatever size class the sheet reports — and elsewhere the size class gates and stands in only before the first measure. A part that belongs in a different column once the screen splits is written in both places with `.onlyWhen(twoColumns: false)` (where the phone reads it) and `.onlyWhen(twoColumns: true)` (where it evens the columns out), reading `\.inTwoColumns`: Buy's button goes under the purchase with More details open beside it, Expenses' list beside its chart with the six months under the chart. The phone's order never changes.
- `ListDetail { list } detail: { detail }` — a list on the left (42% of the width; under 1000 pt up to 58% while the detail keeps 380 pt, never under half; 360–540 pt; the detail keeps 720 pt wherever a 460 pt list left it that — `ListDetail.listWidth(for:)`) and the row it opened on the right, each scrolling on its own, as in Mail: Stock, Money › Transactions, Settings. Rows open with `.openInDetail(isOpen)` (the open row tinted `n200`); before one is picked the right column holds the tab's overview, never a line asking for a pick (Transactions: `MonthSpendingOverview`, the month on screen in brief, which opens Reports › Expenses; Stock: its totals and Buy advice; Settings: its first page). A form or page shown there gets `\.closePane` — `SheetScaffold` publishes `PaneDirtyKey` (its `isDirty`), which the list reads with `.onPreferenceChange` to ask "Discard changes?" before another row replaces an edited form; `SheetScaffold` then draws its title, Close and trailing button on a row pinned above the form (a `safeAreaInset`, so scrolling never takes Close away) instead of a navigation bar, and a form that ends itself (Save, Delete) calls it instead of `dismiss`. A thing's page does the same with Close · name · Edit. Only where `ListDetail.splits(sizeClass, width:)`: regular width measuring `Organic.listDetailFrom` (720 pt) or more — a foldable's inner screen upright is under it and gets the phone's one column, a row pushing its page (a transaction, a form with its Close, is laid over the list instead). A screen keeps one selection (`open`) for the column, the push and the phone's sheet, so folding, unfolding or turning keeps what was open.
  - No bar at regular width, as on Home: its items stood in the system's strip at the far edge of a foldable's inner screen, away from the list they act on, and its large title followed the detail's scroll view. Such a screen sets `.listDetailTitle(active)` (hides the bar and keeps the status bar clear) and draws `ListDetailHeading("Stock") { buttons }` — `screenTitle`, gutter-inset, the screen's `IconButton`s at its end — as the first row of the list's scroll view. Stock does so while it splits; Money and Reports at any regular width, on every part. The row is 44 pt tall with or without buttons, so the title and the switch under it stay in place from one part to the next. The same buttons stay `OwnChromeItem`s in the toolbar at compact width only.
  - A page pushed at regular width (Card, Account, Net worth, Buy advice, Sort spends, Settings) sets `.pageHeader(Text(…)) { buttons }` beside its `navigationTitle` and toolbar: a row pinned above the page — `IconButton` back chevron, `screenTitle`, the page's own buttons — in place of the bar. On a phone and inside a pane the bar stays.
  - A page in the right column whose screen keeps its own name over both columns (Settings) uses `.pageTitle("…")` in place of `navigationTitle`: it names the bar when the page is pushed on a phone and nothing inside a pane, where the row above keeps the screen's name. The column draws `PaneTitle(title:)` (`title`, centred, pinned with `safeAreaInset`) above the page.
  - Every sheet raised from inside a pane wraps its content in `.outsidePane()`, which clears `\.closePane` and `\.paneWidth`: a sheet inherits its presenter's environment, and without it a form took the pane's chrome and its Close shut the column under it. `wideSheet()` and `shortSheet()` already do it.
- `SectionHeader(title:, detail:)` — a formatted subtitle (dates, figures) shown as written; for a line under a title that is not copy. No screen uses `detail:` now.
- `.readableWidth(_:)` — a single-column form at regular width, or in a measured pane wider than the cap: at most 680 pt, centred. `SheetScaffold` measures its own sheet and caps the form the same way, so a page-size sheet that reports compact (a foldable's inner screen) does not run its fields edge to edge. Short forms in a sheet stay one column (Apple's form sheet). `SheetScaffold(maxWidth:)` widens it for a form with a picture beside its fields.
- `.shortSheet()` — a one-screen editor (an account, a point wallet, an owner, a place you sell, Move money, Buyer returned it, Give some money back) opens half height on a phone (`presentationDetents([.medium, .large])`) and pulls up to full height. Forms longer than a screen stay full height.
- `.formSheet(wide:)` — a one-column sheet that starts short and can grow past a screen (Import a statement: a file, then its rows). With `wide` (the presenter's size class is regular) it opens half height and pulls up to full, so a foldable's inner screen — whose sheets ignore `presentationSizing(.form)` — does not open it full height around one card. The phone's sheet is unchanged; an iPad's form sheet ignores it.
- `.wideSheet()` — a sheet whose content is two columns on an iPad and a foldable's inner screen (a thing's page opened from a transaction; what `formCover` draws at compact width): page size from iOS 18. Put `.measuresPaneWidth()` on its scroll view so `AdaptiveColumns` knows the sheet's width; it turns two columns from 600 pt.
- `.formCover(item:)` / `.formCover(isPresented:)` — a long two-column form (Buy, Sell, Edit item, Import): the whole screen where the presenter is regular width, a `wideSheet` where it is compact (a phone, a foldable's outer screen). The page-size sheet on a foldable's inner screen sideways left a third of the screen dimmed behind it; no sheet size asks for more. The form keeps its Close, and stays as it opened until it closes: folding the screen never swaps it for an empty one.
- iPad (iOS 18+): the four tabs sit in a bar along the top, with the sidebar one tap away (`.sidebarAdaptable`). Narrow screens (≤ 360 pt, a foldable's outer screen) use the phone layout; long lines wrap, they are never cut.

### Data display
- `Metric(label:, value:, valueColor:, labelColor:, large:, display:, boxed:)` — the
  only label-over-value. `large` for a card's main figures (Home's Stock: Cost,
  Would bring). `display:` (a `display` size, for the one figure a form is about)
  and `boxed` (a row of tiles inside a card) have no screen now. A boxed
  metric stretches to the tallest in its row and holds its value along the
  bottom, so a label that wraps to two lines in Vietnamese and one in English
  does not leave a row of tiles at different heights.
- `SectionTotal(label:, value:, note:, tint:, hairline:)` — the closing line of
  a list card, under a hairline: what the rows above add up to (a card's
  charges, Reports' By channel). A list whose `SectionHeader` or `ListHeading`
  already says the sum has none. `note` carries a second, quieter figure on the
  left where a section adds up two ways at once; no screen needs it now.
- `AnswerDock(label:, value:, note:, valueColor:)` — the one figure a form is
  filled in for, pinned along the bottom with `.safeAreaInset(edge: .bottom)`
  (`n100` strip, hairline on top, like `SearchDock`): label and a quieter note
  on the left, the figure in `statValue` on the right. Only where the inputs
  push their answer out of sight on a phone — Buy advice's "Pay at most",
  shown once a guess is typed (decision D1); the full working stays in its
  card, and the dock steps aside while that card is on screen. At regular width the answer is the column beside the inputs and the
  dock is left off.
- `Badge("Sold", tone: .accent | .sage | .neutral)` — a tag drawn in capitals; the key stays in sentence case and `.textCase(.uppercase)` shouts it after translation.
- `Hairline()` — row separator. Rows use `.overlay(alignment: .top) { if !first { Hairline() } }`.
- `EmptyNote("No cards yet…")` — placeholder inside an empty card.
- `RowButton(first:, padded: false, action:) { ListRow(…) }` — `padded: false` when the label is a `ListRow`, which pads itself.
- `RowButton(first:, action:) { row content }` — tappable list row with its hairline.
- `.copyOnLongPress(name)` — long press to put the user's own text on the
  clipboard, with a tap-back and a "Copied" badge that fades. On a row in
  Stock: the thing's name is what gets pasted into
  a listing, and retyping "SIGMA 200mm f2.8 APO" is how it comes out wrong. It
  is a high-priority gesture, so the row's tap still opens the item and a long
  press does not do both.
- `ProfitColumns(months:)` — a year of results from a zero line, one column a
  month: a gain in `chartGain`, a loss below in `a700`; month initials underneath, the
  figures in Month by month below (Reports › Profit). A `points` part would be
  drawn on top in `chartGainPoints`; net profit holds no points, so Reports passes 0.
- `ShareLine(name:, amount:, percent:, color:, fraction:)` — one share under a chart: dot, name, amount, percent and a bar against the largest; Expenses' list and Transactions' month in brief.
- `ShareRing(shares:, total:)` · `ShareColumns(shares:, short:)` · `FlowChart(sources:, targets:)` — one list of `ChartShare`s drawn three ways on Reports › Expenses; columns carry a short figure (`Store.short`, "85k") and the symbol or initials, never names — the list under the chart has those. `FlowChart` follows income to where it went, so it is offered only under All, and is never a balance over time (decision #3).
- `AsideStrip(lines:)` — figures beside a total and not in it, on the info tint in `infoInk` (Expenses' "Bought for stock · not in the total").
- `MonthBars(bars:, selected:, short:, onPick:)` — six months side by side, the one on screen in full colour, a tap picks one.
- `ChartFrame(base:) { height in … }` · `.chartHeight(_:)` — a chart's height grows with the width it is drawn at (`Organic.chartHeight`): its phone height up to `Organic.chartBaseWidth` (380 pt, wider than any phone's card), then in step with the width, at most `Organic.chartGrowthCap` (1.6×). `ShareRing`, `ShareColumns`, `FlowChart`, `MonthBars`, `ProfitColumns` and Net worth's line use it; a new chart does too, never a fixed height. A line over months goes through `monthRuns(_:)`, so it stops at a month with no reading instead of drawing across it (Net worth).
- `ChartLegend(.init("Cash", .line, Organic.s700), …)` — the key to a chart:
  a swatch and a word per mark (`.line` a series, `.dashed` a threshold, `.dot`
  a single reading, `.bar` a bar chart's colour). Any chart that hides its axes
  carries one; without it the chart is a shape nobody can name.

- `Tile(label:, value:, sub:, valueColor:, subColor:)` in a `TileGrid { }` —
  the figures at the top of Stock, Money, Fixed costs, Expenses and Net worth.
  Two a row, same height. `TileGrid(spread: true)` puts four in one row at
  regular width, for tiles that span the whole screen (Expenses). A figure
  with no label to compare against is a `ListRow`, not a tile.
- `LeadMark(glyph: .dated("TUE", 27))` — a calendar leaf for things that happen on a day (Fixed costs); "TODAY" on today, grey once gone by.
- `LeadMark(glyph: .symbol("cart") | .initials("SM"), tint:, ink:, size:, round:, corner:)` — `round` for a step of an order (a followed sale's four steps); `corner` a word on a small pill across the bottom edge saying which list a thing is on, drawn only while Stock is searched (In stock blue, Mine grey, Sold green; passed in sentence case, drawn in capitals by `.textCase(.uppercase)`), so a search across all three reads;
  the square at the start of a row. Tint says the kind (category colour,
  `infoSoft` for goods bought, `warnSoft` for a row to review).
- `ListRow(title:, sub:, value:, valueSub:, valueColor:, valueSubColor:, mark:, chevron:, strong:)` — `valueSubColor: Organic.warn` when the line under the figure asks for something ("To confirm"); `strong` sets the title semibold (a total line, a way in);
  every list row: things in stock, transactions, accounts, fixed costs,
  settings links. `title` is the user's words (`String`) and wraps to a
  second line before it is cut — two lenses differ at the end of their names.
  `sub` takes three lines (`subLines:`; nil where its end is the point, as in
  which card a withdrawal is for); its own line break separates two phrases,
  and VoiceOver reads it as a comma. At an accessibility text size the figure
  goes under the name, `title` takes three lines and `sub` as many as it needs:
  beside a figure the name was left one letter wide.
- `Verdict("Every account can pay its cards", positive:)` — a mark and a
  sentence in the colour of what it means. Never a pill: a pill looks tappable.
- `NumberedStep(number:, title:, detail:)` — one step of a setup done outside
  Mochi (Settings › Automatic capture: the Shortcuts automations), a number in
  a dark circle, the step, and a quieter line on how. All steps in one `Card`,
  hairline between them. Only where the order matters and the work happens in
  another app.
- `ProgressBar(fraction:, tint:)` — how much of a whole: months paid on an
  instalment plan, and the bar inside `ShareLine`. Past 1 it is full.
- `Banner("4 to review", action: "Review", symbol:, tone: .info | .warn | .positive | .accent, detail:)` (`.accent` is the alert tint, `alertSoft`/`alertInk`: something fails unless you act) — `detail` adds a smaller second line and sets the sentence bold (Home's "Move ¥66,000 from SMBC to MUFG" over its deadline)
  — one tinted strip, the whole strip is the button.
- `UnsaidBanner(unsaid:) { open }` (`Features/Reports/SortSpendsView.swift`) — the
  `.warn` `Banner` Reports shows on Profit and Expenses while some spends are
  neither business nor personal: how many, how much, Sort them. At none it draws nothing.
- `ListHeading(title:, trailing:)` — the name over a list card and a figure
  (or a hint) on the right. Replaces `SectionHeader` where there is no inline +.

### Camera (always dark: `Organic.Camera`)
The receipt camera sits over a live picture, so it keeps its own dark
palette whatever the phone is set to. Nothing else uses these.
- `CameraRoundButton(symbol:, label:, on:)` — close and flash over the picture.
- `CameraPill("Read on your device · nothing uploaded", symbol:)` — a fact, not a button.
- `ViewfinderCorners()` — stroke it in `Camera.frame`; the lines read are
  outlined in the same colour, so the eye links "found" to the paper.
- `FoundChip(label:, value:)` — a tick, what it is, what it says, in the tray.
- `LineOutline(corners:)` — the outline round a line read, through its four
  corners, so a slanted receipt is outlined on its slant.
- `ShutterButton(enabled:)` — the one control that keeps the photo.
- `CameraTrayLabel(title:, symbol:)` — "Photos", "Type instead"; a label so a
  `PhotosPicker` can wear it.

### Layout
- `FlowRow(spacing:)` — wrapping chips.

## 4. Screen anatomy

Four tabs, each a screen: **Home** (this month's profit and what it is made
of, To do, the cards to pay, Money you have, Stock) · **Stock** (In stock, Sold
and, when there are any, Mine; a thing opens its page; Buy advice) · **Money**
(two tiles over Accounts, Transactions, Cards and Fixed costs, with To confirm
first in Fixed costs; Net worth is a row at the foot of Accounts) · **Reports**
(Profit of a month or a year, and Expenses). Settings opens from Home's gear
and is configuration only.

The `+` is not a tab: it floats over the four roots (`.addButton()`) and opens
Buy, Sell, Add an expense and Scan a receipt over the screen the user is on.
Scanning also opens from Transactions, the Scan widget, Control Center, the
Action button and Siri.

```
NavigationStack
  ScrollView
    VStack(spacing: Organic.Space.l)        // 12 between cards
      [SegmentedTabs]                       // the screen's parts; Money's tiles stand over it
      [MonthStepper or PeriodStepper / FilterChips]
      [hero card or TileGrid]               // at most one Organic.hero
      ListHeading + Card(padding: .list) { ListRow… }
      Card { Text(title).font(Organic.title); HelpText; rows… }
    .padding(.horizontal, Organic.Space.gutter)
  .background(Organic.bg)
  .addButton()                              // a tab's root only
```

A pushed screen does not open its own `NavigationStack`; it rides the tab's.
Content ends above the tab bar (the scroll view's safe area does it — no
fixed bottom padding), and above the floating `+` on a tab's root.

Inline add form = `Card { Text(title).font(Organic.title); VStack(spacing: .m) {
FormField…; ChipPicker…; Text(preview).font(Organic.meta); HStack { Spacer(); AddPill } } }`.
Two fields side by side only when both fit at the narrowest phone; otherwise
stack them — a field that runs off the card is the bug the canvas caught.

A sheet = `SheetScaffold(title:, leading:) { summary Card; action Card(s); SecondaryButton("Edit …")
→ edit Card ending in PrimaryButton("Save") + DeleteButton }`.

## 5. Adding a component

1. Does an existing one fit with a parameter? Add the parameter.
2. Otherwise add the struct to the matching `DesignSystem/` family file, with a
   doc comment saying where it is used and why it exists.
3. Update section 3 of this file.
4. Replace the inline version everywhere it already appears — a component that
   exists in two places is not a component.
