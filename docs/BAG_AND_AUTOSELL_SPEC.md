# Character bag and auto sell

Relies on `docs/GAME_DESIGN_REQUIREMENTS.md` 3 and 4.36. Numbers are placeholders unless marked owner. Rules: `Shared/BagConfig`; state: `Server/GachaService`.

## Space

- `used` = for each `GachaData` entry of this world's cast, 1 + its `Copies` (owner 2026-12-21). The roster is shared
  across worlds (design doc 4.47), so a character of another world's cast (its catalog `World` is another place's) does
  not count toward this place's bag; it stays owned and saved, and counts in its own world. The cap is unchanged. Reading
  (agent 4 2026-12-21, **proposed**; confirmed as built by the owner 2026-12-24, "go ahead with your rulings to the questions"): a character with no `World` (the starter picks, the starter and Kami, which run the same in both worlds) and an id
  the catalog no longer knows count in every world, as before. The exclusive runner is World 1's (4.47), so it counts in
  World 1 only.
- `cap` = 80 (owner) + 100 with + Inventory (owner) + 50 per owned Inventory tier (owner), 5 tiers: 430 at most.
  Plus 10 per Ascension perk "Bag +10" bought, up to 5 (DD 4.52 perk list, owner 2026-12-16; **proposed** sizes;
  `docs/ASCENSION_SPEC.md` 11.5): 480 at most.
- Player attributes `BagUsed` and `BagCap`, display only. The server recounts from `GachaData`.

## Full bag

- `used >= cap`, auto sell off: no roll happens. The check comes before `UpgradeService.AdvanceTurbo`, so Turbo progress and `Rolls` do not move.
- `used >= cap`, auto sell on (owner 2026-11-06): the roll is drawn. Sold: it counts as usual. Rarer than N: it does not happen, `TurboCount` goes back and `Rolls` does not move.
- `BagFull` attribute is true while full. `AutoRoll` never changes and the loop keeps trying at its normal pace; rolling resumes by itself once there is space.
- Each auto-roll tick that ends with the bag full fires the `BagFullHit` remote to that player, whether its roll was blocked or sold.
- A roll tick with extras stops when the bag fills.
- Grants that are not rolls ignore the cap: starter, pass, daily, code, gift, weather event drop (DD 4.55; drop added 2026-12-16, **proposed** reading, `docs/WEATHER_EVENTS_SPEC.md` "Event drops"). A save over the cap loses nothing.

## Auto sell

- Saved `AutoSell` (boolean) and `AutoSellChance` (whole number). Missing = off. No `Version` change: both fields are additive.
- A brand new save (the record has no `Version`, `Rolls` or `Cars`: never written) starts with `AutoSell` on and `AutoSellChance` 1 (`BagConfig.NEW_SAVE_CHANCE`), which sells Commons (owner 2026-11-20, design doc 4.41). A written save keeps its own values; missing is still off. No new key.
- `Remotes.SetAutoSell(on, n)`: `n` is a whole number from 1 to 1e18, rate limited, anything else changes nothing. Attributes `AutoSell`, `AutoSellChance`.
- A roll is sold when `AutoSell` is on and its `Chance` is at most `n`, a new discovery too (owner 2026-11-06). It adds no copy and pays `BagConfig.SELL_PRICE[Rarity]`; at the 1e30 cap it pays what fits, possibly $0, and the balance stays at the cap (design doc 4.41, owner 2026-11-30). A sold new character stays undiscovered, with no Discoveries progress.
- Copies already held never change. Characters with no `Chance` are never sold.
- A sold roll still counts for Rolls, Turbo and quests, and still plays.
- The roll remote's fifth value (old `scrapMoney`) carries the money actually paid (the price, or what fit at the cap); its eighth value `sold` and the `ExtraRolls` rows' `Sold` field mark an auto-sold roll even when it paid $0 (owner 2026-11-30, "count only what's paid"). The client treats a sold roll as sold by `sold`, not by the amount.

## Sell spares

- `Remotes.SellSpares(id, count)` (RemoteFunction): lowers that character's `Copies` by `count`, a whole number from 1 to `Copies` (nil = all), pays `count x price` (past 2^53 with exact Money off: the nearest storable amount, never $0; at the 1e30 cap: what fits, possibly $0, the copies still go; design doc 4.41, owner 2026-11-30), returns ok, message. `SellSparesMany` and a Relic sale follow the same cap rule. The sale dialog and the mass-sell bar show what would be paid: `BagConfig.Payout(total, MoneyRoom)`, where `MoneyRoom` is the room left under the cap that the server publishes while it is under 2^53 ($0 at the cap; owner 2026-11-30). With exact Money off (the rollback mode only), a sale past 2^53 below the cap still previews the list price while it pays the nearest storable amount (proposed, lead 2026-11-30; exact Money is on in the shipped game). Rate limited. It works whatever the auto sell setting is.
- `Remotes.SellSparesMany(ids)` (RemoteFunction): the same for all spares of each listed character, in one payment. The list has at most one row per catalog character; a repeat counts once; a character with no spares is passed over; nothing to sell is refused. Rate limited.
- Team characters can be sold down to 1 copy: the last copy is what they use, so the Team cannot lose a member.
- A sale always goes through a confirmation dialog: the Sell button picks how many, Mass sell shows the total.
- The save runs as usual; a crash before the next save loses the sale and the Money together, because both are in the same save.

## Prices

Common 2 (owner 2026-11-20, was 5), Uncommon 10, Rare 25, Epic 100, Legendary 500, Mythic 2,500, Secret 10,000, Eternal 25,000 (World 2, owner 2026-11-24). Paid through `MoneyService.Award`, not scaled by Money multis.

## Upgrade tree

Branch `inventory`, Parent `walkspeed_1`, Origin `{ -1, 1 }`, Direction `{ -1, 0 }`, Weight 1, 5 tiers, 50 spaces per tier. All 6 directions off Start are taken, so it forks like Turbo.

## UI

- `Client/RollOptions` holds one Auto Sell popup: an on/off toggle and "1 in [ ]". Only the AUTO SELL row in Settings opens it (owner 2026-11-09: the roll view and under-roll buttons are gone).
- A sold roll has no sale UI (owner 2026-11-09): the roll animation plays with no SOLD or +1 COPY badge, the extra rolls' toast leaves it out, and only the Money counter moves.
- The Backpack's Characters tab shows `Bag used/cap`, the server's `BagUsed` and `BagCap` (this world's count, owner 2026-12-21). A Sell button acts on the chosen character when it has spares. A Mass sell button enters select mode: tiles with spares toggle a check mark, tiles with none dim, and a bar offers Select all, Sell and Cancel.
- The first `BagFullHit` of a session also shows the bag full tip (`Client/BagFullTip`, design doc 4.41): a 4.21 spotlight on the HUD's Items button with no dim and no click block, closed after 6 s (**proposed**) or when the Bag opens. Not during a duel, showdown, boss event or the auto-roll tutorial.
- On each `BagFullHit`: red "BAG FULL" text with no background restarts, fades and is gone at 1 s (owner 2026-11-05). A dark text stroke keeps it readable (**proposed**). There is no fixed banner.
