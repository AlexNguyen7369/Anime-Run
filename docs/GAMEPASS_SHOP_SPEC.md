# Robux Shop: Layout, Gamepasses and Buy Buttons

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.

Cited by: `src/client/UiTest/UiSpec.luau:809` (whole spec), `:834` (section 1), `:854` (section 2 "Owned"), `:2997`;
`src/client/UiTest/UiShopMarket.luau:2`; `src/server/ServerTest/ShopPurchaseTests.luau:3` and `:219` (section 2).

`docs/MONETIZATION_SPEC.md` is the parent spec: pass effects, ownership (`Server/PassService`), odds disclosure and
restricted players live there and win over this file. MONETIZATION_SPEC says it "Replaces `GAMEPASS_SHOP_SPEC` and
`SHOP_PURCHASES_SPEC`, which code cited but which were never in this repo"; DD 7 "Missing specs" (lines 1065-1070,
owner 2026-11-30) now asks for this file written from the code, citations kept. Products, receipts and codes:
`docs/SHOP_PURCHASES_SPEC.md`. Gifts: `docs/GIFT_SPEC.md`.

Client: `Client/ShopUi` (`src/client/ShopUi.client.luau`). It only displays and opens Roblox's purchase prompts;
Roblox owns prices and ownership, the server grants (`:1-3`).

## 1. Layout

DD 4.46 (lines 806-807): "Shop: the one long list laid out in three columns: Gamepasses; Potions and the bundle;
Server Luck and Codes. Paid offers are burgundy cards with pink rims. Potions keep the game's own art".

- ScreenGui `ShopUi` (`ResetOnSpawn = false`, `DisplayOrder = 7`), full-screen `Backdrop` (transparent, not a
  GuiButton, so the HUD behind stays clickable; the world dim is HudChrome's), `Panel` in the Index frame
  (`PanelFrame.Attach`, theme "Shop", title "Shop", `MaxWidth` 900) (`src/client/ShopUi.client.luau:139-169`,
  `:702-710`). Opened by the HUD Shop tile through `PanelSwitch` "Shop" (`:151`, `:539`). Closes on X or an outside
  click (`:588-593`).
- One scrolling list `Items` (`:173-181`). Its sections are direct children, in this order (`LayoutOrder` 2-6):

| Section | Title (subtitle) | Contents | Ref |
|---|---|---|---|
| `Gamepasses` | "Gamepasses" ("Account-bound • no gifting") | `Grid`: one card per `MonetizationConfig.Gamepasses` entry, named by its `Id` | `:344-365` |
| `Potions` | "Potions" ("(POTIONS LAST 60 SECONDS EACH)", from `BoostConfig` LuckI's `Duration`) | `Packs`: one card per Section `Potions` product; then the `Bundle` banner (Section `Bundle` product, its bottles per category and "x120 Potions!") | `:367-442` |
| `ServerLuck` | none; banner "DOUBLE Server Luck!", note "Server-wide • no gifting" | `Tiers`: one row per Section `ServerLuck` product | `:444-484` |
| `Codes` | "Codes" | `Box`: `Input` (placeholder "Enter code here.."), `Redeem`, `Status`; footer hint "Follow the socials on the game page for codes!" | `:27`, `:486-531` |
| `Thanks` | "♥  Thanks for your support!  ♥" | text only | `:533-537` |

- Desktop: three columns, Gamepasses (500 units), Potions (288), then Server Luck, Codes and Thanks stacked in the
  third. Phone (`g.Small`): every section full width, stacked in the order above; potion packs stay two per row
  (`:711-790`). All sizes in design units are **proposed** (`:28-40`: "Sizes are placeholders").
- Paid cards: burgundy fill, pink rim, gold Robux price, cream Buy pill (`:41-48`, `:84-88`, `:183-191`).
- On open the first 12 cards fade in one after another (`:792-811`).
- No Featured section: there are no gamepass characters (`docs/GAMEPASS_CARS_SPEC.md`; `UiSpec.luau:843-845`).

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
  `src/server/ServerTest/ShopPurchaseTests.luau:219-225`). All ten have live `GamepassId`s
  (`MonetizationConfig.luau:8-20`).
- A gamepass card: icon, name, description, the Buy button and a greyed Gift pill (passes cannot be gifted)
  (`src/client/ShopUi.client.luau:352-365`, `:576-578`, `:621-635`).
- "Details" (a word, never a bare icon; DD 6 lines 1029-1031) on the `PaidLuck` cards and VIP (VIP carries +10% Luck):
  `luck_1`, `luck_2`, `vip`, `potion_luck_pack`, `potion_bundle` (`:328-342`, `:362-364`, `:391-393`, `:440`). It opens
  the roll odds list (`RollOptions.OpenDetails`).

The Buy button (`buyButton`, `src/client/ShopUi.client.luau:261-326`) is one TextButton named `Buy` holding the Robux
mark, the price and a pill:

| State | Pill text | Price | Pressable | Ref |
|---|---|---|---|---|
| Id 0 (`GamepassId` / `ProductId`) | "Coming soon" (pill renamed `Soon`) | listed price, greyed | no | `:282-289` |
| Pass owned (`Pass_<id>` attribute true) | "OWNED" | hidden | no | `:243-259`, `:293-295` |
| `PaidLuck` item while `PaidRandomRestricted` is not false | "Not available" | hidden | no | `:294-295` |
| Otherwise | "Buy" | Roblox's live `PriceInRobux` once known, else `RobuxPrice`, thousands separated | yes | `:290-312` |

- Ownership and restriction redraw live when the attributes change (`:308-311`).
- A press opens Roblox's own prompt: `PromptGamePassPurchase` for a pass, `PromptProductPurchase` for a product. No
  game remote is called (`:313-324`). Ownership is then set by `Server/PassService` (MONETIZATION_SPEC "Ownership").
- A purchase cue (`ShopBought`) plays when Roblox reports the pass bought, or when a product's `Boost_` attribute rises
  within `GRANT_WAIT` 120 s (**proposed**) of the prompt (`:208-240`).
- Restricted players (DD 6 lines 1041-1042; MONETIZATION_SPEC "Restricted players"): they cannot buy Lucky, ULTRA Lucky,
  the luck pack or the bundle. The Gift button must follow the same rule for paid luck (ECON-06, see Open).

## Open

- `docs/MONETIZATION_SPEC.md:4` still says it "Replaces `GAMEPASS_SHOP_SPEC` and `SHOP_PURCHASES_SPEC`". DD 7
  "Missing specs" (owner 2026-11-30) now asks for both files. MONETIZATION_SPEC:4 needs an owner-approved edit; until
  then MONETIZATION_SPEC wins wherever the two overlap.
- ECON-06 (owner 2026-11-30, approved as recommended): MONETIZATION_SPEC "Restricted players": "for a paid-luck
  product (`MonetizationConfig.PaidLuck`) a restricted buyer's Gift button shows the same message and never prompts".
  Code: `giftButton` enables Gift whenever the product has both ids and never reads `PaidRandomRestricted`
  (`src/client/ShopUi.client.luau:543-575`). The fix has not landed.
- `UiSpec.Shop.OwnedCharacter` ("Equip" / "Equipped", `src/client/UiTest/UiSpec.luau:853-855`) and the `ownedNow`
  branch of the UI test (`src/client/UiTest/UiShopMarket.luau:361-372`) are leftovers of IVS gamepass cars; every
  caller passes `false` (`:508`, `:520-527`). DD 4.1 (lines 56-57) removed gamepass cars. Dormant, not a live conflict.
- Both `Server/PassService` and `Server/ShopService` write `PaidRandomRestricted`. ShopService re-reads the policy at
  join and on every `BossBuy` / `GemPackBuy` press, and a failed read there sets it back to true
  (`src/server/ShopService.luau:277-288`, `:303`, `:324`, `:395-398`); its comment says a failure "reads as restricted
  until the player rejoins" (`:394`). PassService retries until an answer (`src/server/PassService.luau:72-79`,
  `:100-107`). MONETIZATION_SPEC names only PassService and says "A failed read counts as restricted until a retry
  succeeds". Safe-side (never wrongly unrestricted), but the owner of the attribute is unclear. Question only.
