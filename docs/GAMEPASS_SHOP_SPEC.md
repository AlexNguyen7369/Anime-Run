# Robux Shop: Layout, Gamepasses and Buy Buttons

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/UiTest/UiSpec.luau:874` (whole spec), `:899` (section 1), `:919` (section 2 "Owned"), `:3284`;
`src/client/UiTest/UiShopMarket.luau:2`; `src/server/ServerTest/ShopPurchaseTests.luau:3` and `:235` (section 2).

`docs/MONETIZATION_SPEC.md` is the parent spec: pass effects, ownership (`Server/PassService`), odds disclosure and
restricted players live there and win over this file. MONETIZATION_SPEC says it "Replaces `GAMEPASS_SHOP_SPEC` and
`SHOP_PURCHASES_SPEC`, which code cited but which were never in this repo"; DD 7 "Missing specs" (lines 1085-1090,
owner 2026-11-30) now asks for this file written from the code, citations kept. Products, receipts and codes:
`docs/SHOP_PURCHASES_SPEC.md`. Gifts: `docs/GIFT_SPEC.md`.

Client: `Client/ShopUi` (`src/client/ShopUi.client.luau`). It only displays and opens Roblox's purchase prompts;
Roblox owns prices and ownership, the server grants (`:1-3`).

## 1. Layout

DD 4.46 (lines 826-827): "Shop: the one long list laid out in three columns: Gamepasses; Potions and the bundle;
Server Luck and Codes. Paid offers are burgundy cards with pink rims. Potions keep the game's own art".

- ScreenGui `ShopUi` (`ResetOnSpawn = false`, `DisplayOrder = 7`), full-screen `Backdrop` (transparent, not a
  GuiButton, so the HUD behind stays clickable; the world dim is HudChrome's), `Panel` in the Index frame
  (`PanelFrame.Attach`, theme "Shop", title "Shop", `MaxWidth` 900) (`src/client/ShopUi.client.luau:139-169`,
  `:719-727`). Opened by the HUD Shop tile through `PanelSwitch` "Shop" (`:151`, `:543`). Closes on X or an outside
  click (`:605-610`).
- One scrolling list `Items` (`:173-181`). Its sections are direct children, in this order (`LayoutOrder` 2-6):

| Section | Title (subtitle) | Contents | Ref |
|---|---|---|---|
| `Gamepasses` | "Gamepasses" ("Account-bound • no gifting") | `Grid`: one card per `MonetizationConfig.Gamepasses` entry, named by its `Id` | `:348-369` |
| `Potions` | "Potions" ("(POTIONS LAST 60 SECONDS EACH)", from `BoostConfig` LuckI's `Duration`) | `Packs`: one card per Section `Potions` product; then the `Bundle` banner (Section `Bundle` product, its bottles per category and "x120 Potions!") | `:371-446` |
| `ServerLuck` | none; banner "DOUBLE Server Luck!", note "Server-wide • no gifting" | `Tiers`: one row per Section `ServerLuck` product | `:448-488` |
| `Codes` | "Codes" | `Box`: `Input` (placeholder "Enter code here.."), `Redeem`, `Status`; footer hint "Follow the socials on the game page for codes!" | `:27`, `:490-535` |
| `Thanks` | "♥  Thanks for your support!  ♥" | text only | `:537-541` |

- Desktop: three columns, Gamepasses (500 units), Potions (288), then Server Luck, Codes and Thanks stacked in the
  third. Phone (`g.Small`): every section full width, stacked in the order above; potion packs stay two per row
  (`:728-807`). All sizes in design units are **proposed** (`:28-40`: "Sizes are placeholders").
- Paid cards: burgundy fill, pink rim, gold Robux price, cream Buy pill (`:41-48`, `:84-88`, `:183-191`).
- On open the first 12 cards fade in one after another (`:809-828`).
- No Featured section: there are no gamepass characters (`docs/GAMEPASS_CARS_SPEC.md`; `UiSpec.luau:908-910`).

## 2. Gamepasses and Buy buttons

Catalogue: `MonetizationConfig.Gamepasses` (`src/shared/MonetizationConfig.luau:39-50`); full table with effects in
MONETIZATION_SPEC "Passes". DD 4.39 (line 554): "Passes are permanent and account-bound; nothing here is random.
Prices are placeholders except Saitamo's."

| Id | Name | R$ | Price status |
|---|---|---|---|
| `vip` | VIP | 499 | **placeholder** (DD 4.39) |
| `auto_roll_2x` | 2x Auto-Roll | 199 | **placeholder** |
| `extra_roll_1` | Extra Roll I | 299 | **placeholder** |
| `extra_roll_2` | Extra Roll II | 599 | **placeholder** |
| `money_2x` | 2x Money | 249 | **placeholder** |
| `luck_1` | Lucky | 149 | **placeholder** |
| `luck_2` | ULTRA Lucky | 299 | **placeholder** |
| `deep_stamina` | Deep Stamina | 199 | **placeholder** |
| `inventory` | + Inventory | 199 | **placeholder** |
| `exclusive_runner` | Saitamo | 999 | fixed: DD 4.39 line 563 "Saitamo (999 Robux)" |

- Every gamepass has a whole, positive `RobuxPrice` (test `shop_gamepasses_robux_price`,
  `src/server/ServerTest/ShopPurchaseTests.luau:235-241`). All ten have live `GamepassId`s
  (`MonetizationConfig.luau:8-20`).
- A gamepass card: icon, name, description and the Buy button; no Gift pill (passes cannot be gifted; the Gamepasses
  heading says "no gifting"; owner 2026-12-08, fix pass, replaces the greyed Gift pill). Server Luck rows have no Gift pill
  either (their note says "no gifting")
  (`src/client/ShopUi.client.luau:356-369`, `:594-603`, `:636-652`; Server Luck's note `:464`).
- "Details" (a word, never a bare icon; DD 6 lines 1049-1051) on the `PaidLuck` cards and VIP (VIP carries +10% Luck):
  `luck_1`, `luck_2`, `vip`, `potion_luck_pack`, `potion_bundle` (`:332-346`, `:366-368`, `:395-397`, `:444`). It opens
  the roll odds list (`RollOptions.OpenDetails`).

The Buy button (`buyButton`, `src/client/ShopUi.client.luau:265-330`) is one TextButton named `Buy` holding the Robux
mark, the price and a pill:

| State | Pill text | Price | Pressable | Ref |
|---|---|---|---|---|
| Id 0 (`GamepassId` / `ProductId`) | "Coming soon" (pill renamed `Soon`) | listed price, greyed | no | `:286-293` |
| Pass owned (`Pass_<id>` attribute true) | "OWNED" | hidden | no | `:247-263`, `:297`, `:299` |
| `PaidLuck` item while `PaidRandomRestricted` is not false | "Not available" | hidden | no | `:298-299`, `:246` |
| Otherwise | "Buy" | Roblox's live `PriceInRobux` once known, else `RobuxPrice`, thousands separated | yes | `:294-316` |

- Ownership and restriction redraw live when the attributes change (`:312-315`).
- A press opens Roblox's own prompt: `PromptGamePassPurchase` for a pass, `PromptProductPurchase` for a product. No
  game remote is called (`:317-328`). Ownership is then set by `Server/PassService` (MONETIZATION_SPEC "Ownership").
- A purchase cue (`ShopBought`) plays when Roblox reports the pass bought, or when a product's `Boost_` attribute rises
  within `GRANT_WAIT` 120 s (**proposed**) of the prompt (`:208-240`).
- Restricted players (DD 6 lines 1061-1062; MONETIZATION_SPEC "Restricted players"): they cannot buy Lucky, ULTRA Lucky,
  the luck pack or the bundle. The paid-luck Gift button follows the same rule (ECON-06, owner 2026-11-30): greyed,
  "Not available", never prompts, redrawn when the attribute changes (`src/client/ShopUi.client.luau:549-593`); the
  server refuses the gift too (`docs/GIFT_SPEC.md` section 2).

## Open

- `docs/MONETIZATION_SPEC.md:4` still says it "Replaces `GAMEPASS_SHOP_SPEC` and `SHOP_PURCHASES_SPEC`". DD 7
  "Missing specs" (owner 2026-11-30) now asks for both files. MONETIZATION_SPEC:4 needs an owner-approved edit; until
  then MONETIZATION_SPEC wins wherever the two overlap.
- Fixed (commit c4bc1f5c): ECON-06 (owner 2026-11-30). `giftButton` greys a paid-luck Gift with the Buy's "Not
  available" and never prompts while `PaidRandomRestricted` is not false, redrawing on the attribute
  (`src/client/ShopUi.client.luau:549-593`); `GiftService.Prepare` refuses it too (`src/server/GiftService.luau:141-151`).
- `UiSpec.Shop.OwnedCharacter` ("Equip" / "Equipped", `src/client/UiTest/UiSpec.luau:918-920`) and the `ownedNow`
  branch of the UI test (`src/client/UiTest/UiShopMarket.luau:382-393`) are leftovers of IVS gamepass cars; every
  caller passes `false` (`:529`, `:550-557`). DD 4.1 (lines 56-57) removed gamepass cars. Dormant, not a live conflict.
- Partly fixed (commit 6ae63a87, ECON-15): `Server/ShopService`'s failed policy read now keeps the last known answer
  and never turns a successful "allowed" off; with no answer yet it counts as restricted
  (`src/server/ShopService.luau:311-333`). Still open, question only: both `Server/PassService` and `Server/ShopService`
  write `PaidRandomRestricted` (ShopService at join and on every `BossBuy` / `GemPackBuy` press, `:348`, `:369`,
  `:440-443`; PassService retries until an answer, `src/server/PassService.luau:72-79`, `:100-107`), while
  MONETIZATION_SPEC names only PassService; and the comment at `src/server/ShopService.luau:439` still says a failure
  "reads as restricted until the player rejoins", which no longer matches the code above it.
