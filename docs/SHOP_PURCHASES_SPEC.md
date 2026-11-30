# Shop Purchases: Products, Receipts and Codes

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/ServerTest/ShopPurchaseTests.luau:2` (sections 1-4), `src/server/ServerTest/Scenarios.luau:12732`,
`src/client/UiTest/UiSpec.luau:861` (section 3).

`docs/MONETIZATION_SPEC.md` is the parent spec for passes, ownership, odds and restricted players. It says it
"Replaces `GAMEPASS_SHOP_SPEC` and `SHOP_PURCHASES_SPEC`, which code cited but which were never in this repo". DD 7
"Missing specs" (lines 1072-1077, owner 2026-11-30) now asks for this file, written from the code, with the
citations kept. This spec covers only developer products, receipts and codes; for anything MONETIZATION_SPEC covers,
MONETIZATION_SPEC wins. Shop layout: `docs/GAMEPASS_SHOP_SPEC.md`. Gifts: `docs/GIFT_SPEC.md`. Saved fields:
`docs/SAVE_SPEC.md`.

The IVS brief this came from (`src/server/ServerTest/ShopPurchaseTests.luau:2-5`, owner 2026-10-16): "Products table
with the potion packs, the bundle and display-only Server Luck; ProcessReceipt grants exactly once and only after a
successful save; codes give potions once per player and never Money or Speed".

## 1. Products

Catalogue: `MonetizationConfig.Products` (`src/shared/MonetizationConfig.luau:69-139`). Each entry has `Id`, `Name`,
`Description`, `Section` (`Potions`, `Bundle` or `ServerLuck`), `ProductId` (0 = not on sale, shown "Coming soon"),
`RobuxPrice` (the listed price until Roblox reports the live one) and, for products that grant, `Grants` (boost id ->
count, ids from `Shared/BoostConfig`).

DD 4.7 (lines 123-127): potions are "Sold in the Shop as potion packs (Robux developer products) and given by daily
login and codes ... Not a random item. Never pays Money." and "every potion category (Luck, Money, Speed, Stamina) has
tiers I, II and III at x1.25, x1.5 and x2, each lasting 60 s (placeholders; `BoostConfig`). The Robux packs sell tier
III."

| Id | Section | Grants | R$ | ProductId | Ref |
|---|---|---|---|---|---|
| `potion_luck_pack` | Potions | `LuckIII` x5 | 49 | 3728396283 | `MonetizationConfig.luau:70-78` |
| `potion_money_pack` | Potions | `MoneyIII` x5 | 49 | 3728396286 | `:79-87` |
| `potion_speed_pack` | Potions | `SpeedIII` x5 | 49 | 3728396289 | `:88-96` |
| `potion_stamina_pack` | Potions | `StaminaIII` x5 | 49 | 3728396292 | `:97-105` |
| `potion_bundle` | Bundle | x10 of each of the 12 potions (4 categories x I-III) | 999 | 3728396295 | `:63-68`, `:106-114` |
| `server_luck_2x` | ServerLuck | none (display only) | 199 | 0 | `:115-122` |
| `server_luck_4x` | ServerLuck | none (display only) | 399 | 0 | `:123-130` |
| `server_luck_8x` | ServerLuck | none (display only) | 799 | 0 | `:131-138` |

- Robux prices are **proposed** (`MonetizationConfig.luau:3`: "RobuxPrice is the listed price (proposed)"). The pack
  size 5 and the bundle size 10 are **proposed** (no owner ruling in the DD).
- Tier III multiplier x2 and the 60 s duration are **placeholders** (DD 4.7, quoted above; `src/shared/BoostConfig.luau:10`,
  `:22`).
- Server Luck: DD 4.39 (line 564): "Server Luck stays unsold until it is built." The three tiers have `ProductId = 0`
  and no `Grants`, so they show "Coming soon" and a receipt for them is never processed. Their "Whole server, 15 min"
  text is display only.
- Each granting product also has a separate `GiftProductId` (`MonetizationConfig.luau:160-173`), so a delayed ordinary
  receipt never consumes a gift reservation. Gifts: `docs/GIFT_SPEC.md`.
- `MonetizationConfig.PaidLuck` (`:60`): `luck_1`, `luck_2`, `potion_luck_pack`, `potion_bundle`. These change roll
  odds (DD 6), show "Details", and are refused to restricted players (MONETIZATION_SPEC "Restricted players").

Other developer products handled by the same receipt code, specified elsewhere:

| Product | Config | Spec |
|---|---|---|
| Gem packs `gems_1000` / `gems_2500` / `gems_10000` / `gems_30000` | `MonetizationConfig.luau:53-58` | `docs/SIDEKICK_SPEC.md`; DD 4.35 (amounts **placeholder**) |
| Paid boss spawn `boss_spawn` | `MonetizationConfig.luau:154-158` | `docs/BOSS_EVENT_SPEC.md` "Paid spawn" |
| Offline double `offline_double` (retired) | `MonetizationConfig.luau:144-150` | `docs/OFFLINE_DOUBLE_SPEC.md` |

## 2. Receipts

`ShopService.ProcessReceipt` (`src/server/ShopService.luau:248-304`) is `MarketplaceService.ProcessReceipt`
(`:439`).

1. Gifts first: `GiftService.ProcessReceipt` answers any gift product (`:249-252`; `docs/GIFT_SPEC.md`).
2. The product must be known (offline double with an id, boss spawn, a gem pack, or a `Products` entry with `Grants`),
   the buyer must be in this server, and loaded: `DataLoaded`, not `DataFailed`, not `Travelling` (`:55-59`,
   `:265-267`). Otherwise `NotProcessedYet`, so Roblox retries later (a receipt during world travel waits for the
   next session).
3. A purchase id already being granted answers `NotProcessedYet` (`:270-272`).
4. A purchase id already in the player's `Receipts` answers `PurchaseGranted` and grants nothing. If its earlier save
   failed in this session, it saves again first and answers `NotProcessedYet` until a save holds it (`:273-289`).
5. Otherwise `commit` (`:146-177`): record the purchase id, grant, then save.
   - A grant that errors or refuses drops the id and answers `NotProcessedYet` (`:164-168`).
   - A successful save answers `PurchaseGranted` (`:171-174`).
   - A failed save keeps both the grant and the id and answers `NotProcessedYet`; Roblox's retry is answered by a new
     save and grants nothing twice (`:143-145`, `:175-176`).
6. Potion products grant through `BoostService.Add` (`:72-76`, `:300-303`). Receipts never touch Money (`:1-2`).
7. A receipt is honoured whatever the policy says now: "Roblox has taken the Robux" (`:293`).

`Receipts` keeps the last `MAX_RECEIPTS` = 100 purchase ids (**proposed**; `src/server/ShopService.luau:17`,
`:150-153`); the oldest is dropped first. Gift receipts have their own store (`docs/GIFT_SPEC.md`).

Prompts. The client prompts potion packs itself (`MarketplaceService:PromptProductPurchase`,
`src/client/ShopUi.client.luau:322-324`). The server prompts gem packs and the boss spawn through the `GemPackBuy` and
`BossBuy` remotes (`src/server/ShopService.luau:339-376`), which refuse a restricted player with "Not available on your
account" (`:23`, `:343-345`, `:364-366`), an id of 0 with "Coming soon", and presses closer than `PAID_COOLDOWN`
0.25 s (**proposed**, `:21`, `:425-430`) with "Please wait".

## 3. Codes

`ShopService.Redeem` (`src/server/ShopService.luau:378-405`), remote `RedeemCode` (RemoteFunction, `:411-414`).
Codes live in `Server/CodeConfig` (`src/server/CodeConfig.luau`), server only, never in Shared (`:2`; test
`shop_code_config_server_only`).

Order of checks and the exact replies:

| Check | Reply | Ref |
|---|---|---|
| Not a string | "Invalid code" | `:339-341` |
| Trimmed and upper-cased; empty or longer than `MAX_CODE_LENGTH` 32 | "Invalid code" | `:342-345` |
| Player not loaded | "Data not loaded" | `:346-348` |
| Within `CODE_COOLDOWN` 2 s of the last try | "Please wait" | `:349-353` |
| Not in `CodeConfig.Codes` | "Invalid code" | `:354-357` |
| Already redeemed by this player | "Already redeemed" | `:358-361` |
| Success: grants the code's potions, records the code | "Code redeemed!" | `:362-364` |

- A failed known-code try still starts the cooldown (it is set before the lookup, `:353`).
- Codes are once per player, not once per server: another player can redeem the same code.
- Codes grant potions only, through `BoostService`; never Money (`src/server/CodeConfig.luau:3`). DD 4.13 (line 192)
  removed "Speed rewards and codes" with the Speed stat; Speed potions are not the Speed stat and stay (DD 4.7).
- Live codes: `RELEASE` = `LuckII` x2, `SpeedII` x2, `StaminaII` x2 (`src/server/CodeConfig.luau:6`, marked
  "placeholder until the owner adds real codes"; **proposed**).
- `MAX_CODE_LENGTH` 32 and `CODE_COOLDOWN` 2 s are **proposed** (`src/server/ShopService.luau:18-19`).
- The Shop shows the reply in its Status label and footer; a failed or erroring call shows "Try again"
  (`src/client/ShopUi.client.luau:515-533`). The UI test accepts only "Invalid code", "Please wait" or
  "Data not loaded" after typing a non-code (`src/client/UiTest/UiSpec.luau:861-862`).

## 4. Saved state: Snapshot and Apply

- Saved keys `Receipts` (array of purchase id strings) and `Codes` (sorted array of upper-case codes)
  (`src/server/ShopService.luau:133-141`; written by `src/server/PlayerData.luau:603-604`). Both are in the DD 7 save
  list (line 1060). Versions and migration: `docs/SAVE_SPEC.md` (section 2a).
- `Apply` (`src/server/ShopService.luau:110-131`): a missing or wrong-typed field loads as empty; non-string and empty
  entries are skipped; receipts beyond 100 keep the newest; codes are upper-cased.
- A rebirth keeps both (test `shop_rebirth_keeps_receipts_codes`).
- A leave clears only the redeem cooldown; receipts and codes stay for the leave save (`:444-448`).

## Open

- `docs/MONETIZATION_SPEC.md:4` still says it "Replaces `GAMEPASS_SHOP_SPEC` and `SHOP_PURCHASES_SPEC`". DD 7
  "Missing specs" (owner 2026-11-30) now asks for both files. MONETIZATION_SPEC:4 needs an owner-approved edit; until
  then MONETIZATION_SPEC wins wherever the two overlap.
- Pack size 5 and bundle size 10 have no owner ruling in the DD, but the test treats them as fixed
  (`src/server/ServerTest/ShopPurchaseTests.luau:18`: "Grants are fixed"). Question: are they fixed (owner) or
  proposed? Written here as **proposed**. No ruling id.
- `ShopPurchaseTests` checks only three of the four packs (`src/server/ServerTest/ShopPurchaseTests.luau:19-23`); the
  Stamina pack (`potion_stamina_pack`) is not pinned. Not a DD conflict; a test gap.
- The test check named `shop_save_version_10` reads `Version == 19` (`src/server/ServerTest/ShopPurchaseTests.luau:660`);
  the name is stale. Not a DD conflict.
