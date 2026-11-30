# Save

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.

Cited by: `src/server/PlayerData.luau`, `src/server/MoneyService.luau`, `src/server/ServerTest/Scenarios.luau`,
`src/server/ServerTest/Phase2Tests.luau`, `src/server/ServerTest/RaceProgressTests.luau`,
`src/server/ServerTest/ShopPurchaseTests.luau`.

Related: `docs/GIFT_SPEC.md` (gift routes and the mailbox), `docs/WORLD2_SPEC.md` "Save" (per-world keys),
`docs/BOSS_EVENT_SPEC.md` (boss fields), `docs/SHOP_PURCHASES_SPEC.md` (receipts and codes).

"DD" below is `docs/GAME_DESIGN_REQUIREMENTS.md`. Code refs are repo-relative `path:line`.

IVS name kept: the owned-character list is saved as `Cars` (DD 7, DD:1049 "`Cars` (sorted owned character ids; the IVS
key name stays)"). Car = character everywhere below.

## 1. Store, keys and the session lock

DD 3 (DD:47): "Session-locked saves through `UpdateAsync`" (carried over from IVS, fixed).

### Store and keys

| Item | Value | Code |
|---|---|---|
| DataStore | `PlayerStats_v2` (v1 kept untouched) | `src/server/PlayerData.luau:40` |
| Key | `Player_<UserId>` | `src/server/PlayerData.luau:185-190` |
| Studio test key | `Test_<TestSaveKey>_<UserId>` when ReplicatedStorage attribute `TestSaveKey` is set in Studio | `src/server/PlayerData.luau:183-188` |
| `VERSION` | 19 (fixed: DD:1047 "Save (`PlayerData` VERSION 19; the shipped list is the rule, CORE-11") | `src/server/PlayerData.luau:41` |

### Load (one `UpdateAsync` per attempt)

- `PlayerData.Load` reads and takes the lock in one `UpdateAsync`. The transform does not yield. It writes nothing but
  the lock (`src/server/PlayerData.luau:283-325`, `:293`).
- A `UpdateAsync` transform that returns nil writes nothing. The test store copies this (`Scenarios.luau:3197`).
- The lock is `Lock = { Id, At, Seq }`. `Id` is this server's `game.JobId`, or a GUID made once in Studio
  (`src/server/PlayerData.luau:118-127`). `At` is `os.time()`. `Seq` is the stored session number + 1 (`:293`).
- A lock held by another server that is younger than `LOCK_TIMEOUT` refuses the load (`:135-141`).
- A rejoin to the same server first waits for that key's queued or in-flight save (D-04; `:240-245`).
- A player who left while the load was in flight hands the lock back at once (`:326-345`).

| Number | Value | Status | Code |
|---|---|---|---|
| `LOCK_TIMEOUT` | 120 s: an older lock is dead and may be taken | **proposed** | `src/server/PlayerData.luau:54` |
| `LOAD_RETRIES` | 3 attempts in total on store errors | **proposed** | `:55` |
| `LOAD_RETRY_WAIT` | 2 s; a store error waits attempt x 2 s | **proposed** | `:56`, `:317-323` |
| `LOCK_WAIT` | = `LOCK_TIMEOUT` (120 s) of retrying a held lock | **proposed** | `:57`, `:305-316` |
| `LOCK_STEADY_TRIES` | 3 tries `LOAD_RETRY_WAIT` apart, then the wait doubles (D-08) | **proposed** | `:62`, `:311-315` |
| `LOCK_MAX_WAIT` | 30 s, longest single wait; the last wait is cut to what is left | **proposed** | `:63` |

The lock numbers (120 / 3 / 2) are pinned by `Scenarios.luau:4179-4183`, written from an IVS brief of 2026-10-12.
No DD line gives them.

### Save (one `UpdateAsync`)

- `save` builds the payload (section 2), then one `UpdateAsync` merges it into the stored record
  (`src/server/PlayerData.luau:518-653`).
- It never writes while `DataFailed` is set or before `DataLoaded` (a release save of a frozen travelling player is the
  one exception) (`:522-527`).
- Refused when another server holds a live lock, or when the record belongs to a newer session another server started
  (D-03; `:94-102`, `:598`). A refused save writes nothing.
- The merge starts from the stored record, so keys this build does not know are kept (`:610-613`). Ids this build does
  not know in `Boosts`, `ActiveBoosts`, `OwnedAuras`, `OwnedTrails` and `RaceBestTimes` are carried over (D-02;
  `:444-513`). Then the world fold (section 2c), the gift merge (section 2d), the dropped keys (section 4) and the gift
  prune run (`:614-622`).
- A normal save keeps the lock (`Lock.At` = now). A release save (leave, shutdown, world travel) writes no lock
  (`:602`).
- Potions added while the `UpdateAsync` yielded are kept (`:636-645`).

### When it saves

| Trigger | Code |
|---|---|
| Autosave: each player once per `AUTOSAVE_SECONDS` = 60 s (**proposed**), spread over the interval | `src/server/PlayerData.luau:44`, `:830-844` |
| Leave: one release save per player, after the leave hooks start (D-01, D-11) | `:787-806` |
| Shutdown: `BindToClose` releases every player and waits up to 27 s (**proposed**) for the queue | `:819-829` |
| Load with a non-empty `GiftMailbox`: a save claims the gifts | `:382-386` |
| Robux receipt or boss credit: saved before `PurchaseGranted` | `src/server/ShopService.luau:55-60`, `:136-167` |
| Gift receipt for a recipient in this server | `src/server/GiftService.luau:318-322` |
| World travel: a release save of the frozen player, then a lock retake if the trip fails | `src/server/WorldTravel.luau:37-45` |

- Saves of one key run one at a time in a queue keyed by the save key, not the Player (D-04; `:71-74`, `:659-670`).
- A release save hit by a store error is tried again `RELEASE_RETRIES` = 3 times, waiting 1, 2, 4 s
  (`RELEASE_RETRY_WAIT` = 1; both **proposed**; D-06; `:64-67`, `:680-697`).
- A normal save for a player whose release save ran and who has left writes nothing (D-07; `:676-679`).

### Session bookkeeping (D-03)

DD 7 (DD:1059): "Session bookkeeping (owner 2026-11-29, option a, no VERSION bump; the save is at VERSION 19 today):
`SessionSeq` (top level) and `Lock = { ..., Seq }` number each session that takes the lock; a save from an older
session that another server has since started is refused. Old saves read `SessionSeq` as 0; servers on an older build
keep the field."

- The stored session number is `max(SessionSeq, Lock.Seq)`; junk reads as 0 (`src/server/PlayerData.luau:83-92`).
- Each save writes `SessionSeq = max(stored, mine)` (`:624-626`).
- A server remembers the highest number its own loads took per key, so its own newer session is not refused
  (`:81`, `:372-378`, `:100-101`).

## 2. Saved keys

DD 7 (DD:1047-1056) lists the keys; the shipped list is the rule (CORE-11). "Unknown ids are kept. Stamina is never
saved. Pass ownership is never saved: Roblox owns it." The payload is built at `src/server/PlayerData.luau:542-590`.
Load applies them at `:247-274` (each service's `Apply`); save reads them at `:532-541` (each service's `Snapshot`).
"Default" is what a save without the key loads as.

| Key | Type | Default | Read (load) | Written (save) |
|---|---|---|---|---|
| `Money` | whole number, 0 to 1e30 | 0 | `PlayerData.luau:248` | `PlayerData.luau:543` |
| `Gems` | whole number, 0 to 1e30 | 0 | `:249` | `:544` |
| `BossCredit` | whole number, 0 to 1e9 | 0 | `:250` | `:545` |
| `LastBossTeam` | string of comma ids, at most 200 chars | `""` | `:252-255` | `:546` |
| `Sidekicks` | array of rows `{ Id, Entry, ... }`, unique `Entry` | `{}` | `SidekickService.luau:337-356`, `:389-410` | `SidekickService.luau:412-426` |
| `CharacterGear` | `{ [characterId] = Entry }` | `{}` | `SidekickService.luau:359-378` | same |
| `SidekickAutoSell` | `{ [rarity] = true }` | `{}` | `SidekickService.luau:392-399` | same |
| `SidekickFreeUsed` | boolean | false | `SidekickService.luau:404` | same |
| `SidekickPity`, `SidekickLegendaryPity` | whole number | 0 | `SidekickService.luau:405-406` | same |
| `Relics` | array of rows, as `Sidekicks` | `{}` | `RelicService.luau:172-178` | `RelicService.luau:180-187` |
| `RelicGear` | `{ [characterId] = Entry }` | `{}` | same | same |
| `Cars` | sorted array of owned character ids (strings, at most 64 chars, never `starter`) | `{}` (the starter choice runs) | `GachaService.luau:974-987` | `GachaService.luau:920-928`, `:954` |
| `Copies` | `{ [id] = n }`, only owned ids, n > 0 | `{}` | `GachaService.luau:988-995` | `GachaService.luau:929-935` |
| `Team` | array of up to 3 ids (`StaminaConfig.TEAM_SIZE`), owned, catalog ids, no Kami | `{ "starter" }` | `GachaService.luau:1005-1025` | `GachaService.luau:944-952` |
| `Equipped` | id, = `Team[1]` (kept for old readers) | from `Team` | `GachaService.luau:1009` (pre-13 saves) | `GachaService.luau:957` |
| `Rolls` | whole number, 0 to 1e9 | 0 | `GachaService.luau:1026` | `GachaService.luau:959` |
| `StatAlloc` | `{ Speed, Money, Luck, Stamina = n }` | all 0 | `GachaService.luau:1034-1053` | `GachaService.luau:960` |
| `AutoSell` | boolean | false; a brand new save: true (DD 4.41) | `GachaService.luau:1027-1032` | `GachaService.luau:961` |
| `AutoSellChance` | number or nil | nil; a brand new save: `BagConfig.NEW_SAVE_CHANCE` = 1 | same | `GachaService.luau:962` |
| `Upgrades` | sorted array of upgrade tile ids | `{}` | `UpgradeService.luau:234-253` | `UpgradeService.luau:216-230` |
| `BestTrack` | whole number | 0 | `UpgradeService.luau:254` | `UpgradeService.luau:227` |
| `TurboCount` | whole number | `Rolls % BASE_TURBO.Every` | `UpgradeService.luau:255-259` | `UpgradeService.luau:228` |
| `RebirthLevel` | whole number >= 0 | 0 | `RebirthService.luau:46-52` | `PlayerData.luau:567` |
| `Boosts` | `{ [potionId] = count }`, 0 to 1,000,000, plus category aliases = tier I | all 0 | `BoostService.luau:43-63` | `BoostService.luau:65-83` |
| `ActiveBoosts` | `{ [potionId] = untilTime }`, only unexpired | `{}` | same | same |
| `DailyStreak` | whole number, 0 to 7 (`#DailyLoginConfig.Rewards`) | 0 | `DailyLoginService.luau:36-45` | `DailyLoginService.luau:47-56` |
| `DailyLast` | day number | -1 | same (`:16-21`) | same |
| `QuestDailyKey`, `QuestWeeklyKey` | period key number | the current period | `QuestService.luau:76-77` | `QuestService.luau:85-96` |
| `QuestDaily`, `QuestWeekly`, `QuestDailyClaimed`, `QuestWeeklyClaimed` | `{ [questId] = n }` | `{}` | `QuestService.luau:78-81` (`:13-23`) | same |
| `OwnedAuras`, `OwnedTrails` | array of ids, one entry per copy (at most 3) | `{}` | `MarketService.luau:46-59` | `MarketService.luau:31-44` |
| `SlotItems` | `{ [1..3] = { Aura?, Trail? } }` | empty slots | `MarketService.luau:60-67`, `MarketConfig.luau:133-137` | `MarketService.luau:32-38` |
| `MoneyEarned` | whole number, 0 to 1e30 | 0 | `PlayerData.luau:269` | `:581` |
| `DuelWins` | whole number, 0 to 1e9 | 0 | `:270` | `:582` |
| `Receipts`, `Codes` | section 2a | `{}` | `ShopService.luau:100-121` | `ShopService.luau:123-131` |
| `Checkpoint` | whole number >= 1 (DD 4.15) | 1 | `PlayerData.luau:271` | `:585` |
| `RaceBestTimes` | section 2b | `{}` | `RaceTimeService.luau:37-53` | `RaceTimeService.luau:55-61` |
| `OfflineAt` | `os.time()` of the save | none | never read | `PlayerData.luau:588` |
| `Version` | 19 | missing = old | `:357`, `:196` | `:589` |
| `Worlds` | section 2c | none | `WorldSave.luau:30-50` | `WorldSave.luau:59-83` |
| `GiftMailbox`, `GiftReceipts` | section 2d | `{}` | `PlayerData.luau:268`, `:384` | `:616`, `:622` |
| `Lock`, `SessionSeq` | section 1 | none | `:87-92` | `:602`, `:623-626` |

Not saved: stamina (DD 7), pass ownership (DD 7; `PassService` sets `Pass_<id>` each join), Kami (DD 4.13, session
only; `GachaService.luau:946`), `World1BestTrack` (a read-only mirror, `PlayerData.luau:369-371`).

Caps: Money and MoneyEarned at `MAX_MONEY` = 1e30 (`PlayerData.luau:43`, `MoneyService.luau:15`; the code comment
says "owner 2026-10-27", no DD line, so **proposed**). Counts at 1e9 (`PlayerData.luau:50`; **proposed**).

### 2a. Shop receipts and codes (VERSION 9)

- `Receipts`: array of Robux purchase ids granted, oldest first, at most `MAX_RECEIPTS` = 100 (**proposed**)
  (`src/server/ShopService.luau:17`, `:104-113`). The oldest drops when a new one is added (`:136-143`).
- A receipt id is recorded, the grant made and the save written before `PurchaseGranted`. A failed save keeps both and
  answers `NotProcessedYet`; Roblox's retry is answered by a new save (`ShopService.luau:133-167`, `:244-260`).
- `Codes`: sorted array of redeemed codes, upper case (`ShopService.luau:114-120`, `:125-130`, `:363`).
- Gift purchases do not use `Receipts`: the buyer's route is in `GiftRoutes_v1` (`docs/GIFT_SPEC.md`).
- Details of products and codes: `docs/SHOP_PURCHASES_SPEC.md`.

### 2b. RaceBestTimes (VERSION 11)

- `{ ["<track number>"] = seconds }`: each a positive finite time; anything else is dropped on load
  (`src/server/RaceTimeService.luau:20-22`, `:37-53`). Older saves load and save `{}`.
- Track numbers this build does not know are carried over on save (`src/server/PlayerData.luau:492-512`).
- Per world: World 2 keeps its own under `Worlds.W2` (section 2c).

### 2c. Per-world keys (DD 4.47)

DD 4.47: "Per world: `BestTrack`, `Checkpoint`, `RaceBestTimes` (World 2 saves them under `Worlds.W2`; World 1's
layout is unchanged) and the team." DD 7 (DD:1054-1055): World 2's own keys under `Worlds.W2` are `BestTrack`,
`Checkpoint`, `RaceBestTimes`, `Team`, `Equipped`, `Awakening`, `Welcomed`.

- World 1 keeps them at the top level; World n keeps them in `Worlds["W<n>"]` (`src/shared/WorldConfig.luau:19`,
  `:40-42`; `src/shared/WorldSave.luau:9-16`).
- `WorldSave.View` swaps them in on load; `WorldSave.Fold` moves them back on save and keeps the other worlds and
  unknown keys of `Worlds.W2` (`src/shared/WorldSave.luau:30-83`). `Welcomed` is one-way: once true it stays.
- First entry and the `keep` rule while being sent back: `docs/WORLD2_SPEC.md` "Save".

### 2d. Gift fields (VERSION 10)

- `GiftMailbox`: `{ [purchaseId] = { Grants, At, ... } }` written into the recipient's record by
  `PlayerData.EnqueueGift`, which touches no other field and not the lock (`src/server/PlayerData.luau:390-421`).
- `GiftReceipts`: `{ [purchaseId] = true }` for each mailbox entry already applied (`src/server/GiftMailbox.luau:22-47`).
- A claimed entry and its receipt are pruned together `GIFT_TOMBSTONE_DAYS` = 90 days (**proposed**) after `At`
  (`src/server/PlayerData.luau:49`, `:423-442`).
- Full rules: `docs/GIFT_SPEC.md`.

## 3. Money, MoneyEarned and DuelWins

- Money is server-only; `leaderstats.Money` is a NumberValue so it can pass 9.2e18 (`src/server/MoneyService.luau:20-35`).
- `MoneyService.Award` adds whole dollars of at least $1; nothing while the player is travelling
  (`src/server/MoneyService.luau:37-56`).
- `MoneyEarned` (lifetime Money earned): every award adds to it, spending never lowers it
  (`src/server/MoneyService.luau:53-54`). It is saved; no live board reads it (DD 4.16 removed the leaderboards; board
  data stores are left untouched, `docs/LEADERBOARD_SPEC.md`).
- Gems: `MoneyService.AddGems` / `SpendGems` (`src/server/MoneyService.luau:58-77`).
- Rebirth resets Money (DD 3, DD:46; DD 4.14, DD:215; `src/server/RebirthService.luau:82`). The rebirth level,
  characters, upgrades, `MoneyEarned` and `DuelWins` survive (`Phase2Tests.luau:823-826`).
- `DuelWins`: +1 for a duel winner (`src/server/DuelService.luau:118`; rules in `docs/DUEL_SPEC.md`).

## 4. Versions and migrations

A record with no `Version` counts as old (`src/server/PlayerData.luau:193-196`). Every older version still loads.

| Version | Change | Migration on load |
|---|---|---|
| 7 and older | Market, rebirth, potions, daily login, Level / XP (`Scenarios.luau:3092-3093`) | `Level` / `XP` kept unread (DD 4.14, DD:218) |
| 3 and older | no upgrade tiles | `TurboCount` = `Rolls % BASE_TURBO.Every` (`UpgradeService.luau:255-258`) |
| early | `Cars` as a map `{ [id] = count or true }` | read as an array of owned ids (`GachaService.luau:974-987`) |
| 8 | session lock, `MoneyEarned`, `DuelWins` | 0 |
| 9 | `Receipts`, `Codes` | `{}` (`PlayerData.luau:267`) |
| 10 | `GiftMailbox`, `GiftReceipts` | `{}` |
| 11 | `RaceBestTimes` | `{}` |
| 12 | `Copies` (and `Showcase`, dropped at 19) | no copies |
| 13 | `Team` of up to 3 | a single `Equipped` becomes a Team of one (`GachaService.luau:1007-1009`) |
| 14 | `Gems` (DD 4.35) | 0 |
| 15 | `Sidekicks`, `CharacterGear`, `SidekickAutoSell`, `SidekickFreeUsed` (DD 4.36) | empty, free summon unused |
| 16 | `Relics`, `RelicGear` (DD 4.38) | empty |
| 17 | `SidekickPity`, `SidekickLegendaryPity` | 0 |
| 18 | `BossCredit` (`docs/BOSS_EVENT_SPEC.md` "Paid spawn") | 0 |
| 19 | Dojos removed (DD 4.43): workshop refund, drop `WorkshopLevel`, `WorkshopStat`, `Showcase` | below |

The list is from `src/server/PlayerData.luau:41-42` and `Scenarios.luau:3103`.

VERSION 19 (DD 4.43, DD:613, fixed): "at the first load after the change, a save with `WorkshopLevel` above 1 gets
Money += the sum of `PayoutCurve.Cost(500, level - 1)` for levels 2 to `WorkshopLevel` (level 5 = 10,336,500), once.
The save goes from VERSION 18 to 19; `WorkshopLevel`, `WorkshopStat` and `Showcase` are dropped at the next save."

- Refund: `src/server/PlayerData.luau:195-205`, added at `:248`. Levels are clamped to 1..10 (10 was the removed
  `WorkshopConfig.MAX_LEVEL`).
- Drop: `DROPPED_KEYS` (`:45-48`), removed at each save (`:619-621`).

Migrations with no version bump:

- `Speed`: no longer written; old saves keep it, never read (DD 4.13, DD:193; DD 7, DD:1056).
- `EquippedAura` / `EquippedTrail` move to `SlotItems` slot 1 (`src/shared/MarketConfig.luau:133-137`); the old keys
  stay unread (`PlayerData.luau:45-46`).
- Potion category aliases (`Luck`, `Money`, ...) read as tier I and are written again as tier I copies
  (`BoostService.luau:47-55`, `:75-81`).
- `StatAlloc` over the earned points is trimmed: Stamina, Money, Luck, then Speed (`GachaService.luau:966`, `:1039-1050`).
  `StatAlloc.Workshop` (retired 4.19) is never read (`GachaConfig.luau:17`).
- `LastBossTeam` and session bookkeeping are additive with no bump (DD 7; `BOSS_EVENT_SPEC` "Saved team").
- A World 2 `Team` of 4 keeps its first 3 valid ids (`docs/WORLD2_SPEC.md` "Save"; `GachaService.luau:1005-1020`).

## 5. Failed, read-only and missing store

| Case | Rule | Code |
|---|---|---|
| Load fails (store errors, lock never freed, an `Apply` errors) | `DataFailed`; never written; a live player is kicked with `FAIL_KICK` "Your data could not load. Please rejoin." Studio plays on unsaved. | `src/server/PlayerData.luau:58`, `:346-356`, `:362-368` |
| Read-only session (D-09) | Section below | `:357-361`, `:604-609`, `:630-633` |
| No save store (D-10) | Section below | `:234-238` |

### Read-only session (D-09)

DD 7 (DD:1060-1062): "when the save was written by a newer VERSION than this server's, the player plays read-only as
before and sees a notice at once that stays until they leave: "This server runs an older version. Your progress here
will not be saved. Rejoin to play on the latest version." (wording **proposed**)."

- The code plays the save and sets `DataReadOnly` (`src/server/PlayerData.luau:357-361`). Each save then moves only
  the lock and keeps every stored field (`:604-609`, `:630-633`).

### No save store (D-10)

DD 7 (DD:1063-1064): "when the save store cannot be opened at all, the player is kicked with the same message as a
failed load (`PlayerData.FAIL_KICK`); nobody plays a session that cannot be saved."

### /newplayer

`PlayerData.ResetToNew` replaces the record with only `GiftMailbox`, `GiftReceipts` and `SessionSeq`, leaves no lock and
blocks every later save of the session (`src/server/PlayerData.luau:708-745`). DD 4.13 (DD:202): "Only pending gifts
and their receipts stay, so a paid gift is not lost or paid twice."

## 6. Test harness saves

DD 4.24 (DD:354) "Harness saves": a test harness never writes a real save. `PlayerData.IsolateForTests` (Studio only)
moves the session's saves to `ShadowStore`, an in-memory copy read once and never written back, with no way back
(`src/server/PlayerData.luau:161-178`). `SetStore(nil)` returns to that copy, never to the DataStore (`:145-147`).

## Open

- D-09 (owner 2026-11-30): DD 7 (DD:1060-1062) "sees a notice at once that stays until they leave". Code sets only the
  `DataReadOnly` attribute and a server `warn` (`src/server/PlayerData.luau:357-361`); no client notice exists. Tests
  `read_only_load_tells_the_player`, `ui_data_read_only_notice_shown` are not written yet.
- D-10 (owner 2026-11-30): DD 7 (DD:1063-1064) "the player is kicked with the same message as a failed load". Code sets
  `DataFailed` and returns false with no kick when `getStore()` is nil (`src/server/PlayerData.luau:234-238`).
- Question (no ruling): DD 7 "Unknown ids are kept". Ownership lists keep unknown ids, but `Team` drops ids the catalog
  does not know (`src/server/GachaService.luau:1014`) and `SlotItems` drops items that do not exist
  (`src/shared/MarketConfig.luau:135-136`), so a rollback unequips them (ownership stays). Does the rule cover
  equipped lists?
- Question (no ruling): `OfflineAt` is written on every save (`src/server/PlayerData.luau:588`) and read nowhere; the
  offline double is retired (`docs/OFFLINE_DOUBLE_SPEC.md`). DD 7 lists the key, so it stays.
