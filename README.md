# Porcie

A small personal iPhone app for meal prep. Weigh the cooked food **in its container**, enter the number of portions, and Porcie remembers how many grams one portion is, how many portions are left and until when to eat them. One NFC sticker in the kitchen opens the app through a Shortcuts automation.

- SwiftUI + SwiftData, iOS 17.0+ (built and tested with Xcode 26.6), iPhone only, Slovak UI.
- Data stays on the device: no account, no iCloud, no server, no push, no extensions, no widgets, no App Groups.
- Design and screen spec: [`design/SPEC.md`](design/SPEC.md) (+ mockup). Deviations are listed below.

## Project layout

```text
Porcie/                 SwiftUI app (views, SwiftData models, assets)
  App/                  @main, root NavigationStack, router + undo banner state
  Model/                SwiftData models, DishActions (all writes)
  Views/                Prehľad, Detail + Prepočítať, Nové/Upraviť jedlo, Dózy + Nová dóza
PorcieCore/             UI-free Swift package: portion math, freshness, Slovak plurals/texts,
                        dish state machine (eat / undo / recalc / edit / archive), validation
  Tests/                XCTest unit tests
project.yml             XcodeGen spec (the .xcodeproj is generated, not committed)
scripts/build_ipa.sh    unsigned archive → Porcie.ipa
scripts/source_tool.py  validate / update the SideStore source (apps.json)
apps.json               SideStore / AltStore source
.github/workflows/      ci.yml (tests + IPA artifact), release.yml (tag v* → Release + apps.json)
```

## Build and test (macOS with Xcode 26.6)

```bash
brew install xcodegen
swift test --package-path PorcieCore      # unit tests
xcodegen generate && open Porcie.xcodeproj
scripts/build_ipa.sh                      # unsigned Porcie.ipa
```

There is no Mac in the loop: GitHub Actions (`macos-26` runner, Xcode 26.6 pinned) runs the tests on macOS and on an iOS simulator, builds the app and uploads an unsigned `Porcie.ipa` artifact for every PR.

## Releasing

Push a tag like `v1.0.0`. `release.yml` builds the IPA with that version, creates a GitHub Release with `Porcie.ipa` and adds the version to `apps.json` on `main`, so SideStore sees the update. Until the first release, `apps.json` has no versions yet.

Rerunning a release can repair the feed without changing the existing `Porcie.ipa` at its download URL. The workflow uploads only if the release is missing that asset. It then downloads the published IPA and uses its actual build number and size, plus the release's publication date, to update the feed. A GitHub API error stops publication rather than being treated as a missing release or asset. To publish different bytes, use a new version tag.

Before enabling releases, configure a GitHub tag ruleset for `v*` that restricts tag creation, updates and deletion to trusted maintainers. A tag controls the workflow version, so only tag reviewed commits from `main`. The publishing job needs permission to create the release, upload a missing asset, and push the feed commit to `main`. If `main` requires PRs, submit the generated `apps.json` update via a PR instead of bypassing protection.

## Rules that are not obvious

- **Shelf life:** the cook day is day 1. `eat by = cooked day + (days − 1)`, default 5 days, stepper 1–10. The last value is remembered per dish name (e.g. rice → 2).
- **Grams per portion** = `(weight with container − container) ÷ portions`, stored exact, shown rounded to whole grams (half up).
- **Portions left** is always derived: `total − eaten`, or after a re-weigh (Prepočítať) `re-weigh portions − eaten since`; never below 0, never above total.
- **Edit (Upraviť):** changes name, container, weight, portions, cooked date and shelf life. Without a re-weigh the portion size is recomputed from the edited entry. With a re-weigh, the latest re-weigh portion size is kept (the form says so). Eaten portions are kept; if they now cover all portions, the dish moves to "hotové".
- **Undo** gives the portion back if it was eaten after the latest re-weigh; deleting an older "eaten" row only fixes the history.

## Deviations from the design spec

- Toolbar on Prehľad: the iOS 26-only `ToolbarSpacer` is not used (iOS 17 target), so on iOS 26 the "Dózy" and "+" buttons may share one glass group.
- Texts are built in code (`PorcieCore/SlovakText.swift`, unit-tested plurals) instead of a String Catalog; the app is Slovak-only.
- The "Uvarené" date picker shows the date (e.g. `8. 12. 2026`) instead of the word `dnes`.
- Added in v1 on request: **Upraviť** in the detail ⋯ menu (reuses the Nové jedlo form) and an "Upravené" history row.

## 🇸🇰 Inštalácia cez SideStore

Porcie nie je v App Store. Inštaluje sa cez **SideStore** s bezplatným (vedľajším) Apple ID.

1. Na iPhone maj nainštalovaný a nastavený SideStore (návod: https://docs.sidestore.io/docs/installation/install).
2. V SideStore otvor **Sources** → **+** a pridaj zdroj:
   `https://raw.githubusercontent.com/ThooHoang/porcie/main/apps.json`
   (Zdroj začne fungovať po prvom vydaní, teda po tagu `v1.0.0`.)
3. V zdroji Porcie ťukni na **Get / Install**. Podpis platí 7 dní, SideStore ho obnovuje. Raz týždenne skontroluj v SideStore, kedy podpis vyprší.
4. Na skúšku pred vydaním: stiahni `Porcie.ipa` z posledného zeleného behu CI (GitHub → Actions → CI → Artifacts), rozbaľ zip a v SideStore daj **My Apps → +** a vyber `Porcie.ipa`.

**NFC nálepka v kuchyni:** appka Skratky → **Automatizácia** → **+** → **NFC** → priloží nálepku a pomenuj ju → **Otvoriť aplikáciu** → **Porcie** → vypni „Spýtať sa pred spustením“. Keď bola appka v pozadí viac ako 5 minút, otvorí sa vždy na Prehľade.
