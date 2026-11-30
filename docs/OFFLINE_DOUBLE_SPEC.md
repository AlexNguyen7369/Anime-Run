# Offline Reward Double (retired)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/MonetizationConfig.luau:141`, `src/server/ShopService.luau:3`.

Money and the Robux side of the game: `docs/MONETIZATION_SPEC.md`. Shop receipts: `docs/SHOP_PURCHASES_SPEC.md`.

## 1. Status: retired

- In IVS a 19 Robux developer product doubled the offline credit, sold only from the offline reward (welcome) panel.
  It came over with the IVS fork (car -> character rename only; the product kept its IVS name and id field).
- Anime Run has no offline credit, so there is nothing to double. The feature is retired:
  - DD 4.13 (line 192): "Removed: `leaderstats.Speed`, Speed gain while running, Speed rewards and codes, the Speed
    leaderboard, gate signs showing a Speed requirement." The double doubled offline Speed.
  - DD change log (line 1264): "2026-11-03: workshop stat boost replaces passive gain (4.19)."
  - DD 4.19 (lines 261-262): "Workshop stat boost (owner 2026-11-03) - RETIRED 2026-11-11 with the Dojos (4.43)
    - Only this remains: the Money paid for workshop levels is refunded once at the first load after the change
    (4.43)."
- So there is no offline reward, no offline welcome panel and no Robux double. Nothing in the design doc brings
  them back.

## 2. What the code still has (dormant)

| Part | Where | What it does today |
|---|---|---|
| `MonetizationConfig.OfflineDouble` | `src/shared/MonetizationConfig.luau:144-150` | `Id = "offline_double"`, `Name = "Double offline Speed"`, `ProductId = 0`, `RobuxPrice = 19`, `WINDOW_SECONDS = 300`. Not a Shop entry. |
| Receipt branch | `src/server/ShopService.luau:253-254`, `:290-291` | Taken only when `ProductId > 0`. With id 0 it is never taken. |
| Grant | `src/server/ShopService.luau:179-185` | `processOfflineDouble` always refuses: the give step returns false, so the purchase id is dropped and the answer is `NotProcessedYet`. Nothing is granted. |
| `OfflineAt` save key | `src/server/PlayerData.luau:608` | Written as the save time on every save. No code reads it. It stays in the DD 7 save list (line 1061); see `docs/SAVE_SPEC.md`. |
| UI | none | The offline welcome (`RacerWelcome`) and the double button are gone. `src/client/UiTest/UiSpec.luau:2655`: "retired: RacerWelcome (the offline welcome) and UiSpec.OfflineDouble: no offline credit and no Robux double (design doc 4.19, owner 2026-11-03)". |
| Tests | `src/client/UiTest/UiSpec.luau:2712`, `:2729`, `:2861`; `src/client/UiTest/UiScenarios.luau:236`; `src/client/UiTest/UiProgression.luau:258`, `:453` | Retired: `ui_offline_welcome`, `ui_offline_double`, `ui_offline_zero`, `offline_double_open`, `offline_double_click`, `offline_double_click_result`. |

The product was never created on the Creator Dashboard: it is not in `tools/monetization/product_ids.json`.

## 3. Numbers

None are live. The dormant values (`RobuxPrice` 19, `WINDOW_SECONDS` 300) have no owner ruling and are not rules.

## Open

- The config comment still tells a reader to put the product on sale: "set the real id: create a 19 R$ developer
  product on the Creator Dashboard and paste its id here" (`src/shared/MonetizationConfig.luau:141-143`). The feature
  is retired (DD 4.19, "Only this remains: the Money paid for workshop levels is refunded"; DD 4.13 line 192). If an id
  were set, `ShopService.ProcessReceipt` would take the Robux and answer `NotProcessedYet` forever
  (`src/server/ShopService.luau:181-185`), granting nothing. Question for the owner: drop `OfflineDouble` and its
  receipt branch, or keep them dormant with the comment changed to "retired, do not put on sale". No ruling id.
- `OfflineAt` is written on every save (`src/server/PlayerData.luau:608`) and never read. It is in the DD 7 save list
  (line 1061), so it is not a conflict; noted only because its reader (the offline credit) is retired.
