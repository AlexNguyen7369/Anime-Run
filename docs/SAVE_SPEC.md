# Save

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/PlayerData.luau`, `src/server/MoneyService.luau`, `src/server/ServerTest/Scenarios.luau`,
`src/server/ServerTest/Phase2Tests.luau`, `src/server/ServerTest/RaceProgressTests.luau`,
`src/server/ServerTest/ShopPurchaseTests.luau`.

Related: `docs/GIFT_SPEC.md` (gift routes and the mailbox), `docs/WORLD2_SPEC.md` "Save" (per-world keys),
`docs/BOSS_EVENT_SPEC.md` (boss fields), `docs/SHOP_PURCHASES_SPEC.md` (receipts and codes).

"DD" below is `docs/GAME_DESIGN_REQUIREMENTS.md`. Code refs are repo-relative `path:line`.

IVS name kept: the owned-character list is saved as `Cars` (DD 7, DD:1069 "`Cars` (sorted owned character ids; the IVS
key name stays)"). Car = character everywhere below.

## 1. Store, keys and the session lock

DD 3 (DD:47): "Session-locked saves through `UpdateAsync`" (carried over from IVS, fixed).

### Store and keys

| Item | Value | Code |
|---|---|---|
| DataStore | `PlayerStats_v2` (v1 kept untouched) | `src/server/PlayerData.luau:41` |
| Key | `Player_<UserId>` | `src/server/PlayerData.luau:202-207` |
| Studio test key | `Test_<TestSaveKey>_<UserId>` when ReplicatedStorage attribute `TestSaveKey` is set in Studio | `src/server/PlayerData.luau:200-205` |
| `VERSION` | 22 (DD 4.52: 20 with `Ascension`, `AscensionPoints` and `RebirthBest`; 21 with `AscensionPerks`, owner 2026-12-16; 22 with `AudioSettings`, DD 4.58, owner 2026-12-23) | `src/server/PlayerData.luau:43` |

### Load (one `UpdateAsync` per attempt)

- `PlayerData.Load` reads and takes the lock in one `UpdateAsync`. The transform does not yield. It writes nothing but
  the lock (`src/server/PlayerData.luau:315-357`, `:325`).
- A `UpdateAsync` transform that returns nil writes nothing. The test store copies this (`Scenarios.luau:3290`).
- The lock is `Lock = { Id, At, Seq }`. `Id` is this server's `game.JobId`, or a GUID made once in Studio
  (`src/server/PlayerData.luau:119-128`). `At` is `os.time()`. `Seq` is the stored session number + 1 (`:325`).
- A lock held by another server that is younger than `LOCK_TIMEOUT` refuses the load (`:136-142`).
- A rejoin to the same server first waits for that key's queued or in-flight save (D-04; `:269-274`).
- A player who left while the load was in flight hands the lock back at once (`:358-377`).

| Number | Value | Status | Code |
|---|---|---|---|
| `LOCK_TIMEOUT` | 120 s: an older lock is dead and may be taken | **proposed** | `src/server/PlayerData.luau:55` |
| `LOAD_RETRIES` | 3 attempts in total on store errors | **proposed** | `:56` |
| `LOAD_RETRY_WAIT` | 2 s; a store error waits attempt x 2 s | **proposed** | `:57`, `:349-355` |
| `LOCK_WAIT` | = `LOCK_TIMEOUT` (120 s) of retrying a held lock | **proposed** | `:58`, `:337-348` |
| `LOCK_STEADY_TRIES` | 3 tries `LOAD_RETRY_WAIT` apart, then the wait doubles (D-08) | **proposed** | `:63`, `:343-347` |
| `LOCK_MAX_WAIT` | 30 s, longest single wait; the last wait is cut to what is left | **proposed** | `:64` |

The lock numbers (120 / 3 / 2) are pinned by `Scenarios.luau:4272-4276`, written from an IVS brief of 2026-10-12.
No DD line gives them.

### Save (one `UpdateAsync`)

- `save` builds the payload (section 2), then one `UpdateAsync` merges it into the stored record
  (`src/server/PlayerData.luau:542-686`).
- It never writes while `DataFailed` is set or before `DataLoaded` (a release save of a frozen travelling player is the
  one exception) (`:546-551`).
- Refused when another server holds a live lock, or when the record belongs to a newer session another server started
  (D-03; `:95-103`, `:631`). A refused save writes nothing.
- The merge starts from the stored record, so keys this build does not know are kept (`:643-646`). Ids this build does
  not know in `Boosts`, `ActiveBoosts`, `OwnedAuras`, `OwnedTrails` and `RaceBestTimes` are carried over (D-02;
  `:468-537`). Then the world fold (section 2c), the gift merge (section 2d), the dropped keys (section 4) and the gift
  prune run (`:647-655`).
- A normal save keeps the lock (`Lock.At` = now). A release save (leave, shutdown, world travel) writes no lock
  (`:635`).
- Potions added while the `UpdateAsync` yielded are kept (`:669-678`).

### When it saves

| Trigger | Code |
|---|---|
| Autosave: each player once per `AUTOSAVE_SECONDS` = 60 s (**proposed**), spread over the interval | `src/server/PlayerData.luau:45`, `:863-877` |
| Leave: one release save per player, after the leave hooks start (D-01, D-11) | `:820-839` |
| Shutdown: `BindToClose` releases every player and waits up to 27 s (**proposed**) for the queue | `:852-862` |
| Load with a non-empty `GiftMailbox`: a save claims the gifts | `:406-410` |
| Robux receipt or boss credit: saved before `PurchaseGranted` | `src/server/ShopService.luau:66-71`, `:147-178` |
| Gift receipt for a recipient in this server | `src/server/GiftService.luau:330-334` |
| World travel: a release save of the frozen player, then a lock retake if the trip fails | `src/server/WorldTravel.luau:38-46` |

- Saves of one key run one at a time in a queue keyed by the save key, not the Player (D-04; `:72-75`, `:692-703`).
- A release save hit by a store error is tried again `RELEASE_RETRIES` = 3 times, waiting 1, 2, 4 s
  (`RELEASE_RETRY_WAIT` = 1; both **proposed**; D-06; `:65-68`, `:713-730`).
- A normal save for a player whose release save ran and who has left writes nothing (D-07; `:709-712`).

### Session bookkeeping (D-03)

DD 7 (DD:1079): "Session bookkeeping (owner 2026-11-29, option a, no VERSION bump; the save is at VERSION 19 today):
`SessionSeq` (top level) and `Lock = { ..., Seq }` number each session that takes the lock; a save from an older
session that another server has since started is refused. Old saves read `SessionSeq` as 0; servers on an older build
keep the field."

- The stored session number is `max(SessionSeq, Lock.Seq)`; junk reads as 0 (`src/server/PlayerData.luau:84-93`).
- Each save writes `SessionSeq = max(stored, mine)` (`:657-659`).
- A server remembers the highest number its own loads took per key, so its own newer session is not refused
  (`:82`, `:396-402`, `:101-102`).

## 2. Saved keys

DD 7 (DD:1067-1078) lists the keys; the shipped list is the rule (CORE-11). "Unknown ids are kept. Stamina is never
saved. Pass ownership is never saved: Roblox owns it." The payload is built at `src/server/PlayerData.luau:567-623`.
Load applies them at `:276-306` (each service's `Apply`); save reads them at `:556-566` (each service's `Snapshot`).
"Default" is what a save without the key loads as.

| Key | Type | Default | Read (load) | Written (save) |
|---|---|---|---|---|
| `Money` | whole number, 0 to 1e30 (the nearest double of the exact balance) | 0 | `PlayerData.luau:277` | `PlayerData.luau:568` |
| `Gems` | whole number, 0 to 1e30 (the nearest double of the exact balance) | 0 | `:278` | `:569` |
| `MoneyExact`, `GemsExact` | decimal text of the exact balance, 0 to the cap (DD 7, DD:1078; DD 4.41) | none: the balance is the stored number | `:279`, `MoneyService.luau:181-205` (used only while its nearest double equals the stored `Money` / `Gems`) | `:620-623`, `MoneyService.luau:168-176` (only while `BigMoney.LIVE`, on since 2026-11-30) |
| `BossCredit` | whole number, 0 to 1e9 | 0 | `:280` | `:570` |
| `LastBossTeam` | string of comma ids, at most 200 chars | `""` | `:281-284` | `:571` |
| `Sidekicks` | array of rows `{ Id, Entry, ... }`, unique `Entry` | `{}` | `SidekickService.luau:354-373`, `:406-427` | `SidekickService.luau:429-443` |
| `CharacterGear` | `{ [characterId] = Entry }` | `{}` | `SidekickService.luau:376-395` | same |
| `SidekickAutoSell` | `{ [rarity] = true }` | `{}` | `SidekickService.luau:409-416` | same |
| `SidekickFreeUsed` | boolean | false | `SidekickService.luau:421` | same |
| `SidekickPity`, `SidekickLegendaryPity` | whole number | 0 | `SidekickService.luau:422-423` | same |
| `Relics` | array of rows, as `Sidekicks` | `{}` | `RelicService.luau:181-187` | `RelicService.luau:189-196` |
| `RelicGear` | `{ [characterId] = Entry }` | `{}` | same | same |
| `Cars` | sorted array of owned character ids (strings, at most 64 chars, never `starter`) | `{}` (the starter choice runs) | `GachaService.luau:1066-1079` | `GachaService.luau:1012-1020`, `:1046` |
| `Copies` | `{ [id] = n }`, only owned ids, n > 0 | `{}` | `GachaService.luau:1080-1087` | `GachaService.luau:1021-1027` |
| `Team` | array of up to 3 ids (`StaminaConfig.TEAM_SIZE`), owned, catalog ids, no Kami | `{ "starter" }` | `GachaService.luau:1097-1117` | `GachaService.luau:1036-1044` |
| `Equipped` | id, = `Team[1]` (kept for old readers) | from `Team` | `GachaService.luau:1101` (pre-13 saves) | `GachaService.luau:1049` |
| `Rolls` | whole number, 0 to 1e9 | 0 | `GachaService.luau:1118` | `GachaService.luau:1051` |
| `StatAlloc` | `{ Speed, Money, Luck, Stamina = n }` | all 0 | `GachaService.luau:1126-1145` | `GachaService.luau:1052` |
| `AutoSell` | boolean | false; a brand new save: true (DD 4.41) | `GachaService.luau:1119-1124` | `GachaService.luau:1053` |
| `AutoSellChance` | number or nil | nil; a brand new save: `BagConfig.NEW_SAVE_CHANCE` = 1 | same | `GachaService.luau:1054` |
| `Upgrades` | sorted array of upgrade tile ids | `{}` | `UpgradeService.luau:248-267` | `UpgradeService.luau:230-244` |
| `BestTrack` | whole number | 0 | `UpgradeService.luau:268` | `UpgradeService.luau:241` |
| `TurboCount` | whole number | `Rolls % BASE_TURBO.Every` | `UpgradeService.luau:269-273` | `UpgradeService.luau:242` |
| `RebirthLevel` | whole number >= 0 | 0 | `RebirthService.luau:48-55` | `PlayerData.luau:592` |
| `Ascension` | whole number, 0 to `AscensionConfig.MAX_RANK` (DD 4.52) | 0 | `AscensionService.Apply` (from `RebirthService.Apply`) | `AscensionService.Snapshot` |
| `AscensionPoints` | whole number >= 0 (DD 4.52) | 0 | same | same |
| `RebirthBest` | whole number >= 0, never below `RebirthLevel` (DD 4.52) | the saved `RebirthLevel` | same | same |
| `AscensionPerks` | `{ Spent, Owned = { [perkId] = count } }` (DD 4.52 perk list, `docs/ASCENSION_SPEC.md` 11.2) | `{ Spent = 0, Owned = {} }` | `AscensionService.ApplyPerks` (before `MarketService.Apply`) | `AscensionService.PerksSnapshot` |
| `Boosts` | `{ [potionId] = count }`, 0 to 1,000,000, plus category aliases = tier I | all 0 | `BoostService.luau:45-65` | `BoostService.luau:67-85` |
| `ActiveBoosts` | `{ [potionId] = untilTime }`, only unexpired | `{}` | same | same |
| `DailyStreak` | whole number, 0 to 7 (`#DailyLoginConfig.Rewards`) | 0 | `DailyLoginService.luau:36-45` | `DailyLoginService.luau:47-56` |
| `DailyLast` | day number | -1 | same (`:16-21`) | same |
| `QuestDailyKey`, `QuestWeeklyKey` | period key number | the current period | `QuestService.luau:77-78` | `QuestService.luau:86-97` |
| `QuestDaily`, `QuestWeekly`, `QuestDailyClaimed`, `QuestWeeklyClaimed` | `{ [questId] = n }` | `{}` | `QuestService.luau:79-82` (`:14-24`) | same |
| `OwnedAuras`, `OwnedTrails` | array of ids, one entry per copy (at most 3) | `{}` | `MarketService.luau:48-61` | `MarketService.luau:33-46` |
| `SlotItems` | `{ [1..3] = { Aura?, Trail? } }` | empty slots | `MarketService.luau:62-69`, `MarketConfig.luau:174-178` | `MarketService.luau:34-40` |
| `MoneyEarned` | whole number, 0 to 1e30 | 0 | `PlayerData.luau:301` | `:610` |
| `DuelWins` | whole number, 0 to 1e9 | 0 | `:302` | `:611` |
| `Receipts`, `Codes` | section 2a | `{}` | `ShopService.luau:111-132` | `ShopService.luau:134-142` |
| `Checkpoint` | whole number >= 1 (DD 4.15) | 1 | `PlayerData.luau:303` | `:614` |
| `RaceBestTimes` | section 2b | `{}` | `RaceTimeService.luau:37-53` | `RaceTimeService.luau:55-61` |
| `OfflineAt` | `os.time()` of the save | none | never read | `PlayerData.luau:617` |
| `AudioSettings` | `{ Master, Music, Sfx, Ambience` (0-1, step 0.05), `Muted` (bool), `RollSounds` ("All"/"Rare+") `}` (DD 4.58, `docs/AUDIO_SPEC.md` 6) | `{ 1, 0.7, 1, 1, false, "All" }` (placeholder) | `AudioSettingsService.Apply` (`src/server/AudioSettingsService.luau:24`, called from `src/server/PlayerData.luau:289`) | `AudioSettingsService.Snapshot` (`src/server/AudioSettingsService.luau:30`, called from `src/server/PlayerData.luau:599`) |
| `Version` | 22 | missing = old | `:381`, `:213` | `:618` |
| `Worlds` | section 2c | none | `WorldSave.luau:30-50` | `WorldSave.luau:59-83` |
| `GiftMailbox`, `GiftReceipts` | section 2d | `{}` | `PlayerData.luau:300`, `:408` | `:649`, `:655` |
| `Lock`, `SessionSeq` | section 1 | none | `:88-93` | `:635`, `:656-659` |

Not saved: stamina (DD 7), pass ownership (DD 7; `PassService` sets `Pass_<id>` each join), Kami (DD 4.13, session
only; `GachaService.luau:1038`), `World1BestTrack` (a read-only mirror, `PlayerData.luau:393-395`).

Caps: Money and MoneyEarned at `MAX_MONEY` = 1e30 (`PlayerData.luau:44`, `MoneyService.luau:18`; the code comment
says "owner 2026-10-27", no DD line, so **proposed**). Counts at 1e9 (`PlayerData.luau:51`; **proposed**).

### 2a. Shop receipts and codes (VERSION 9)

- `Receipts`: array of Robux purchase ids granted, oldest first, at most `MAX_RECEIPTS` = 100 (**proposed**)
  (`src/server/ShopService.luau:18`, `:115-124`). The oldest drops when a new one is added (`:147-154`).
- A receipt id is recorded, the grant made and the save written before `PurchaseGranted`. A failed save keeps both and
  answers `NotProcessedYet`; Roblox's retry is answered by a new save (`ShopService.luau:144-178`, `:275-294`).
- `Codes`: sorted array of redeemed codes, upper case (`ShopService.luau:125-131`, `:136-141`, `:408`).
- Gift purchases do not use `Receipts`: the buyer's route is in `GiftRoutes_v1` (`docs/GIFT_SPEC.md`).
- Details of products and codes: `docs/SHOP_PURCHASES_SPEC.md`.

### 2b. RaceBestTimes (VERSION 11)

- `{ ["<track number>"] = seconds }`: each a positive finite time; anything else is dropped on load
  (`src/server/RaceTimeService.luau:20-22`, `:37-53`). Older saves load and save `{}`.
- Track numbers this build does not know are carried over on save (`src/server/PlayerData.luau:516-536`).
- Per world: World 2 keeps its own under `Worlds.W2` (section 2c).

### 2c. Per-world keys (DD 4.47)

DD 4.47: "Per world: `BestTrack`, `Checkpoint`, `RaceBestTimes` (World 2 saves them under `Worlds.W2`; World 1's
layout is unchanged) and the team." DD 7 (DD:1074-1075): World 2's own keys under `Worlds.W2` are `BestTrack`,
`Checkpoint`, `RaceBestTimes`, `Team`, `Equipped`, `Awakening`, `Welcomed`.

- World 1 keeps them at the top level; World n keeps them in `Worlds["W<n>"]` (`src/shared/WorldConfig.luau:19`,
  `:47-49`; `src/shared/WorldSave.luau:9-16`).
- `WorldSave.View` swaps them in on load; `WorldSave.Fold` moves them back on save and keeps the other worlds and
  unknown keys of `Worlds.W2` (`src/shared/WorldSave.luau:30-83`). `Welcomed` is one-way: once true it stays.
- First entry and the `keep` rule while being sent back: `docs/WORLD2_SPEC.md` "Save".

### 2d. Gift fields (VERSION 10)

- `GiftMailbox`: `{ [purchaseId] = { Grants, At, ... } }` written into the recipient's record by
  `PlayerData.EnqueueGift`, which touches no other field and not the lock (`src/server/PlayerData.luau:414-445`).
- `GiftReceipts`: `{ [purchaseId] = true }` for each mailbox entry already applied (`src/server/GiftMailbox.luau:22-47`).
- A claimed entry and its receipt are pruned together `GIFT_TOMBSTONE_DAYS` = 90 days (**proposed**) after `At`
  (`src/server/PlayerData.luau:50`, `:447-466`).
- Full rules: `docs/GIFT_SPEC.md`.

## 3. Money, MoneyEarned and DuelWins

- Money is server-only; `leaderstats.Money` is a NumberValue so it can pass 9.2e18 (`src/server/MoneyService.luau:25-47`).
- Exact big Money and Gems (DD 4.41 and DD 7, DD:1078, owner 2026-11-30): with `BigMoney.LIVE` on
  (`src/shared/BigMoney.luau:18`) the server keeps the exact whole balances up to the cap; the leaderstat and the
  `Gems` attribute show their nearest doubles, and the save adds `MoneyExact` / `GemsExact` (section 2).
- `MoneyService.Award` adds whole dollars of at least $1; nothing while the player is travelling. At the cap it pays
  what fits, possibly $0 (DD 4.41) (`src/server/MoneyService.luau:216-252`).
- `MoneyEarned` (lifetime Money earned): every award adds what it paid, spending never lowers it
  (`src/server/MoneyService.luau:235`, `:250`). It is saved; no live board reads it (DD 4.16 removed the leaderboards; board
  data stores are left untouched, `docs/LEADERBOARD_SPEC.md`).
- Gems: `MoneyService.AddGems` / `SpendGems` (`src/server/MoneyService.luau:255-290`).
- Rebirth resets Money (DD 3, DD:46; DD 4.14, DD:215; `src/server/RebirthService.luau:104`). The rebirth level,
  characters, upgrades, `MoneyEarned` and `DuelWins` survive (`Phase2Tests.luau:1116-1117`).
- `DuelWins`: +1 for a duel winner (`src/server/DuelService.luau:140`; rules in `docs/DUEL_SPEC.md`).


## 4. Versions and migrations

A record with no `Version` counts as old (`src/server/PlayerData.luau:210-213`). Every older version still loads.

| Version | Change | Migration on load |
|---|---|---|
| 7 and older | Market, rebirth, potions, daily login, Level / XP (`Scenarios.luau:3185-3186`) | `Level` / `XP` kept unread (DD 4.14, DD:218) |
| 3 and older | no upgrade tiles | `TurboCount` = `Rolls % BASE_TURBO.Every` (`UpgradeService.luau:269-272`) |
| early | `Cars` as a map `{ [id] = count or true }` | read as an array of owned ids (`GachaService.luau:1066-1079`) |
| 8 | session lock, `MoneyEarned`, `DuelWins` | 0 |
| 9 | `Receipts`, `Codes` | `{}` (`PlayerData.luau:299`) |
| 10 | `GiftMailbox`, `GiftReceipts` | `{}` |
| 11 | `RaceBestTimes` | `{}` |
| 12 | `Copies` (and `Showcase`, dropped at 19) | no copies |
| 13 | `Team` of up to 3 | a single `Equipped` becomes a Team of one (`GachaService.luau:1099-1101`) |
| 14 | `Gems` (DD 4.35) | 0 |
| 15 | `Sidekicks`, `CharacterGear`, `SidekickAutoSell`, `SidekickFreeUsed` (DD 4.36) | empty, free summon unused |
| 16 | `Relics`, `RelicGear` (DD 4.38) | empty |
| 17 | `SidekickPity`, `SidekickLegendaryPity` | 0 |
| 18 | `BossCredit` (`docs/BOSS_EVENT_SPEC.md` "Paid spawn") | 0 |
| 19 | Dojos removed (DD 4.43): workshop refund, drop `WorkshopLevel`, `WorkshopStat`, `Showcase` | below |
| 20 | `Ascension`, `AscensionPoints`, `RebirthBest` (DD 4.52, `docs/ASCENSION_SPEC.md` section 3) | 0, 0 and the saved `RebirthLevel`; shared across worlds (top level, never folded) |
| 21 | `AscensionPerks` (DD 4.52 perk list, owner 2026-12-16; `docs/ASCENSION_SPEC.md` 11.2) | empty (`Spent` 0, nothing owned); shared across worlds (top level, never folded) |
| 22 | `AudioSettings = { Master, Music, Sfx, Ambience, Muted, RollSounds }` (DD 4.58, owner 2026-12-23; `docs/AUDIO_SPEC.md` 6) | defaults 1 / 0.7 / 1 / 1, `false`, `"All"` (placeholder); numbers clamped to 0-1 and rounded to 0.05 on load and on set; shared across worlds (top level, never folded) |

The list is from `src/server/PlayerData.luau:43-44` and `Scenarios.luau:3196`.

VERSION 19 (DD 4.43, DD:613, fixed): "at the first load after the change, a save with `WorkshopLevel` above 1 gets
Money += the sum of `PayoutCurve.Cost(500, level - 1)` for levels 2 to `WorkshopLevel` (level 5 = 10,336,500), once.
The save goes from VERSION 18 to 19; `WorkshopLevel`, `WorkshopStat` and `Showcase` are dropped at the next save."

- Refund: `src/server/PlayerData.luau:212-222`, added at `:277`. Levels are clamped to 1..10 (10 was the removed
  `WorkshopConfig.MAX_LEVEL`).
- Drop: `DROPPED_KEYS` (`:46-49`), removed at each save (`:652-654`).

Migrations with no version bump:

- `Speed`: no longer written; old saves keep it, never read (DD 4.13, DD:193; DD 7, DD:1076).
- `EquippedAura` / `EquippedTrail` move to `SlotItems` slot 1 (`src/shared/MarketConfig.luau:174-178`); the old keys
  stay unread (`PlayerData.luau:46-47`).
- Potion category aliases (`Luck`, `Money`, ...) read as tier I and are written again as tier I copies
  (`BoostService.luau:49-57`, `:77-83`).
- `StatAlloc` over the earned points is trimmed: Stamina, Money, Luck, then Speed (`GachaService.luau:1058`, `:1131-1142`).
  `StatAlloc.Workshop` (retired 4.19) is never read (`GachaConfig.luau:17`).
- `LastBossTeam` and session bookkeeping are additive with no bump (DD 7; `BOSS_EVENT_SPEC` "Saved team").
- `MoneyExact` / `GemsExact` are additive with no bump (DD 7, DD:1078, owner 2026-11-30): a save without them loads
  from `Money` / `Gems`; an older build keeps them but writes `Money` alone, so the text no longer matches its double
  and the number wins (`src/server/MoneyService.luau:178-187`). A load that adds the VERSION 19 workshop refund
  ignores the text (`PlayerData.luau:279`).
- A World 2 `Team` of 4 keeps its first 3 valid ids (`docs/WORLD2_SPEC.md` "Save"; `GachaService.luau:1097-1112`).

## 5. Failed, read-only and missing store

| Case | Rule | Code |
|---|---|---|
| Load fails (store errors, lock never freed, an `Apply` errors) | `DataFailed`; never written; a live player is kicked with `FAIL_KICK` "Your data could not load. Please rejoin." Studio plays on unsaved. | `src/server/PlayerData.luau:59`, `:252-261`, `:378-380`, `:386-392` |
| Read-only session (D-09) | Section below | `:381-385`, `:637-642`, `:663-667`; `src/client/ReadOnlyNotice.client.luau` |
| No save store (D-10) | Section below | `:262-267` |

### Read-only session (D-09)

DD 7 (DD:1080-1082): "when the save was written by a newer VERSION than this server's, the player plays read-only as
before and sees a notice at once that stays until they leave: "This server runs an older version. Your progress here
will not be saved. Rejoin to play on the latest version." (wording **proposed**)."

- The code plays the save and sets `DataReadOnly` (`src/server/PlayerData.luau:381-385`), before `DataLoaded`. Each
  save then moves only the lock and keeps every stored field (`:637-642`, `:663-667`).
- `Client/ReadOnlyNotice` shows the notice while `DataReadOnly` is set: a plate at the top centre with the DD wording
  (**proposed**), `DisplayOrder` 63 (**proposed**) over every panel and popup, never taking a click
  (`src/client/ReadOnlyNotice.client.luau:1-14`). Plate size 720 x 64 px and its place are **proposed**
  (placeholders, `:15-16`).

### No save store (D-10)

DD 7 (DD:1083-1084): "when the save store cannot be opened at all, the player is kicked with the same message as a
failed load (`PlayerData.FAIL_KICK`); nobody plays a session that cannot be saved."

- When `getStore()` returns nil, `Load` goes through `failed()`: `DataFailed` and the `FAIL_KICK` kick
  (`src/server/PlayerData.luau:262-267`, `:252-261`). Test seams: `SetStore(false)` (no store can be opened) and
  `SetKick(fn)` (`:146-161`).

### /newplayer

`PlayerData.ResetToNew` replaces the record with only `GiftMailbox`, `GiftReceipts` and `SessionSeq`, leaves no lock and
blocks every later save of the session (`src/server/PlayerData.luau:744-778`). DD 4.13 (DD:202): "Only pending gifts
and their receipts stay, so a paid gift is not lost or paid twice."

## 6. Test harness saves

DD 4.24 (DD:354) "Harness saves": a test harness never writes a real save. `PlayerData.IsolateForTests` (Studio only)
moves the session's saves to `ShadowStore`, an in-memory copy read once and never written back, with no way back
(`src/server/PlayerData.luau:178-195`). `SetStore(nil)` returns to that copy, never to the DataStore (`:149-156`).


## Open

- Fixed (commit c4bc1f5c): D-09 (owner 2026-11-30, DD 7, DD:1080-1082). The load sets `DataReadOnly` before
  `DataLoaded` (`src/server/PlayerData.luau:381-385`) and `Client/ReadOnlyNotice` shows the notice at once until the
  player leaves (`src/client/ReadOnlyNotice.client.luau:1-14`); tests `read_only_load_tells_the_player`
  (`src/server/ServerTest/Scenarios.luau:4795`) and `ui_data_read_only_notice_shown` (`src/client/UiTest/UiAuditUi.luau:999`).
- Fixed (commit c4bc1f5c): D-10 (owner 2026-11-30, DD 7, DD:1083-1084). A nil `getStore()` goes through `failed()`:
  `DataFailed` and the `FAIL_KICK` kick (`src/server/PlayerData.luau:262-267`, `:252-261`); test
  `no_store_kicks_like_a_failed_load` (`src/server/ServerTest/Scenarios.luau:4822`).
- Question (no ruling): DD 7 "Unknown ids are kept". Ownership lists keep unknown ids, but `Team` drops ids the catalog
  does not know (`src/server/GachaService.luau:1106`) and `SlotItems` drops items that do not exist
  (`src/shared/MarketConfig.luau:185`), so a rollback unequips them (ownership stays). Does the rule cover
  equipped lists?
- Question (no ruling): `OfflineAt` is written on every save (`src/server/PlayerData.luau:617`) and read nowhere; the
  offline double is retired (`docs/OFFLINE_DOUBLE_SPEC.md`). DD 7 lists the key, so it stays.
