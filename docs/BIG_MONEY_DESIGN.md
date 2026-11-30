# Exact big Money and Gems: design for the owner

Status: **approved by the owner 2026-11-30; `BigMoney.LIVE = true`** (rule recorded in design doc 4.41 and section 7).
Rollout steps 3 (Studio pass) and 5 (DataStore check) of section 9 still to do. Written for design doc 4.41 "Huge
balances" (owner 2026-11-30): "Exact big Money and Gems: a wider save format is to be designed and brought to the owner
before any save change." Findings:
docs/audit/2026-11-29/rules.md CORE-08 (= ECON-08, W2-03), SIDE-04, W2-04.

Branch `orch/full-audit/fa-bigmoney`. It contains `orch/full-audit/fa-rules` at 13737735 (fast-forwarded: that is where
the red tests `RulesAuditTests.luau`, the exact-sale flag and the log-scaled board live), plus this work.

## 1. The problem

Money and Gems are doubles: the leaderstat `Money` (a NumberValue), the player attribute `Gems`, and the save fields
`Money` and `Gems` (JSON numbers). Past 2^53 (about 9.007e15) a double steps by 2, 4, ... (16,384 at 1e20), so a small
award or price rounds away or rounds to a different amount. World 2 Track 10 pays 3.24e13 per win before multis, so a
late World 2 player crosses 2^53 after a few hundred wins. The cap stays 1e30 (owner 2026-10-27).

## 2. Format

### In memory (server only): `src/shared/BigMoney.luau`

A small pure module. A value is an immutable table of base-10^7 limbs plus a sign; every limb product stays below 2^53,
so each step is exact in a double. API:

| Function | Meaning |
| --- | --- |
| `from(x)` | from a whole number (any whole double, also past 2^53, converted exactly), a decimal string, or a value; `nil` for a fraction, NaN, inf or junk |
| `parse(s)` | from saved text: `-`? then 1 to 40 digits, nothing else; `nil` otherwise |
| `toString(a)` | exact decimal text (the save form) |
| `toNumber(a)` | the nearest double, ties to even (what the leaderstat and the Gems attribute show) |
| `add`, `sub`, `mul`, `compare`, `eq`, `lt`, `le`, `min`, `max`, `clamp`, `isZero`, `isNegative`, `is` | exact |
| `scale(a, m)` | a times a multiplier, rounding rule below |
| `commas(a)` | "9,007,199,254,740,993" (an exact read-out; the HUD keeps HudFormat's short text) |
| `LIVE` | the single switch, `true` (owner 2026-11-30) |

Rounding rules (owner decisions D3, D4):
- `toNumber`: nearest double, ties to even. Round-trips: `toNumber(from(x)) == x` for every whole double `x`.
- `scale(a, m)`: `m` is read to 6 decimals (half up), then the product rounds toward zero (whole dollars only, as
  `math.floor` does today). So `10 x 0.7 = 7`: the decimal as written, not its binary double
  (0.6999999999999999556, whose exact product would give 6). A multiplier must be below 9e9.

Today no code scales a balance: every payout is `math.floor(cash * multi)` from a small base, a whole double. Such an
amount converts exactly, so payouts keep their double formula (D5); `scale` is there for a later feature that needs it.

### In the save: two additive decimal strings

| Key | Example | Meaning |
| --- | --- | --- |
| `Money` | `9007199254740992` | unchanged: the nearest double of the balance |
| `MoneyExact` (new) | `"9007199254740993"` | the exact balance |
| `Gems` | `1e18` | unchanged: the nearest double |
| `GemsExact` (new) | `"999999999999999955"` | the exact balance |

Why strings, not `{ hi, lo }`: a JSON number is a double, so `hi` would have to stay below 2^53; with `lo < 2^32` that
holds only up to 2^85 (3.9e25), short of the 1e30 cap. A decimal string has no limit, reads plainly in the DataStore
editor, and costs about 20 bytes per field. Both keys are top level, like `Money` and `Gems` (shared by both worlds,
design doc 4.47; `WorldSave.Fold` moves only `PROGRESS_KEYS`).

## 3. Migration (section 7 rules)

**No VERSION bump** (D1), as the owner chose for `SessionSeq` (2026-11-29, option a): the save stays at VERSION 19 and the
two keys are additive.

- **Old saves load unchanged**: no `MoneyExact` means the balance is the stored `Money` number, exactly as today.
- **The stale-text rule**: `MoneyExact` is used only when its nearest double equals the stored `Money` (same for Gems).
  An older build (or this build with LIVE off) never reads the text and keeps it as an unknown key ("Unknown ids are
  kept": PlayerData starts every write from the stored record), but writes `Money` itself. If it changed the balance
  visibly, the number no longer matches the text, so the number wins and the stale text is replaced at the next LIVE
  save. Bad text (junk, negative, over the cap, not a string) is ignored the same way.
- **What an older build does during the rollout**: plays the record on doubles exactly as today (small amounts past 2^53
  round, as now), keeps `MoneyExact` / `GemsExact` untouched, and is never read-only (no VERSION bump). Worst case for a
  player who bounces new -> old -> new: the digits below one double step (under $256 at 2^60) are lost, only if the old
  server changed the balance. Nothing is lost below 2^53, because there the number is the exact value.
- **Read-only risk**: none from this change. A VERSION 20 instead would make every older server play these records
  read-only (`DataReadOnly`, nothing saved) during the rollout window: whole sessions lost. That is the reason for D1.
- **The workshop refund** (pre-19 saves only): a load that adds it ignores any text (such saves have none anyway).
- **Rollback**: turning LIVE off again is safe: servers read `Money`, the nearest double, losing at most half a step.

## 4. Every place that reads or writes Money or Gems

### Server, changed behind the flag (LIVE false: the old code runs, line for line)

| File | Site | With LIVE |
| --- | --- | --- |
| `src/server/MoneyService.luau` | `Award` (every payout: race wins RaceService:361, boss Phase 1 BossEventService:330, auto sell GachaService:412, sales GachaService:515/564, Relic sale RelicService:155) | exact add, held at the cap 1e30; a sale is exact below the cap and pays what fits at the cap (owner 2026-11-30). `MoneyEarned` stays a double (D6) |
| | `AddGems` (RaceService:498, QuestService:153, ShopService:244, SidekickService:145/224, BossEventService:332) | exact add |
| | `SpendGems` (SidekickService:135) | exact compare and subtract; no free summons at 1e18 |
| | new `Balance`, `GemsBalance`, `Spend`, `Adjust`, `SaveFields`, `ApplySave` | the exact store (server-only weak table per player) |
| `src/server/UpgradeService.luau` | `Buy` (`money.Value -= price`) | `MoneyService.Spend`; refused as "money" if the exact balance is short |
| `src/server/MarketService.luau` | `Purchase` (auras, trails) | `MoneyService.Spend` |
| `src/server/BoostService.luau` | `Purchase` (potions) | `MoneyService.Spend` |
| `src/server/AdminService.luau` | `/addmoney`, `/givemoney` | `MoneyService.Adjust`, reply shows exact digits |
| `src/server/PlayerData.luau` | load `apply` / save payload | `MoneyService.ApplySave` after Money and Gems are set; `SaveFields` adds `MoneyExact`, `GemsExact` |

### Server, unchanged (and why it is safe)

The exact store remembers the double it last wrote. Any other code that writes the leaderstat or the attribute (a value
that differs from that double) is taken as the new exact balance. So a direct set stays correct:
- `RebirthService.luau:101` `money.Value = 0`, `AdminService.luau:280` `/gems` set, `:567-568` the reset, `UpgradeService.luau:57` creation at 0.
- Rebirth (D7, done in phase 2, commit b6ccdac5): with LIVE on, `RebirthService` compares the exact balance
  (`MoneyService.Balance`) with the exact requirement, so a balance $1 short is refused; with LIVE off it still
  compares the shown double (`CanRebirth(level, money.Value)`).
- `SidekickService.luau:185` pre-check `(Gems) < cost`: only a fast refusal; `SpendGems` decides exactly.
- `UpgradeService.luau:92` `state().Money` (CanBuy, the buyable badge) reads the double: the badge only; `Buy` decides.
- `LeaderboardService.luau` `MoneyEarned` board: unchanged, log-scaled above 9e18 (owner-approved, 4.41).
- A path added later that does `money.Value -= x` keeps today's rounding for that one step (no worse than today).

### Client: unchanged (the client only displays)

`RacerUiController.luau:554-559, 1367-1368, 1451-1453, 1501` (HUD Money and Gems, count-up, gain pop), `ProgressionUi
.client.luau:292`, `MarketUi.client.luau:426`, `SummonPanels.luau:789`, `SidekickUi.client.luau:551`, `ArrivalState
.luau:21`, `UiFeedback.luau:171`, `PanelBand.luau:53`. They read `leaderstats.Money.Value` and the `Gems` attribute,
which keep their meaning (the nearest double) and are shown as short text ("$9.01Qa"). Known cosmetic quirk past 2^53:
the "+$X" gain pop is the difference of two doubles, so a $2 sale at 2^60 shows no pop (the Money is still paid).

## 5. Replication

Attributes and NumberValues are doubles, so the client keeps getting the nearest double, as today: no new remote. One
new attribute, `MoneyRoom` (the room left under the cap, for the sale preview, owner 2026-11-30), is set only while that
room is under 2^53, so normal play replicates nothing new. The exact value stays on the server (D2). If a panel ever needs every digit, add a `MoneyExact`
string attribute set beside the leaderstat (about 20 bytes per change), or send the exact gain in the existing payout
event for the "+$X" pop. Recommendation: neither now.

## 6. Leaderboard

Unchanged: `MoneyEarned` stays a double attribute and save field; the board stores it log-scaled above 9e18
(LeaderboardService `moneyScore`, about 13 significant digits shown). Making `MoneyEarned` exact would not change the
board's order or text (D6).

## 7. Performance

Measured offline (lune, `BigMoneyTests.bigmoney` metric `award_microseconds`): one award (add + nearest double) at a
1e29 balance costs a few microseconds; payouts happen a few times a second per player at most. The save grows by two
strings (about 40 bytes). No per-frame work; no new replication in normal play (`MoneyRoom` is set only near the cap, section 5).

## 8. Tests

- `src/server/ServerTest/BigMoneyTests.luau` (new):
  - `bigmoney`: the module against a decimal-string oracle: 3,000 random pairs up to 31 digits (carry and borrow chains
    included) for add, sub, compare, text and nearest double (`tonumber` of the text), 300 products, 2,000 whole
    doubles round-tripped, the ties-to-even cases, the scale rules, refusals, immutability, speed.
  - `bigmoney_service`: MoneyService with LIVE forced on (awards, sales, spends, cap, admin adjust, Gems, the stale-text
    rule, junk text) and through a PlayerData clone on an in-memory store: a LIVE save, an older build's save that
    keeps the text, a LIVE load after it; then with LIVE forced off: today's doubles and no save fields.
  - `bigmoney_live`: `rules_audit_arith` with LIVE forced on. `live_<scenario>` (with `:make`) runs data, save_records,
    economy, bag, gacha, shop_purchases or rules_audit_arith with LIVE on.
- `RulesAuditTests.luau`: the Money and Gems checks read the exact balance when LIVE is on (`Money.Balance`,
  `Money.GemsBalance`) and the leaderstat and attribute as written when it is off. Their amounts are unchanged. Reason:
  `money.Value - start == 1` at `start = 2^53` can never hold for a NumberValue (2^53 + 1 is not a double), so the checks
  as first written could not pass under any format that keeps a double leaderstat (D8).

Results (offline, both worlds): LIVE off, every scenario's counts are identical to before the change (data 158/0,
save_records 10/0, economy 12/0, bag 113/0, gacha 408/0 and 396/0, shop_purchases 51/2 (two pre-existing offline-mock
fails), rules_audit_arith 121/5 red). LIVE on: the same, except rules_audit_arith 126/0. Studio not run (offline-only
change; `bigmoney`, `bigmoney_service`, `bigmoney_live` are registered in Scenarios and run in Studio on demand through
`ServerTestOnly`; they are not in TestConfig's always-on list yet).

## 9. Rollout

1. Done: merged as a prototype with `LIVE = false` (0d39cb1b), no behaviour or save change.
2. Owner approves this design; record the rule (proposed text below) in design doc 4.41 / section 7 with the date.
3. Studio pass both worlds with LIVE forced on in a test place (bigmoney_service, bigmoney_live, data, gems, bag).
4. `BigMoney.LIVE = true` (owner 2026-11-30, set on the task branch; it ships in one release). While old servers drain, the stale-text rule covers players who move
   between builds. No store name change, no VERSION change.
5. After a week: check a few saved records of late players in the DataStore editor (`MoneyExact` present, matching).
6. Later (optional): retire the LIVE-off "nearest storable amount" sale path (dead while LIVE is on).

Where it stands (lead 2026-11-30): `LIVE = true` on the task branch `orch/full-audit/fa-bigmoney`. The branch does not
land until step 3, the Studio pass, is green.

The cap (owner 2026-11-30): the double 1e30 the game has always used (1000000000000000019884624838656 exactly), so no
save or value changes. A sale never pays $0 below the cap. At the cap a spare-copy sale (single, mass or Relic) goes
through and pays whatever fits under the cap, possibly $0, so a full bag can always be emptied; auto sell at the cap sells
the roll for $0 and the balance stays at the cap (owner 2026-11-30; replaces the lead's "refused, keeps its copies" of
the same day). With LIVE off, a sale past 2^53 goes through and pays the nearest storable amount, never $0 below the
cap (a sum that rounds back adds one storable step; owner 2026-11-30, 4.41); at the cap it pays what fits, as with LIVE
on. Every payout reports and counts what was paid, not its price (owner 2026-11-30, "count only what's paid"): an auto-sold roll's `SoldFor` is the money paid ($0 or the room left at the cap), with its own
`Sold` flag so the client still treats it as sold; a Relic sale returns what was paid; `MoneyEarned` adds only what was
paid. The Backpack's sale dialog and mass-sell bar show what a sale would pay: the server publishes the player attribute
`MoneyRoom`, the room left under the cap, only while it is under 2^53 (nil otherwise), and the client shows
`BagConfig.Payout(total, MoneyRoom)`.

Proposed rule text (for the owner): "Money and Gems are exact whole numbers up to the 1e30 cap. The save keeps
`MoneyExact` and `GemsExact` (decimal text) beside `Money` and `Gems` (their nearest doubles), additive, no VERSION bump;
the text is used only while its nearest double equals the stored number, so an older build's write wins. The client sees
the nearest double. A multiplier on a balance is read to 6 decimals and the product rounds down to whole dollars."

## 10. Owner decisions (with recommendations)

| # | Decision | Recommendation |
| --- | --- | --- |
| D1 | VERSION bump (20) or additive keys at 19 | **Additive, no bump**: a bump makes older servers read-only for these saves during the rollout |
| D2 | Send the exact value to the client | **No**: display is short text; the server decides every number |
| D3 | Save form: decimal string or `{ hi, lo }` | **Decimal string** (`{hi, lo}` with `lo < 2^32` stops at 3.9e25, under the 1e30 cap) |
| D4 | Rounding for a multiplier that is not whole | **6 decimals half up, then toward zero** (whole dollars, never a paid fraction) |
| D5 | Payout formula `floor(cash x multi)` | **Keep the double formula**: its relative error is 1e-16 and the result converts exactly; only the balance must be exact |
| D6 | Make `MoneyEarned` exact too | **No**: the board is log-scaled above 9e18; nothing a player sees changes |
| D7 | Exact rebirth requirement compare | **Phase 2**, done 2026-11-30 (commit b6ccdac5): exact compare while LIVE |
| D8 | Audit checks read the exact balance when LIVE (amounts unchanged) | **Yes**: as written they test the double, which cannot hold 2^53 + 1 |
| D9 | Turn LIVE on | after D1-D8 and a Studio pass |
| D10 | 4.41 "pays the nearest storable amount" sale rule | **Keep** as the rule for LIVE off; with LIVE on every sale pays exactly, so it no longer applies. At the cap a sale pays what fits either way (owner 2026-11-30) |
