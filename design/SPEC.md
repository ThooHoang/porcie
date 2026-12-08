# Porcie v1: screen spec for SwiftUI

Target: iOS 26, iPhone (393 × 852 pt reference). UI language is Slovak (sk), spec language is English.
Visual reference: `porcie-mockup.html` / `porcie-mockup.png` in this folder (screens 1–9).
Rule: only stock SwiftUI views and modifiers, system font (SF Pro) with Dynamic Type text styles, SF Symbols, light and dark mode. No custom components except the undo banner (§6.3).

---

## 0. Navigation (decision)

```
WindowGroup
└─ NavigationStack(path:)                      // root = Prehľad
   ├─ PrehladView                              // screen 1–3
   │   ├─ .toolbar: "Dózy" (push) · "+" (sheet NoveJedloView)
   │   └─ navigationDestination(for: Dish.self) → DetailView   // screen 6
   │        └─ .sheet PrepocitatView (medium/large detents)     // screen 7
   └─ navigationDestination(for: Route.dozy) → DozyView        // screen 8
        └─ .sheet NovaDozaView                                 // screen 9
NoveJedloView (.sheet, large) can also present NovaDozaView (nested sheet).
```

**Why one stack, no TabView:** the NFC tag opens the app maybe 2–3× a day, and Prehľad is the only screen that matters then. Dózy is a setup screen (about once a month), so a tab bar would take 83 pt of the daily screen for a rare destination. Two toolbar buttons keep it a one-screen app.

**NFC / Shortcuts:** the shortcut runs "Open App". On `scenePhase == .active` after more than 5 minutes in the background, reset `path = []` and dismiss sheets, so the tag always lands on Prehľad. Optional later: an `OpenIntent` App Intent called "Ukázať porcie".

---

## 1. Data model (SwiftData)

| Model | Fields |
|---|---|
| `Container` (Dóza) | `id`, `name: String`, `tareGrams: Int`, `photo: Data?` (`@Attribute(.externalStorage)`, JPEG, max 1024 px), `createdAt` |
| `Dish` (Jedlo) | `id`, `name`, `containerName: String`, `tareGrams: Int` (**snapshot**, so later edits to the container don't change old dishes), `container: Container?` (for the photo), `grossGrams: Int` (weight with container, as entered), `portionsTotal: Int`, `portionsLeft: Int`, `gramsPerPortionExact: Double`, `cookedDate: Date` (start of day), `shelfLifeDays: Int`, `archivedAt: Date?`, `events: [DishEvent]` |
| `DishEvent` | `id`, `date`, `kind: .cooked / .ate / .recalculated / .archived`, `grams: Int?` (portion size at that moment), `oldGrams: Int?` |

Active dishes = `archivedAt == nil`.

---

## 2. Calculation and rounding rules

- **Grams per portion** = `(gross − tare) / portions`. Store it as a `Double`. **Display rounded to a whole gram, half up** (`(x).rounded(.toNearestOrAwayFromZero)`). Never show decimals.
- **Recalc** = `(currentGross − tare) / portionsLeft`, rounded the same way. It replaces `gramsPerPortionExact`. It doesn't change `grossGrams` (that stays as the cooking record).
- All weights are integers in grams. Input uses a `.numberPad` keyboard, so there are no decimals.
- Number formatting uses the `sk_SK` locale: thousands separator = no-break space (`1 340`), minus sign `−` (U+2212), division sign `÷`, and a space before `g` (`230 g`).
- Live formula string (only when all inputs are valid):
  `(\(gross) g − \(tare) g dóza) ÷ \(portions) = \(result) g / porcia`
  → `(1 340 g − 420 g dóza) ÷ 4 = 230 g / porcia`

## 3. Freshness / urgency rules

- `eatBy = cookedDate (start of day) + shelfLifeDays` calendar days. `eatBy` is the **last day it's OK to eat**. Example: cooked Sat 5 Dec + 5 → Thu 10 Dec.
- `daysLeft = calendar days from today to eatBy` (`Calendar.dateComponents([.day], from: startOfToday, to: eatBy)`).

| daysLeft | State | Home text | Style |
|---|---|---|---|
| ≥ 7 | ok | `zjesť do 18. 12.` | `.primary`, no icon |
| 2…6 | ok | `zjesť do štvrtka` (weekday, genitive) | `.primary`, no icon |
| 1 | ok | `zjesť zajtra` | `.primary`, no icon (deliberately neutral) |
| 0 | **dnes** | `zjesť dnes` | `Color("Today")`, semibold, SF Symbol `clock.fill` |
| < 0 | **po dátume** | `po dátume 1 deň` / `2 dni` / `5 dní` | `Color("Expired")`, semibold, SF Symbol `exclamationmark.circle.fill` |

- Weekday genitive after "do": pondelka, utorka, stredy, štvrtka, piatku, soboty, nedele.
- Sort order on Prehľad: `eatBy` ascending, then `cookedDate` ascending. The most urgent dish is always on top.
- Expired dishes are **never auto-hidden**. Adam decides (Hotovo or Vymazať).
- Accessibility: the state is always icon + words, never color alone. VoiceOver reads the full sentence, e.g. "Kuracie prsia, 180 gramov na porciu, ostávajú 2 porcie, zjesť dnes".

---

## 4. Screen 1–3 · Prehľad (root)

```swift
List {
  ForEach(activeDishes) { dish in
    Section {
      NavigationLink(value: dish) { DishRow(dish) }        // thumb + texts
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
          Button("Zjedol som", systemImage: "fork.knife") { eat(dish) }.tint(.accentColor)
        }
        .contextMenu { eat · Prepočítať · Hotovo, zjedené }
      Button("Zjedol som porciu", systemImage: "fork.knife") { eat(dish) }
        .fontWeight(.semibold)
    }
  }
}
.listStyle(.insetGrouped)
.navigationTitle("Porcie")            // large title
.toolbar {
  ToolbarItem(placement: .topBarTrailing) { NavigationLink(value: Route.dozy) { Label("Dózy", systemImage: "takeoutbag.and.cup.and.straw") }.labelStyle(.titleAndIcon) }
  ToolbarSpacer(.fixed)
  ToolbarItem(placement: .topBarTrailing) { Button("Pridať jedlo", systemImage: "plus") { showAdd = true }.buttonStyle(.glassProminent) }
}
.overlay { if activeDishes.isEmpty { ContentUnavailableView { … } actions: { Button("Pridať jedlo") }.buttonStyle(.borderedProminent) } }
```

**DishRow** (HStack, alignment `.top`, spacing 14):
- Thumbnail 64 × 64 pt, `RoundedRectangle(cornerRadius: 12)` clip, container photo. Fallback: SF Symbol `takeoutbag.and.cup.and.straw` on `.fill.tertiary`.
- VStack(alignment: .leading):
  - name: `.headline`, up to 2 lines
  - grams: `Text("\(g) g")` in `.largeTitle.bold()` + `.monospacedDigit()`, followed by `Text("/ porcia")` in `.body` `.secondary`. This is the **dominant element**.
  - meta: `ostávajú 3 porcie · zjesť do štvrtka` in `.subheadline` (urgency styling per §3). At accessibility sizes this wraps to 2 lines. Use one concatenated `Text` so it wraps naturally.

**Eat action (both entry points):** decrements `portionsLeft`, logs an `.ate` event with the current rounded grams, plays `.sensoryFeedback(.success)`, and shows the undo banner (§6.3). When `portionsLeft` reaches 0, the dish is archived automatically and the banner says `Posledná porcia zjedená` with `Späť`.

**Empty state (screen 3):** `ContentUnavailableView` with `frying.pan` (or `fork.knife`), title `Nič uvarené`, description and a `Pridať jedlo` button.

---

## 5. Screens 4–5 · Nové jedlo (sheet)

`.sheet(isPresented:)` with `.presentationDetents([.large])`, `NavigationStack { Form { … } }`, `.navigationTitle("Nové jedlo")`, `.navigationBarTitleDisplayMode(.inline)`.
Toolbar: `.cancellationAction` → `Button("Zrušiť", systemImage: "xmark")`; `.confirmationAction` → `Button("Uložiť", systemImage: "checkmark")`, `.disabled(!isValid)`. Discard confirmation only if any field is dirty (`.interactiveDismissDisabled(isDirty)` + confirmationDialog `Zahodiť jedlo?`).

| # | Section header | Control | Default | Validation |
|---|---|---|---|---|
| 1 | `Názov` | `TextField("Napr. cestoviny s kuracím", text:)`, `.submitLabel(.next)` | empty, **auto-focused** | trimmed 1–40 chars |
| 1b | (same section, 2nd row) | `ScrollView(.horizontal)` of recent names as `Button` with `.buttonStyle(.bordered)` + `.buttonBorderShape(.capsule)`, `.controlSize(.small)`; the selected one is `.borderedProminent` | up to 6 distinct names from the last 60 days (active + archived), newest first | tapping sets the name **and preselects the container used last time with that name** |
| 2 | `Dóza` | `LazyVGrid(columns: 3 × .flexible(), spacing: 12)` of tiles: photo (4:3, radius 14), name (`.footnote.weight(.semibold)`, 1 line), tare (`.caption` `.secondary`). Selected = 3 pt accent stroke + `checkmark.circle.fill` badge. The last tile is `Nová dóza` (`plus`) → nested sheet screen 9; the new container is auto-selected on save | none (or from the name chip) | required |
| 3 | `Váženie` | `LabeledContent("Váha s dózou") { TextField("0", value:, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing); Text("g") }` | empty | integer 1–20 000 **and > tare**. Error: `Váha je menšia ako dóza (180 g). Váž jedlo aj s dózou.` |
| 3b | | `LabeledContent("Počet porcií") { TextField("napr. 4", value:) .numberPad }` | **empty, no default (on purpose)** | integer 1–20. Error: `Zadaj aspoň 1 porciu.` |
| 3c | | Result row: `Text("230 g")` `.largeTitle.bold()` tinted accent + `/ porcia`; formula line `.subheadline` `.secondary` `.monospacedDigit()`; `.contentTransition(.numericText())` | `– g / porcia` + `Doplň váhu a počet porcií.` | — |
| 4 | `Trvanlivosť` | `DatePicker("Uvarené", selection:, in: today−14…today, displayedComponents: .date)` (compact) | today (shown as `dnes`) | ≤ today |
| 4b | | `Stepper("Vydrží \(n) dní", value:, in: 1…14)` | **5** | 1–14 |
| 4c | footer | `Zjesť do nedele 13. 12.` (live) | | |

- Errors show inline in the section footer in `Color("Expired")`, with an `exclamationmark.circle.fill` in the field. Show them only after the field loses focus or the user taps Save. Never use alerts.
- Keyboard: a toolbar `ToolbarItemGroup(placement: .keyboard)` with `Ďalej` (moves focus weight → portions) and `Hotovo` (dismiss).
- Section order = tap order. The 15-second path is chip → tile → weight → portions → ✓.

## 6. Screen 6 · Detail jedla

`List(.insetGrouped)`, `.navigationTitle(dish.name)`, `.navigationBarTitleDisplayMode(.inline)`.
Toolbar `.topBarTrailing`: `Menu("Viac", systemImage: "ellipsis") { Button("Vymazať jedlo", role: .destructive) }` with a confirmation dialog `Vymazať „Cestoviny bolognese“? Záznam zmizne aj z histórie.`

1. **Hero section** (single row, `.listRowInsets` 16/20):
   - `Jedna porcia` (`.subheadline.weight(.medium)`, `.secondary`)
   - `230` + ` g`: `.system(size: 64, weight: .bold)` scaled with `@ScaledMetric`, `.monospacedDigit()`, `.contentTransition(.numericText())`
   - `Grid` of 2 columns: `OSTÁVAJÚ` / `2 porcie` / `pôvodne 4`, and `ZJESŤ DO` / `štvrtka` / `10. 12. · ešte 2 dni` (urgency color applies to the value; expired = `po dátume` / `od 11. 12.`)
   - `Button("Zjedol som porciu", systemImage: "fork.knife")` `.buttonStyle(.borderedProminent)` `.controlSize(.large)` full width
2. **Actions section:** `Button("Prepočítať podľa váhy", systemImage: "scalemass")` → screen 7; `Button("Hotovo, zjedené", systemImage: "checkmark.circle")`. If `portionsLeft > 0`, confirm with `confirmationDialog`: title `Presunúť do hotových?`, message `Ostávajú ešte 2 porcie.`, button `Hotovo, zjedené`.
3. **História** (newest first; each row = colored SF Symbol tile + title + date subtitle + trailing value):
   - `.ate` → `Zjedená porcia` · `dnes 12:40` · `230 g`
   - `.recalculated` → `Prepočítané` · `ut 8. 12. · 18:02` · `230 → 220 g`
   - `.cooked` → `Uvarené · Veľká sklenená` · `so 5. 12. · 1 340 g s dózou` · `4 ×`
   - Swipe to delete on an `.ate` row = undo that portion (`portionsLeft += 1`).

### 6.3 Undo banner (the only custom view)
Shown after every "Zjedol som" on Prehľad or Detail. `.safeAreaInset(edge: .bottom)` → HStack in a capsule with `.glassEffect()`: `checkmark.circle` · `Porcia zapísaná · ostávajú 2` · `Button("Späť", systemImage: "arrow.uturn.backward")`. It auto-hides after 6 s. Post `AccessibilityNotification.Announcement("Porcia zapísaná, ostávajú 2")`. Undo reverts the count, deletes the event and un-archives if needed. Why not a confirmation alert: eating is frequent and cheap to reverse, so the app commits instantly and offers undo.

## 7. Screen 7 · Prepočítať (sheet)

`.sheet` with `.presentationDetents([.medium, .large])`, `NavigationStack { Form }`, title `Prepočítať`, toolbar ✕ / ✓ (same as §5).

| Row | Control | Default | Validation |
|---|---|---|---|
| `Váha teraz s dózou` | numberPad `TextField` + `g`, auto-focused | empty | integer > tare, ≤ 20 000 |
| `Dóza` | `LabeledContent` read-only: `Veľká sklenená · 420 g` | snapshot | — |
| `Ostávajú porcie` | `Stepper` showing the number | `portionsLeft` | 1–`portionsTotal` |
| Result | `220 g / porcia`, trailing `predtým 230 g`, formula `(860 g − 420 g dóza) ÷ 2 = 220 g / porcia` | | |
| Footer | `Odváž dózu so zvyškom jedla, s vekom ako pri prvom vážení.` | | |

Save → updates `gramsPerPortionExact` and `portionsLeft`, logs `.recalculated`.

## 8. Screen 8 · Dózy

`ScrollView { LazyVGrid(columns: 2 × .flexible(), spacing: 14) }`, `.navigationTitle("Dózy")` (large). Each card: photo (height 120, `.scaledToFill`, clipped), name `.headline`, tare `.subheadline` `.secondary`, and if it's currently holding an active dish, that dish's name in `.footnote.weight(.semibold)` accent. Card background `.background(.background.secondary, in: .rect(cornerRadius: 22))`.
Toolbar `plus` → screen 9. `.contextMenu` per card: `Upraviť`, `Vymazať` (destructive). Delete is disabled while the container holds an active dish, with a footnote: `Dóza sa práve používa.` Footer text below the grid.
Empty state: `ContentUnavailableView("Žiadne dózy", systemImage: "takeoutbag.and.cup.and.straw", description: "Odfoť a odváž svoje dózy, aby si ich pri varení len ťukol.")`.

## 9. Screen 9 · Nová dóza / Upraviť dózu (sheet)

`Form`, title `Nová dóza` (edit: `Upraviť dózu`), toolbar ✕ / ✓.
1. Photo section: preview 160 × 120 (placeholder SF Symbol), then HStack: `Button("Odfotiť", systemImage: "camera")` (shown only if `UIImagePickerController.isSourceTypeAvailable(.camera)`; presents the camera via `UIViewControllerRepresentable`, the only UIKit bridge) and `PhotosPicker("Z fotiek", selection:, matching: .images)`. Footer: `Odfoť dózu zhora, nech ju spoznáš aj v chladničke.` Photo is optional.
2. `Názov`: `TextField("Napr. veľká sklenená")`, 1–30 chars, required.
3. `Váha prázdnej dózy`: numberPad + `g`, integer 1–5 000, required. Error: `Zadaj váhu v gramoch (1–5 000 g).` Footer: `Váž s vekom, ak ho necháš na dóze aj pri vážení jedla.`

---

## 10. Colors, type, accessibility

| Asset | Light | Dark | Use | Contrast |
|---|---|---|---|---|
| `AccentColor` | #1E7B34 | #30D158 | buttons, actions, result | 5.3:1 on white (4.8:1 on #F2F2F7) / 8.4:1 on #1C1C1E |
| `OnAccent` | #FFFFFF | #000000 | label on prominent buttons (`.foregroundStyle`) | 5.3:1 / 10.4:1 |
| `Today` | #C05600 | #FF9F0A | "zjesť dnes" | 4.6:1 / 8.3:1 |
| `Expired` | #D70015 | #FF453A | "po dátume", errors | 5.4:1 / 5.0:1 |
| `SecondaryText` | #6C6C70 | #AEAEB2 | meta lines, units, footers | 5.2:1 (4.7:1 on #F2F2F7) / 7.7:1 |

- Everything else is system colors (`systemGroupedBackground` etc.). `SecondaryText` exists because the system `.secondary` (#8A8A8E effective) is only ~3.4:1 on white, below WCAG AA for body text.
- Contrast values were calculated with the WCAG 2.x formula (script) against white, #F2F2F7 and #1C1C1E. Re-check them in Xcode Accessibility Inspector.
- Text styles only (`.largeTitle`, `.headline`, `.body`, `.subheadline`, `.footnote`, `.caption`). Big numbers use `@ScaledMetric`. Test at AX3: rows must wrap, not truncate grams.
- Hit targets ≥ 44 pt. The "Zjedol som porciu" rows are full-width list rows.
- VoiceOver: each DishRow is one element (`.accessibilityElement(children: .combine)`) with a custom action `Zjedol som porciu`. Container tiles: `accessibilityLabel("Veľká sklenená, 420 gramov")` plus the `.isSelected` trait.
- Reduce Motion: `.numericText()` transitions fall back to a crossfade automatically.

## 11. Slovak strings (String Catalog `Localizable.xcstrings`, with plural variants)

**Prehľad**
- `Porcie` (title) · `Dózy` · `Pridať jedlo`
- `%d g` · `/ porcia`
- Plural `ostáva(jú) %d porcia/porcie/porcií`: one = `ostáva 1 porcia`, few (2–4) = `ostávajú %d porcie`, many/other (5+) = `ostáva %d porcií`
- `zjesť dnes` · `zjesť zajtra` · `zjesť do %@` (weekday genitive: pondelka, utorka, stredy, štvrtka, piatku, soboty, nedele) · `zjesť do %@` (date `d. M.`, e.g. `18. 12.`)
- Plural `po dátume %d deň/dni/dní`: one = `1 deň`, few = `%d dni`, other = `%d dní`
- `Zjedol som porciu` · swipe `Zjedol som`
- Empty: `Nič uvarené` · `Keď navaríš, odváž jedlo aj s dózou a pridaj ho sem. Porcie ti spočítam.` · `Pridať jedlo`

**Undo banner**
- `Porcia zapísaná · ostávajú %d` (plural as above, verb agrees) · `Posledná porcia zjedená` · `Späť`

**Nové jedlo**
- `Nové jedlo` · `Zrušiť` · `Uložiť` · `Zahodiť jedlo?` · `Zahodiť` · `Pokračovať v úpravách`
- `Názov` · `Napr. cestoviny s kuracím`
- `Dóza` · `Nová dóza`
- `Váženie` · `Váha s dózou` · `Počet porcií` · `napr. 4` · `g`
- `%d g / porcia` · `(%1$@ g − %2$@ g dóza) ÷ %3$d = %4$@ g / porcia` · `Doplň váhu a počet porcií.`
- `Trvanlivosť` · `Uvarené` · `dnes` · plural `Vydrží %d deň/dni/dní` · `Zjesť do %@` (e.g. `Zjesť do nedele 13. 12.`)
- Errors: `Zadaj názov jedla.` · `Vyber dózu.` · `Váha je menšia ako dóza (%d g). Váž jedlo aj s dózou.` · `Zadaj aspoň 1 porciu.` · `Najviac 20 porcií.`
- Keyboard: `Ďalej` · `Hotovo`

**Detail**
- `Jedna porcia` · `Ostávajú` · `pôvodne %d` (avoids the z/zo preposition problem) · `Zjesť do` · `ešte %d deň/dni/dní` · `dnes` · `po dátume` · `od %@`
- `Zjedol som porciu` · `Prepočítať podľa váhy` · `Hotovo, zjedené`
- `Presunúť do hotových?` · `Ostávajú ešte %d porcie.`
- `História` · `Zjedená porcia` · `Prepočítané` · `Uvarené · %@` · `%@ g s dózou` · `%d ×` · `%d → %d g`
- `Viac` · `Vymazať jedlo` · `Vymazať „%@“? Záznam zmizne aj z histórie.` · `Vymazať`

**Prepočítať**
- `Prepočítať` · `Váha teraz s dózou` · `Dóza` · `Ostávajú porcie` · `predtým %d g` · `Odváž dózu so zvyškom jedla, s vekom ako pri prvom vážení.`

**Dózy**
- `Dózy` · `Pridať dózu` · `Upraviť` · `Vymazať` · `Dóza sa práve používa.`
- `Váha prázdnej dózy sa pri pridaní jedla odpočíta. Podrž dózu pre úpravu alebo vymazanie.`
- `Žiadne dózy` · `Odfoť a odváž svoje dózy, aby si ich pri varení len ťukol.`
- `Nová dóza` · `Upraviť dózu` · `Odfotiť` · `Z fotiek` · `Odfoť dózu zhora, nech ju spoznáš aj v chladničke.` · `Názov` · `Napr. veľká sklenená` · `Váha prázdnej dózy` · `Váž s vekom, ak ho necháš na dóze aj pri vážení jedla.` · `Zadaj váhu v gramoch (1–5 000 g).` · `Zadaj názov dózy.`

Dates: `Date.FormatStyle` with locale `sk_SK`. Short weekday in history (`ut 8. 12.`), relative `dnes` / `včera` for the last 2 days, and time `HH:mm`.

---

## 12. Open questions for Adam

1. **Shelf-life counting.** Proposed: the cook day is day 0, so cooked Saturday + 5 days → OK through Thursday. Is that how you think about it? And should the default (5) stay global, or should the app remember the last shelf life per dish name (e.g. chicken 3, pasta 5)?
2. **Home row action.** The proposal shows a visible "Zjedol som porciu" row under every dish (one tap right after the NFC scan, with undo against mis-taps). Do you want that, or a cleaner list with swipe and detail only? Also: green accent (proposed, food/"done" feel) vs the iOS default blue?
3. **Editing a saved dish.** v1 only has Prepočítať and Vymazať. If you mistype the weight or portions when saving, is "delete and add again" acceptable for v1, or do you want an "Upraviť" form (same as Nové jedlo) in the ⋯ menu?
