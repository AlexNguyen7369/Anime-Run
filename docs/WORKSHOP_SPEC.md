# Workshop and Dojo squad (retired)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/UiTest/UiSpec.luau:1193`, `src/client/UiTest/UiScenarios.luau:2511` (both cite "5b. Showcase").

The workshop came over from IVS (car -> character rename only): a player plot (the Dojo) with workshop levels bought
for Money, a workshop stat boost and a Showcase (the Dojo squad) of 3 characters. All of it is retired. The section
numbers below keep "5b. Showcase" so the two UI test citations resolve.

## 1. Status: retired

- DD 4.19 (lines 261-262): "Workshop stat boost (owner 2026-11-03) - RETIRED 2026-11-11 with the Dojos (4.43) - Only
  this remains: the Money paid for workshop levels is refunded once at the first load after the change (4.43)."
- DD 4.43 (line 612): "The Dojos are removed entirely: the 7 player plots, the Dojo squad (the Showcase of 3
  characters), workshop levels and the workshop stat boost, the WORKSHOP panel and its plot prompt, `WorkshopService`,
  the YOUR DOJO marker and the Dojo Master pass. This replaces the plots of 4.10, all of 4.19 and the Dojo parts of
  4.24."
- DD change log (line 1225), 2026-11-11: "owner: Dojos removed entirely (plots, Dojo squad, workshop boost and levels,
  WORKSHOP panel, Dojo Master off sale); paid workshop levels refunded once (save VERSION 19)".
- There is no `WorkshopService`, `WorkshopConfig`, WORKSHOP panel, plot or plot prompt in `src/` today.

## 2. Workshop stat point (retired 2026-11-03)

- The Index stat `Workshop` is gone: `GachaConfig.STATS` is Speed, Money, Luck, Stamina (`src/shared/GachaConfig.luau:17-18`).
- A saved `StatAlloc.Workshop` is never read, so those points are free again at load (`src/shared/GachaConfig.luau:17`;
  `src/server/GachaService.luau:1040-1043`). Pinned by `Scenarios.luau:3865-3887` (the "retired Workshop point").

## 3. Refund (fixed)

- DD 4.43 (line 613): "Refund (fixed, not a placeholder): at the first load after the change, a save with
  `WorkshopLevel` above 1 gets Money += the sum of `PayoutCurve.Cost(500, level - 1)` for levels 2 to `WorkshopLevel`
  (level 5 = 10,336,500), once. The save goes from VERSION 18 to 19; `WorkshopLevel`, `WorkshopStat` and `Showcase`
  are dropped at the next save."
- Code: `workshopRefund` (`src/server/PlayerData.luau:209-220`) runs when the record's `Version` is below 19 (a missing
  Version counts as old) and `WorkshopLevel` is a number. It adds the level prices for 2 to `WorkshopLevel`, the level
  clamped at 10 (the removed `WorkshopConfig.MAX_LEVEL`). The sum is added to Money at load, capped at `MAX_MONEY`
  (`src/server/PlayerData.luau:275`). With exact Money on (DD 4.41 "Exact big Money and Gems"), a load that adds a
  refund ignores the saved `MoneyExact` text and starts the exact balance from that sum (`:277`,
  `src/server/MoneyService.luau:189-198`; commit 0d39cb1b, live since 5501ff57).
- Level prices (`Scenarios.luau:119-120`):

| Level | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|
| Price | 500 | 16,000 | 320,000 | 10,000,000 | 210,000,000 | 6,700,000,000 | 140,000,000,000 | 4,300,000,000,000 | 89,000,000,000,000 |

  Refund at level 5: 10,336,500 (DD 4.43). At level 10: 93,446,920,336,500.
- The next save writes VERSION 19 and drops `WorkshopLevel`, `WorkshopStat` and `Showcase`
  (`src/server/PlayerData.luau:41`, `:48`, `:643-645`), so the refund never repeats. Tests: `data_workshop_refund_once`,
  `data_workshop_refund_keys_dropped`, `data_workshop_refund_not_repeated`, `data_workshop_no_level_no_refund`
  (`Scenarios.luau:4867-4922`). DD 4.43 (line 644): "a `data` check covers the refund."

## 4. Dojo Master pass

- DD 4.43 (line 614): "Dojo Master is removed and taken off sale in the Creator Dashboard by hand. Its id 2071362782
  stays as a comment in `MonetizationConfig` and `tools/monetization/create_products.py` and is never reused."
- Code: `src/shared/MonetizationConfig.luau:16` and `tools/monetization/create_products.py:31` keep the id as a comment.
  Tests: `passes_dojo_master_gone`, `passes_workshop_tiers_gone` (`src/server/ServerTest/MonetizationTests.luau:72-73`).
  DD 4.39 (line 560): the Gold, Diamond and Void Workshop passes are gone too.

## 5. Plots

- The 7 plots, the YOUR DOJO marker and the plot prompt are gone. The freed ring is the Spawn showpiece (DD 4.43 line
  612). Max Players stays 7 for the boss arena lanes (DD 4.43 line 615). Plaza layout: `docs/WORLD_REDESIGN_SPEC.md`
  section 5 ("Player plots: removed").

## 5b. Showcase

- The Showcase (Dojo squad of 3 characters) is removed (DD 4.43 line 612). `GachaService.ShowcaseIds` is gone
  (`src/server/ServerTest/UiTestSetup.server.luau:864`); the saved `Showcase` key is dropped (section 3).
- What stays from the 2026-10-22 ruling that the UI tests cite: duplicates are kept as copies and pay no Money. Today's
  rule is DD 3 (line 44): "Duplicates add `Copies` and pay no Money, unless sold (owner 2026-11-04, 4.36)". Selling is
  DD 4.41 (auto sell and Sell spares; `docs/BAG_AND_AUTOSELL_SPEC.md`).
- Code: a duplicate roll adds 1 to `Copies` (`src/server/GachaService.luau:312-323`) and `RollResult` carries
  `SoldFor` 0 (the client reads it as `scrapMoney`); an auto sold roll carries what the sale paid instead (its price,
  or at the cap what fits, possibly $0; DD 4.41 "Count only what's paid") and `Sold` true (commit 48226389;
  `src/server/GachaService.luau:408-433`, `:438-453`).
- UI: on a duplicate roll the card's `ScrapBadge` reads "+1 COPY" and never a Money amount; it is hidden on a new
  character and on an auto sold roll, a $0 sale at the cap included (`Sold`; `src/client/RollToast/init.client.luau:963-966`; pinned by
  `src/client/UiTest/UiSpec.luau:1193-1197` and `src/client/UiTest/UiScenarios.luau:2511-2518`). The badge keeps its
  IVS name `ScrapBadge`.
- Rebirth keeps copies (DD 4.14 resets only Money; `Phase2Tests.luau:1035`).

## 6. What the code still has

| Leftover | Where | Live? |
|---|---|---|
| Refund on load | `src/server/PlayerData.luau:209-220`, `:275` | yes, for old saves only (the DD rule) |
| Dropped keys list | `src/server/PlayerData.luau:48` | yes (the DD rule) |
| Level price table (test data) | `src/server/ServerTest/Scenarios.luau:119-120` | test only |
| Dojo Master id comment | `src/shared/MonetizationConfig.luau:16`, `tools/monetization/create_products.py:31` | no (DD rule) |
| "Workshop stat retired" comments | `src/shared/GachaConfig.luau:17`, `:38-39` | no |
| Offline double receipt comment mentions workshop credit | `src/server/ShopService.luau:179-180` | no (`docs/OFFLINE_DOUBLE_SPEC.md`) |
| Retired-test markers | `Phase2Tests.luau:3`, `UiProgression.luau:174`, `:243`, `:256`, `UiTestSetup.server.luau:1560`, `UiSpec.luau:2666`, `UiResponsive.luau:2305` | no |

The retired tests named in DD 4.43 (line 644: `dojo`, `workshop`, `workshop_phase2`, `workshop_boost`, `showcase`,
`ui_workshop_modal`, `ui_workshop_showcase`) are not in the test lists.

## Open

- None found. No live leftover conflicts with DD 4.19 or 4.43.
