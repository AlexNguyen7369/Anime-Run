# Rules audit: gameplay and economy against the written rules

Repo `/home/dev/Anime-Run`, commit a1e72285, read-only. Top rule: `docs/GAME_DESIGN_REQUIREMENTS.md` (DD); specs: `docs/*_SPEC.md`.
Where doc and code disagree, this report states both sides and does not say which is right: that is the owner's call.

## How it was done
- Five slices: core (run, team, stamina, speed, gacha, rebirth, checkpoints, upgrades, saves, section 5), economy and monetization, Gems / Sidekicks / Relics, boss events, World 2. Four slices were read by separate agents; each finding quotes rule and code with file:line.
- Verification: findings are from reading rules and code. Nothing was run in Roblox Studio. The World 2 slice ran the seven offline World 2 scenarios (pass in both worlds); the other offline suites were not run. Two scripts in `scripts/` checked the 90 catalog files against the spec bands and scanned `src/` for source names.
- The lead re-read the code for CORE-01, CORE-02, CORE-03, ECON-01, ECON-07 and SIDE-01. The other slice findings are as their agents reported them.

## Counts (38 unique findings; 44 written, 6 duplicates)
| Severity | Count | | Kind | Count |
|---|---|---|---|---|
| critical | 0 | | a code differs from rule | 6 |
| high | 3 | | b spec contradiction | 11 |
| medium | 7 | | c rule with no code | 3 |
| low | 28 | | d behaviour with no rule | 5 |
| | | | e arithmetic edge case | 11 |
| | | | f section 5 names | 2 |

Duplicates, kept below for their extra detail but counted once: ECON-02 = CORE-02; SIDE-02 = CORE-03; ECON-08 and W2-03 = CORE-08; ECON-09 = SIDE-03; ECON-13 is part of CORE-05.

High: CORE-01, CORE-02, ECON-01. Medium: CORE-03, CORE-05, SIDE-01, ECON-03, ECON-06, ECON-07, W2-01.

Already logged as unanswered in `docs/OWNER_QUESTIONS.md`: CORE-09, CORE-10, CORE-11, ECON-04.


## Core slice: run, team, stamina, speed, gacha, rebirth, checkpoints, upgrades, saves, section 5

### CORE-01  Equip during a run puts any owned character on the running slot at its own live cruise
- severity: high
- kind: a
- rule: "A run's team is fixed, so a roll kept while running joins when the player is next on foot." (docs/GAME_DESIGN_REQUIREMENTS.md:64-65); "The same character may not be in two slots." (:61); "A swap to a slower character mid-track can turn a win into a loss: team order is part of the strategy." (:101); "Fixed for the whole run at run start (like stamina); no Speed stat, no gain." (docs/TEAM_AND_STAMINA_SPEC.md:163); "The single equip (Index, roll toast, /kami) puts a character on slot 1. Disabled during a run." (docs/TEAM_AND_STAMINA_SPEC.md:213)
- code: src/server/GachaService.luau:1221-1223 (remote `EquipCharacter` calls `GachaService.Equip` with no run check); src/server/GachaService.luau:593,604 (`if player:GetAttribute("AutoRacing") ~= true then` only guards the Team edit; `player:SetAttribute("EquippedCharacter", id)` always runs); src/server/RunnerService.luau:585-586 (attribute change calls `ApplyCharacter`, which calls `run:Refresh()`); src/server/RaceService.luau:587 `local cruise = (id == team[run.Slot] and fixedCruise[run.Slot]) or GachaService.Cruise(player, run.Slot)`; stamina still drains from the slot's own snapshot (src/server/RaceService.luau:804 `run.Stamina[slot] -= 100 / seconds[slot] * railDt`). The Index button is not turned off while racing: src/client/RollToast/RacerUiController.luau:730 `tile.Equip.Active = owned and not first`.
- player experience: during a run the player opens the Index and taps Equip on their fastest character (any character that is not slot 1). The runner becomes that character at its current cruise, read live and not from the run's snapshot, while the slot's stamina keeps draining at the slot's own rate. Repeating after each tag-in lets one fast character run on all three stamina bars, so slow slots never slow the team and team order stops mattering.
- test: name `equip_mid_run_keeps_slot_cruise`; lives in `src/server/ServerTest/StaminaTests.luau` (function `Tests.stamina`, same `check(...)` style); assertion: start `RaceService.NewRun(runner, route, player, { Npc = true })` with Team `{ slow, slow2 }` and `fast` owned but off the team; let `want = run.TargetSpeed`; call `GachaService.Equip(player, fast)`; `check("equip_mid_run_keeps_slot_cruise", run.TargetSpeed == want and player:GetAttribute("EquippedCharacter") == run.Team[run.Slot])`.
- existing test pins code value: no test covers the remote during a run (the comment at RaceService.luau:586 names only admin `/kami`).
- confidence: high (code path read end to end; not run in Studio)

### CORE-02  Night Race makes the Track 10 enemy faster than the cruise cap
- severity: high
- kind: a
- rule: "Later enemies scale up from there, staying below `MAX_CRUISE`." (docs/GAME_DESIGN_REQUIREMENTS.md:171); "capped by `MAX_CRUISE` (800 studs/s)" (:172); "NPC speeds are unchanged." (:137)
- code: src/shared/WeatherConfig.luau:34 `NpcSpeed = 1.25,` (Night Race); src/server/RaceService.luau:425 `speed *= require(script.Parent.WeatherService).Multipliers().NpcSpeed` with no cap; src/shared/NpcConfig.luau:14 `NpcConfig.SPEED_GROWTH = 1.363 -- ... Track 10 = 779 studs/s, under RaceConfig.MAX_CRUISE`. 48 x 1.363^9 x 1.25 = 974 studs/s. Track 9 becomes 715. World 2 uses the same table (NpcConfig.luau:56-67).
- player experience: while Night Race is up (1 pick in 5, each 15-minute slot) no team can win Track 10 in either world: the best possible runner holds 800, or 960 for one second on a Speed power-up. The player loses and is sent back, with no message saying why.
- test: name `npc_speed_under_cap_in_every_weather`; lives in `src/server/ServerTest/Scenarios.luau` beside the weather checks; assertion: for every `id` in `WeatherConfig.Order` and `n = 1..10`: `check("npc_under_cap_" .. id .. "_" .. n, NpcConfig.For(n).Speed * WeatherConfig.Events[id].NpcSpeed < RaceConfig.MAX_CRUISE)`.
- existing test pins code value: yes, the 1.25 (src/server/ServerTest/Phase2Tests.luau:89 and :458 `night = { 1, 2, 1.25 },`); nothing checks it against the cap. Same finding as ECON-02.
- confidence: high

### CORE-03  Real source names are stored in plain text in tests that ship in the place
- severity: medium
- kind: f
- rule: "`catalog`: no real name in any id; the test keeps only hashes of the real names, never the names (owner 2026-10-28)." (docs/CHARACTER_GACHA_SPEC.md:295); "The \"Based on\" column is the internal source list; it never ships in the game." (docs/CHARACTER_GACHA_SPEC.md:59-60); the code states the same rule: src/server/ServerTest/CatalogTests.luau:95-96 "stored only as { length, hash } (owner 2026-10-28: the names never ship, not even in tests)".
- code: src/server/ServerTest/BossGuideTests.luau:14-23 (`"gojo"`, `"mahoraga"`, `"frieren"`, `"sukuna"`, `"saitama"`, a series title and two more); src/server/ServerTest/SidekickTests.luau:21-37 (14 source names); src/server/ServerTest/RelicTests.luau:67 `local SOURCE_NAMES = { "sukuna", "gojo", "mahoraga", "sixeyes" }`. `default.project.json` maps all of `src/server` into `ServerScriptService.Server`, so these modules are in the published place file (server side, not sent to clients).
- player experience: none in play. The place file holds the real names next to the parody names.
- test: name `no_plain_real_names_in_tests`; lives in `src/server/ServerTest/CatalogTests.luau` (function `Tests.catalog`); assertion: for every ModuleScript under `script.Parent`, `check("no_plain_real_name_" .. module.Name, realNameIn(string.lower(module.Source or ""), REAL_NAME_HASHES) == nil)` (in Studio, where `Source` is readable; offline the lune runner reads the file text).
- existing test pins code value: no; CatalogTests itself follows the rule.
- confidence: high

### CORE-04  World 2 ids and names keep words of the real name
- severity: low
- kind: f
- rule: "character `Id`s never contain the real name, so a rename never touches saves." (docs/GAME_DESIGN_REQUIREMENTS.md:909-910); "Series initials in `Id`s and asset display names (`mha_`, `db_`, `ds_`, `jk_`) are allowed (owner 2026-11-03)." (:911); "Never use an official character name, series title" (:902)
- code: src/shared/Characters/kaiju_nine.luau:4-5 `Id = "kaiju_nine"`, `Name = "Kaijo No. 9"` (source listed as "Kaiju No. 9", docs/CHARACTER_GACHA_SPEC.md:226); src/shared/Characters/saw_katana.luau:4 `Id = "saw_katana"` (source "Katana Man"); src/shared/Characters/dan_granny.luau:4 `Id = "dan_granny"` (source "Turbo Granny"); series ids `kaiju`, `punch`, `solo`, `saw` (src/shared/SeriesCatalog.luau) are words of the real titles, not initials.
- player experience: none in play. Ids are permanent save keys, so they cannot be renamed after a takedown notice.
- test: name `world2_ids_hold_no_source_word`; lives in `src/server/ServerTest/CatalogTests.luau`; assertion: add `{ length, hash }` entries for the World 2 source names and title words, then `check("no_real_name_in_" .. id, realNameIn(id) == nil)` for every World 2 id.
- existing test pins code value: the present hash list passes these ids.
- confidence: medium (whether a shared common word counts as "the real name" is the owner's reading)

### CORE-05  Gameplay and economy tables cite 24 spec files that are not in the repo
- severity: medium
- kind: d
- rule: "A new feature is written into the design doc (and its spec) before any code." (CLAUDE.md, Design docs are hard rules); no rule found for the tables below: `ls docs` has none of `UPGRADE_TREE_SPEC.md`, `REBIRTH_SPEC.md`, `WEATHER_EVENTS_SPEC.md`, `QUESTS_SPEC.md`, `DUEL_SPEC.md`, `SAVE_SPEC.md`, `ADMIN_COMMANDS_SPEC.md`, `GAMEPASS_SHOP_SPEC.md`, `LEADERBOARD_SPEC.md` and 15 more (`grep -rhno 'docs/[A-Za-z_0-9]*\.md' src`, 24 missing names).
- code: src/shared/UpgradeConfig.luau:2 (cites UPGRADE_TREE_SPEC) with Luck +50% per tier (:44), Roll Speed 15% (:54), Turbo tiers 50/200/500/1000 (:66-69), Walkspeed (:92), base price 150 (:11), track gate (:14); src/shared/RebirthConfig.luau:8 luck totals to x1e11 (cites REBIRTH_SPEC); src/shared/WeatherConfig.luau:5 (cites WEATHER_EVENTS_SPEC) multipliers; src/shared/GachaConfig.luau:21-22 Money +10% and Luck +5% per stat point; src/server/Main.server.luau:235,240 duels and quests.
- player experience: these numbers are live, but the repo has no written rule to check them against; the design doc only says "carried over from IVS".
- test: name `cited_specs_exist`; lives in `tools/lune` as a small offline check beside `server_scenarios.luau`; assertion: every `docs/<NAME>.md` named in `src/**/*.luau` exists: `assert(fs.isFile(path), path .. " is cited but missing")`.
- existing test pins code value: the values are pinned by tests (for example UiSpec.luau:479), not by a document.
- confidence: high

### CORE-06  Money can be created as an IntValue
- severity: low
- kind: e
- rule: no rule found; nearest: code comment "an IntValue tops out at about 9.2e18" (src/server/MoneyService.luau:29) and `MAX_MONEY = 1e30` (src/server/PlayerData.luau:40).
- code: src/server/UpgradeService.luau:55 `money = Instance.new("IntValue")` in `moneyValue`, used when `leaderstats.Money` does not exist yet. Today `PlayerData.Start` (Main.server.luau:144) runs before `UpgradeService.Start` (:146), so `MoneyService.Setup` normally wins.
- player experience: none today. If the start order changes, Money stops at about 9.2e18 and decimal handling changes; rebirth 20 needs 6.7e18.
- test: name `upgrade_setup_makes_number_money`; lives in `src/server/ServerTest/Scenarios.luau`; assertion: on a fresh test player call `UpgradeService.Buy(player, "money_1")` before any `MoneyService.Setup`, then `check("upgrade_setup_makes_number_money", player.leaderstats.Money:IsA("NumberValue"))`.
- existing test pins code value: no.
- confidence: high (latent)

### CORE-07  Roll chances below the random number's step
- severity: low
- kind: e
- rule: "rarest-first roll check `min(1, luck / Chance)`" (docs/GAME_DESIGN_REQUIREMENTS.md:42); "lists every outcome as a percentage at the player's current luck" (:938)
- code: src/shared/GachaConfig.luau:58 `rng:NextNumber() < math.min(1, luck / spec.Chance)`; src/shared/Characters/jk_strongest.luau:7 `Chance = 5e18`; src/shared/Characters/punch_void.luau:8 `Chance = 9e18`; `db_hero` 1.6e16 and the three other Eternals 6e18 to 8e18.
- player experience: at luck 1 these six odds (down to 1.1e-19) are smaller than the smallest non-zero value a double in [0, 1) can step by (2^-53, about 1.1e-16), so the real chance is either zero or far from the listed one. With rebirth luck the listed and real odds meet again. Nobody rolls often enough to notice.
- test: name `listed_odds_are_reachable`; lives in `src/server/ServerTest/CatalogTests.luau`; assertion: for every rollable spec `check("chance_above_rng_step_" .. spec.Id, 1 / spec.Chance >= 2 ^ -53)`.
- existing test pins code value: CatalogTests pins the Chance values (for example :50).
- confidence: medium (the engine's `Random:NextNumber` step was not measured)

### CORE-08  Money above 2^53 loses small payments and prices
- severity: low
- kind: e
- rule: no rule found (`grep -n '2^53\|precision' docs/*.md`); nearest: "Server decides every number that matters" (docs/GAME_DESIGN_REQUIREMENTS.md:48)
- code: src/server/MoneyService.luau:52 `money.Value = math.min(money.Value + amount, MAX_MONEY)`; src/server/UpgradeService.luau:194 `money.Value -= UpgradeTree.Price(tileId)`; cap `MAX_MONEY = 1e30` (MoneyService.luau:15).
- player experience: with a balance over about 9e15, a payout or price much smaller than the balance changes nothing (a $150 tile is free, a $100 pad pays nothing). The amounts are tiny next to the balance.
- test: name `money_keeps_whole_dollars`; lives in `src/server/ServerTest/Scenarios.luau`; assertion: set Money to `2 ^ 53 + 2`, `MoneyService.Award(player, 1)`, `check("money_keeps_whole_dollars", player.leaderstats.Money.Value == 2 ^ 53 + 3)`.
- existing test pins code value: no.
- confidence: high

### CORE-09  Design doc cites a cruise cap and a damping function that do not exist
- severity: low
- kind: c
- rule: "it counts inside `MAX_CRUISE_TOTAL_MULTI` and `MAX_CRUISE`." (docs/GAME_DESIGN_REQUIREMENTS.md:110); "The cruise part counts inside the IVS total cruise cap (`MAX_CRUISE_TOTAL_MULTI`, `MAX_CRUISE`)." (:132); against "The character's `SpeedMulti` never enters cruise." (:165); spec: "Cruise multi = `CruiseStatMulti(SpeedMulti) x CategorySpeed`" (docs/TEAM_AND_STAMINA_SPEC.md:86)
- code: `grep -rn MAX_CRUISE_TOTAL_MULTI src` returns nothing; the only cap is src/shared/RaceConfig.luau:62 `return math.min(base * category * multi, RaceConfig.MAX_CRUISE) * carry`.
- player experience: none; the 800 cap applies.
- test: name `cruise_caps_named_in_rules_exist`; lives in `src/server/ServerTest/Scenarios.luau` beside the retired-names check (:2942); assertion: `check("total_multi_cap_exists", type(RaceConfig.MAX_CRUISE_TOTAL_MULTI) == "number")`.
- existing test pins code value: Scenarios.luau:2977 pins `CruiseStatMulti` as retired.
- confidence: high. Already logged, unanswered: docs/OWNER_QUESTIONS.md:31.

### CORE-10  Design doc says the chain loops to Track 1 and also to the checkpoint
- severity: low
- kind: b
- rule: "loops back to Track 1 after the last" (docs/GAME_DESIGN_REQUIREMENTS.md:37) against "after the last track the run loops back to it" [the checkpoint track] (:223)
- code: src/server/RaceService.luau:520-523 `elseif options.Loop then ... backToStart() startAgain()` (goes to `startIndex`, the checkpoint).
- player experience: after Track 10 a player with checkpoint 6 starts again on Track 6.
- test: name `loop_returns_to_checkpoint`; lives in `src/server/ServerTest/Scenarios.luau`; assertion: after a win on the last track with `StartTrack = 2`, `check("loop_returns_to_checkpoint", run.RaceTrack == 2)` (passes today; it fails if the Track 1 wording is the rule).
- existing test pins code value: not checked.
- confidence: high. Already logged, unanswered: docs/OWNER_QUESTIONS.md:34.

### CORE-11  Save version and field list in section 7 differ from the save code
- severity: low
- kind: a
- rule: "Save (`PlayerData` VERSION 1): `Money`, `Speed`, `Characters` (sorted owned ids), `Copies`, `Team = { id1, id2, id3 }`, `Rolls`, `StatAlloc` ..." (docs/GAME_DESIGN_REQUIREMENTS.md:945)
- code: src/server/PlayerData.luau:38 `local VERSION = 19`; the gacha list is saved as `Cars` (src/server/GachaService.luau:896 comment "{ Cars = { id, ... } (sorted), Copies ..."); `Speed` is never written.
- player experience: none.
- test: name `save_matches_design_doc_7`; lives in `src/server/ServerTest/Scenarios.luau` (data scenario); assertion: `check("save_has_characters_key", type(snapshot.Characters) == "table")` and `check("save_version_is_documented", snapshot.Version == 1)`.
- existing test pins code value: SidekickTests.luau:20 and RelicTests.luau:62 pin `VERSION = 19`.
- confidence: high. Already logged, unanswered: docs/OWNER_QUESTIONS.md:35.

## Checked and found consistent
- docs/GAME_DESIGN_REQUIREMENTS.md:38 payout $100, x10 / x7.5 -> src/shared/PayoutCurve.luau:5-6
- :72-74 stamina seconds by rarity -> src/shared/StaminaConfig.luau:8-17
- :106-108 category multipliers -> StaminaConfig.luau:18, RaceConfig.luau:22
- :116-119 stamina point and tree -> StaminaConfig.luau:22,30-36; UpgradeConfig.luau stamina branch
- :129-133 series and preset bonus -> StaminaConfig.luau:23, RaceConfig.luau:24, SeriesCatalog.luau TeamBonus
- :166-169 base cruise and NPC speeds -> RaceConfig.luau:10-19, NpcConfig.luau:13-14,33-44
- :172-183 speed multi parts and rebirth +5% -> RaceConfig.luau:38-46, GachaService.luau:815-832, RebirthConfig.luau:16
- :187 Saitamo 350; :188-190 Kami 800, infinite stamina -> CharacterCatalog.luau:24-37,60-73
- :205-207 rebirth cost curve -> RebirthConfig.luau:11-14,59-66
- :219-227 recommended speed, open tracks, bonus +10% cap x3 -> NpcConfig.luau:83-85, CheckpointConfig.luau
- :94-95 exhaustion share -> RaceService.luau:664-678; :91 restart 3 s -> RunnerService.luau:30
- :42 roll interval 3 s, turbo x30 every 10, rarest first -> GachaConfig.luau, UpgradeConfig.luau:14
- CHARACTER_GACHA_SPEC cast tables (ids, rarity, category, Chance, SpeedMulti, counts, presets) -> src/shared/Characters/*.luau, SeriesCatalog.luau (script `scripts/catalog.py`: all 90 files inside their bands)
- :270-279 starters, auto-roll off at 0 rolls -> CharacterCatalog.luau:40-58, GachaService.luau:625-637
- :352 Tracks 1-5 before join -> Main.server.luau:75

## Not checked
- Track lengths against `984 x 3 x 1.25^(n-1)`, track geometry, biomes, camera, every UI and timing rule.
- Admin commands beyond their existence; leaderboards; the offline test suites were not run.
- `Random:NextNumber` precision in the engine.

---

# ECON slice: monetization, shop, market, bag and auto sell, potions, daily login, quests, codes, gifts, duels, power-ups, weather

Repo /home/dev/Anime-Run at a1e72285. Read-only audit; nothing was run in Studio. `DD` = docs/GAME_DESIGN_REQUIREMENTS.md.
Where doc and code differ, both are stated; which one is right is the owner's call.

### ECON-01  Daily login streak stays on Day 7: an unbroken streak gets the guaranteed rarest unowned character every day from day 7 on
- severity: high
- kind: d
- rule: no rule says what follows Day 7 (grep `-i "day 7\|streak\|daily login"` over docs/*.md). Nearest: "Daily rewards: 7 days; claimed days get a seal; today glows vermilion." (DD:786); "daily login's guaranteed rare stays \"rarest unowned character\"" (DD:1077, change log); "Daily login Day 7 in World 2 gives its rarest unowned character up to Legendary (owner 2026-11-24). World 1's Day 7 is unchanged." (DD:888); "Free auto-spins stay the main source of characters." (DD:935)
- code: src/server/DailyLoginService.luau:99 `streak = previous == today - 1 and math.min(streak + 1, #Config.Rewards) or 1` then :100 `local reward = Config.Rewards[streak]`; src/shared/DailyLoginConfig.luau:18 `{ GuaranteedRare = true },` (row 7); pick has no cap in World 1: DailyLoginService.luau:61 `local top = table.find(order, Config.MAX_GUARANTEED_RARITY[world]) or #order`. Client agrees: src/client/BoostDailyUi.client.luau:574 `"CLAIM DAY " .. tostring(math.min(streak + 1, 7))`.
- player experience: a player who claims every day never goes back to Day 1. From the 7th day on, every daily claim is the Day 7 reward: in World 1 the rarest character they do not own (Secrets first), one per day, with no roll; in World 2 the rarest up to Legendary. Days 1 to 6 (potions) are never seen again unless a day is missed.
- test: name `daily_claim_after_day7`; lives in `src/server/ServerTest/Phase2Tests.luau` (`Tests.daily_login`); assertion (for the reading "the cycle restarts"): with `DailyLast = today - 1`, `DailyStreak = 7`: `flag("daily_claim_after_day7_restarts", claimed == true and info.Day == 1 and info.Rare == nil, info.Day, 1)`. Fails today (Day is 7 and a character is granted). If the owner rules that Day 7 repeats, pin `info.Day == 7` instead and write the rule.
- existing test pins code value: no (Phase2Tests.luau:1188-1196 only sets `DailyStreak` to 0..6 before a claim)
- confidence: high

### ECON-02  Night Race multiplies NPC speed by 1.25: the Track 10 enemy runs at 974 studs/s, above MAX_CRUISE (800)
- severity: high
- kind: a
- rule: "Later enemies scale up from there, staying below `MAX_CRUISE`." (DD:171); "capped by `MAX_CRUISE` (800 studs/s)" (DD:172). Weather itself: "Weather events (Rain, Night Race, Gold Rush, Clear, Aurora) ..." (DD:45), numbers only in IVS `docs/WEATHER_EVENTS_SPEC.md`, which is not in this repo.
- code: src/shared/WeatherConfig.luau:34 `NpcSpeed = 1.25,`; src/server/RaceService.luau:425 `speed *= require(script.Parent.WeatherService).Multipliers().NpcSpeed`; src/shared/NpcConfig.luau:14 `NpcConfig.SPEED_GROWTH = 1.363 -- ... Track 10 = 779 studs/s, under RaceConfig.MAX_CRUISE`. 48 x 1.363^9 = 779.3; x 1.25 = 974.1. Both worlds use the same speeds (NpcConfig.luau:47-58).
- player experience: for the 3 minutes of a Night Race (1 pick in 5, every 15 minutes) a Track 10 race started then is against an enemy whose top speed is 974 studs/s, while every runner, Kami included, is capped at 800 (the Speed power-up gives x1.2 for 1 s only). Track 9 is 715 studs/s in a Night Race, still under the cap.
- test: name `weather_night_npc_under_max_cruise`; lives in `src/server/ServerTest/Phase2Tests.luau` (`Tests.weather`); assertion: `flag("weather_night_npc_under_max_cruise", NpcConfig.For(10).Speed * config.Events.night.NpcSpeed < RaceConfig.MAX_CRUISE, NpcConfig.For(10).Speed * config.Events.night.NpcSpeed, RaceConfig.MAX_CRUISE)`
- existing test pins code value: yes, the 1.25 (src/server/ServerTest/Phase2Tests.luau:89 and :458 `night = { 1, 2, 1.25 },`)
- confidence: high (arithmetic and code path); the NPC still slows in corners (NpcRacer.luau:52), so "cannot be won" is not proven, only "above the cap"

### ECON-03  Every track win gives a free potion; no rule lists track wins as a potion source
- severity: medium
- kind: d
- rule: "Sold in the Shop as potion packs (Robux developer products) and given by daily login and codes, like the IVS potions." (DD:124-125). No rule found for a win reward: grep `-i "WinReward\|LastWinBoost\|win.*potion\|potion.*win"` over docs/*.md returns nothing; docs/SIDEKICK_SPEC.md:20 only names the function ("next to `rewardTrackWin`").
- code: src/server/RaceService.luau:216-219 `local id = BoostConfig.WinReward(trackNumber)` / `BoostService.Add(player, id, 1)`, called at :495 `rewardTrackWin(track.Number)`; src/shared/BoostConfig.luau:37-40 `return BoostConfig.Order[((index - 1) % #BoostConfig.Order) + 1]` (Track 1 Luck I, 2 Money I, 3 Speed I, 4 Stamina I, 5 Luck I ...).
- player experience: each track won adds one tier I potion to the bag (Luck on Tracks 1, 5, 9; Money on 2, 6, 10; Speed on 3, 7; Stamina on 4, 8). An Auto loop on Track 1 gives a Luck potion every win; the same potion costs $5,000 in the Market while Track 1 pays $100.
- test: name `track_win_gives_no_potion`; lives in `src/server/ServerTest/GemTests.luau` (it already races one track with `raceTrack`); assertion: `flag("track_win_gives_no_potion", boosts.Count(p, BoostConfig.WinReward(1)) == before, boosts.Count(p, BoostConfig.WinReward(1)), before)` (fails today; if the owner keeps the reward, write the rule and pin `before + 1`)
- existing test pins code value: no (no test references `WinReward` or `LastWinBoost`)
- confidence: high

### ECON-04  Potion numbers: design doc x1.5 for 15 minutes (Stamina) and x1.25 (Speed); code has 3 tiers x1.25 / x1.5 / x2 lasting 60 s
- severity: low (tunable: the doc marks these placeholders; already listed as unruled in docs/OWNER_QUESTIONS.md:37 and DD:1162 "potion length (4.7 15 min vs spec 60 s)")
- kind: a
- rule: "a timed boost, x1.5 stamina for every run started while it is active, 15 minutes (placeholders)" (DD:123-124); "Speed potions: timed x cruise (IVS potion pattern; placeholder x1.25)." (DD:174). Spec: "`StaminaI/II/III` (x1.25 / x1.5 / x2, 60 s, Money prices like the other potions ...)" (docs/TEAM_AND_STAMINA_SPEC.md:105-106, orchestrator default).
- code: src/shared/BoostConfig.luau:10 `local multipliers = { 1.25, 1.5, 2 }`, :22 `Duration = 60,`; the Robux packs sell tier III: src/shared/MonetizationConfig.luau:91 `Description = "x2 cruise speed",`, :100 `Description = "x2 stamina",`.
- player experience: a potion lasts 1 minute, not 15; a paid Speed III or Stamina III potion doubles cruise (up to the 800 cap) or stamina instead of x1.25 / x1.5.
- test: name `potion_stamina_matches_design_doc`; lives in `src/server/ServerTest/ShopPurchaseTests.luau`; assertion: `flag("potion_stamina_duration_900", BoostConfig.Get("StaminaII").Duration == 900, BoostConfig.Get("StaminaII").Duration, 900)`
- existing test pins code value: no literal pin of 60 found in ServerTest
- confidence: high

### ECON-05  Potions are sold for Money in the Market ($5,000 / $10,000 / $20,000); the design doc's source list does not include it
- severity: low
- kind: d
- rule: "Sold in the Shop as potion packs (Robux developer products) and given by daily login and codes, like the IVS potions." (DD:124-125). Only docs/TEAM_AND_STAMINA_SPEC.md:106 mentions it: "Money prices like the other potions" (orchestrator default). No price is written in any doc.
- code: src/shared/BoostConfig.luau:11 `local prices = { 5000, 10000, 20000 }`; src/shared/MarketConfig.luau:87-101 (every boost becomes a Market `Potion` item); src/server/BoostService.luau:152-153 `money.Value -= item.Price` / `BoostService.Add(player, item.Id)`. The purchase has no `PaidRandomRestricted` check (Luck potions included).
- player experience: any player can turn Money into Luck, Money, Speed and Stamina potions at fixed prices that never scale with track payouts (Track 10 pays about $31.6 billion per win), so late-game players can keep every tier III potion running for free.
- test: name `market_potion_prices_have_a_rule`; lives in `src/server/ServerTest/SlotItemTests.luau`; assertion: `flag("market_sells_no_potions", #Market.Items.Potion == 0, #Market.Items.Potion, 0)` (fails today; if the owner keeps Money potions, write the prices into the doc and pin them instead)
- existing test pins code value: no for the prices; the UI spec expects the Market to sell potions (src/client/UiTest/UiSpec.luau:1873 `Args = { "Potion", "SpeedII" }`)
- confidence: high

### ECON-06  A restricted player is prompted for luck potions through Gift; neither client nor server checks the policy there
- severity: medium
- kind: c
- rule: "Restricted players cannot buy Lucky, ULTRA Lucky or luck potions: the button shows a message and never prompts." (docs/MONETIZATION_SPEC.md:51); "Users flagged by `PolicyService:GetPolicyInfoForPlayerAsync` (`ArePaidRandomItemsRestricted`) ..." (DD:939-940)
- code: src/server/GiftService.luau:98-158 `GiftService.Prepare` has no `PaidRandomRestricted` test for buyer or recipient (grep `-i restrict src/server/GiftService.luau src/client/GiftPicker.luau` is empty), then :251 `MarketplaceService:PromptProductPurchase(player, result)`. The Buy button is gated (src/client/ShopUi.client.luau:294 `local restricted = config.PaidLuck[item.Id] and player:GetAttribute("PaidRandomRestricted") ~= false`), the Gift button is not (:537-566). `MonetizationConfig.PaidLuck` lists `potion_luck_pack` and `potion_bundle` (MonetizationConfig.luau:60), both giftable (:163, :167).
- player experience: a restricted player sees "Not available" on Buy for the Luck pack and the bundle, but Gift opens the Robux prompt for the same products; and a restricted player can be sent paid Luck potions by anyone.
- test: name `gift_refused_for_restricted_paid_luck`; lives in `src/server/ServerTest/GiftTests.luau` (`Tests.gifting`); assertion: with the sender's `PaidRandomRestricted` = true and `product.Id == "potion_luck_pack"`: `local ok, why = service.Prepare(sender, product.Id, recipient.UserId)` then `flag("gift_refused_for_restricted_paid_luck", ok == false, why, "Not available on your account")`
- existing test pins code value: no
- confidence: high on the code; medium on whether a gift counts as "buy" in the rule (owner to say)

### ECON-07  Pass ownership is set from `PromptGamePassPurchaseFinished` without asking Roblox; the Saitamo grant it triggers is saved for good
- severity: medium
- kind: e
- rule: "It listens to `PromptGamePassPurchaseFinished`, so a purchase applies at once." and "A failed lookup never removes a pass and never grants one." (docs/MONETIZATION_SPEC.md:27-28); "Pass ownership is never saved: Roblox owns it." (DD:946); "A refunded pass ends its effects at the next join; the runner stays in the save" (docs/MONETIZATION_SPEC.md:58)
- code: src/server/PassService.luau:112-116 `local pass = purchased and PassService.ById(gamepassId)` / `player:SetAttribute("Pass_" .. pass.Id, true)` (no `UserOwnsGamePassAsync` after the event); src/server/GachaService.luau:123-124 `if name == "Pass_" .. EXCLUSIVE_PASS then GachaService.GrantExclusive(player)`; :305-306 adds `punch_hero` to `GachaData`, which is saved.
- player experience: whatever makes that event report `purchased = true` gives the pass for the session (2x Money, Extra Rolls, + Inventory ...) and, for the Saitamo pass (999 Robux), a runner that stays in the save. Not verified here: whether a modified client can fire this event on a live server (it is a known attack on this event; no Studio check was run).
- test: name `passes_event_needs_roblox_ownership`; lives in `src/server/ServerTest/MonetizationTests.luau` (`Tests.passes`); assertion: with `PassService.SetOwnerCheck(function() return false end)` and the finished-purchase handler called with `purchased = true`: `flag("passes_event_needs_roblox_ownership", PassService.Owns(p, "exclusive_runner") == false and p.GachaData:FindFirstChild("punch_hero") == nil)` (needs the handler exposed as a function, as `ShopService.ProcessReceipt` is)
- existing test pins code value: no (MonetizationTests.luau:161 sets `Pass_exclusive_runner` directly)
- confidence: medium

### ECON-08  Money above 2^53 loses or keeps small amounts: sales pay nothing while the copies are taken, and Market prices subtract nothing
- severity: low
- kind: e
- rule: no rule found for precision (grep `-i "2^53\|precision"` over docs/*.md is empty). Nearest: "Sale prices are not scaled by Money multis." (DD:571); the cap is code-only: src/server/MoneyService.luau:15 `local MAX_MONEY = 1e30 -- same cap as PlayerData MAX_MONEY (owner 2026-10-27)`.
- code: src/server/MoneyService.luau:52 `money.Value = math.min(money.Value + amount, MAX_MONEY)` (returns non-nil even when the sum equals the old value); src/server/GachaService.luau:514-517 `if ...Award(player, count * price) == nil then return false ... end` / `entry:SetAttribute("Copies", copies - count)`; src/server/MarketService.luau:87 `money.Value -= item.Price`; src/server/BoostService.luau:152 `money.Value -= item.Price`. Doubles step by 4 from 2^54 (1.8e16) and by 16,384 at 1e20. World 2 Track 10 pays 32,400,000,000,000 per win before multis (docs/WORLD2_SPEC.md:229), so 2^54 is a few hundred wins away, fewer with 2x Money, Gold Rush x3 and a Money III potion.
- player experience: at about $1.8e16 a Common sale ($2, auto sell included) adds nothing while the roll or the copies are gone; at about $1e20 a $5,000 potion and at about $1.4e22 the dearest aura ($1.6 million) cost nothing, because the subtraction rounds back to the same balance.
- test: name `bag_sale_at_huge_money`; lives in `src/server/ServerTest/MonetizationTests.luau` (`Tests.bag`); assertion: with `leaderstats.Money.Value = 2 ^ 60` and 1 spare Common: `local ok = GachaService.SellSpares(p, id, 1)` then `flag("bag_sale_at_huge_money_pays_or_refuses", (ok and p.leaderstats.Money.Value > 2 ^ 60) or (not ok and GachaService.Copies(p, id) == 1))`
- existing test pins code value: no
- confidence: high (arithmetic); the balances are late-game only

### ECON-09  RELIC_SPEC quotes `BagConfig.SELL_PRICE` Common as 5; BAG_AND_AUTOSELL_SPEC and the code say 2
- severity: low (prices are **proposed**)
- kind: b
- rule: "using `BagConfig.SELL_PRICE`: Common 5, Rare 25, Epic 100, Legendary 500, Mythic 2,500, Secret 10,000 (**proposed**)" (docs/RELIC_SPEC.md:60) vs "Common 2 (owner 2026-11-20, was 5), Uncommon 10, Rare 25 ..." (docs/BAG_AND_AUTOSELL_SPEC.md:40)
- code: src/shared/BagConfig.luau:12 `Common = 2, -- audit 2026-11-20 (was 5)`; src/server/RelicService.luau:145 `local price = spec and not spec.Chest and BagConfig.SELL_PRICE[spec.Rarity]`
- player experience: a Common Relic sells for $2, where RELIC_SPEC promises $5.
- test: name `relic_sell_common_price`; lives in the Relic test file that covers `RelicSell` (same style as `bag_common_price_2`); assertion: `flag("relic_sell_common_price_5", paidForCommonRelic == 5, paidForCommonRelic, 5)` (fails today with 2)
- existing test pins code value: yes for the table (src/server/ServerTest/MonetizationTests.luau:556 `flag("bag_common_price_2", BagConfig.SELL_PRICE.Common == 2, ...)`)
- confidence: high

### ECON-10  Inventory branch: the design doc marks 50 per tier as proposed, the spec and the code mark it owner
- severity: low (doc-only)
- kind: b
- rule: "A new upgrade tree Inventory branch adds 50 per tier (5 tiers, **proposed**)." (DD:562) vs "`cap` = 80 (owner) + 100 with + Inventory (owner) + 50 per owned Inventory tier (owner), 5 tiers: 430 at most." (docs/BAG_AND_AUTOSELL_SPEC.md:8)
- code: src/shared/BagConfig.luau:2-3 `-- ... Numbers are placeholders except` / `-- BASE, PASS_BONUS and the tree's 50 per tier (owner 2026-11-04).`; values match both docs (80, 100, 50 x 5).
- player experience: none today; the question is whether 50 per tier may be tuned without the owner.
- test: none needed for the value (430 max is the same in all three); doc fix only
- existing test pins code value: not checked for the 50
- confidence: high

### ECON-11  `MoneyService.Start` still pays a WinPad to any runner part that touches it, with no win check
- severity: low
- kind: e
- rule: "Each track won pays its pad value straight into Money as the team crosses that track's finish" (DD:25); "**Loss** (NPC reaches a track's finish first): loser screen; back to the start track." and "**Player stops** ...: nothing more is paid" (DD:28-29)
- code: src/server/MoneyService.luau:136-143 `pad.Touched:Connect(function(hit) local player = MoneyService.PlayerFromPart(hit) if player then MoneyService.Collect(player, pad) end end)`; :102 `cash = math.floor(cash * GachaService.MoneyMulti(player))`; src/shared/TrackBuilder.luau:564 `winPad.CanTouch = true`; started live at src/server/Main.server.luau:148. `Collect` checks only a 5 s cooldown per pad, not the race result; NPC runs already pay at the finish through `MoneyService.Quote` (RaceService.luau:489).
- player experience: if the engine ever reports a touch between the runner rig and a pad (the rig is anchored and moved by CFrame, so it normally does not; not verified in Studio), that finish pays the pad a second time, and pays it on a lost race too.
- test: name `winpad_touch_pays_nothing_in_npc_run`; lives in `src/server/ServerTest/RaceProgressTests.luau`; assertion: after a lost Track 1 race, call the pad's touch path with a runner part: `flag("winpad_touch_pays_nothing", p.leaderstats.Money.Value == before, p.leaderstats.Money.Value, before)` (needs the touch handler reachable; today `MoneyService.Collect(p, pad)` pays)
- existing test pins code value: not checked
- confidence: medium

### ECON-12  A paid gift can go to a different recipient if its receipt is first refused and the buyer starts a new gift of the same product after 10 minutes
- severity: low
- kind: e
- rule: "so a paid gift is not lost or paid twice" (DD:193, written for `/newplayer`)
- code: src/server/GiftService.luau:140-146 `local stale = type(old) == "table" and not old.PurchaseId and not (type(old.At) == "number" and os.time() - old.At < GiftService.PENDING_TIMEOUT)` ... `record.Pending = pending`; :190-196 a receipt is routed to whatever `record.Pending` holds for that product id (`pending.ProductId ~= info.ProductId` is the only match test). `Pending.PurchaseId` is written only when the first route `UpdateAsync` succeeds (:198-203).
- player experience: needs a failed DataStore write on the first receipt try (the code returns `NotProcessedYet`, :207-209). If the buyer then gifts the same pack to someone else more than 600 s later, the late first receipt delivers to the second recipient; the second payment then finds no pending gift and is never delivered (`return nil` at :196 keeps answering `NotProcessedYet`).
- test: name `gift_late_receipt_keeps_first_recipient`; lives in `src/server/ServerTest/GiftTests.luau` (`Tests.gifting`); assertion: prepare to A, let the store fail once for receipt P1, advance 601 s, prepare the same product to B, process P1: `flag("gift_late_receipt_keeps_first_recipient", mailbox[A.UserId] ~= nil and mailbox[B.UserId] == nil)`
- existing test pins code value: no (GiftTests covers mailbox failure and duplicates, not a failed first route)
- confidence: medium (read from code; not run)

### ECON-13  Duels and weather ship with numbers that have no rule in this repo: the specs the code cites are absent
- severity: low
- kind: d
- rule: no rule found. `ls docs` has no DUEL_SPEC.md and no WEATHER_EVENTS_SPEC.md; DD:45 points at "IVS `docs/WEATHER_EVENTS_SPEC.md`"; duels appear in DD only in passing (e.g. DD:415-416 "Duels, exhaustion, a losing finish and daily login pay none.").
- code: src/shared/DuelConfig.luau:2 `-- Duels, player vs player (docs/DUEL_SPEC.md section 2). No stake: a duel moves no Money.` and :5-11 (cooldown 10 s, pick 15 s, invite 15 s, countdown 3 s, race timeout 180 s); src/shared/WeatherConfig.luau:5-7 `-- ... (docs/WEATHER_EVENTS_SPEC.md, "Schedule")` / `INTERVAL = 15 * 60` / `DURATION = 3 * 60`, :13-64 (Rain Luck x2; Night Money x2, NPC x1.25; Gold Rush Money x3; Aurora Luck x1.5, Money x1.5; equal chance of 5, src/server/WeatherService.luau:78). Same for `docs/OFFLINE_DOUBLE_SPEC.md`, `docs/SHOP_PURCHASES_SPEC.md`, `docs/GAMEPASS_SHOP_SPEC.md`, `docs/SAVE_SPEC.md` (cited in ShopService.luau:3, ShopPurchaseTests.luau:2-3, MoneyService.luau:53).
- player experience: none directly; these values (a x3 Money event, a x2 Luck event) can only be checked against tests, not against a rule.
- test: none (documentation gap); the values are pinned as below
- existing test pins code value: yes (weather: src/server/ServerTest/Phase2Tests.luau:86-91; duel: src/server/ServerTest/DuelTests.luau:29 `REQUEST_COOLDOWN = 10,`)
- confidence: high

### ECON-14  TEAM_AND_STAMINA_SPEC says the Stamina pack has ProductId 0; the config has a live id
- severity: low (doc-only)
- kind: b
- rule: "Robux pack `potion_stamina_pack` (x5 Stamina Potion III, ProductId 0 until the owner creates it)" (docs/TEAM_AND_STAMINA_SPEC.md:106-107)
- code: src/shared/MonetizationConfig.luau:102 `ProductId = 3728396292,`
- player experience: the Stamina pack shows a price and a Buy button, not "Coming soon".
- test: none (stale spec line)
- existing test pins code value: no
- confidence: high

### ECON-15  Two services write `PaidRandomRestricted`; a failed policy read during a gem or boss prompt switches paid Luck off after PassService has stopped retrying
- severity: low
- kind: e
- rule: "`Server/PassService` reads `PolicyService:GetPolicyInfoForPlayerAsync` at join and sets `PaidRandomRestricted`. A failed read counts as restricted until a retry succeeds." (docs/MONETIZATION_SPEC.md:50)
- code: src/server/ShopService.luau:283-284 `local restricted = not (ok and type(policy) == "table" and policy.ArePaidRandomItemsRestricted == false)` / `player:SetAttribute("PaidRandomRestricted", restricted)`, called on every `PromptBoss` / `PromptGems` (:301, :322) and at join (:393); src/server/PassService.luau:101-107 the retry loop ends once `policy` is true; src/server/GachaService.luau:780 `if PassService.PaidLuckAllowed(player) then` gates the VIP, Lucky and ULTRA Lucky luck.
- player experience: a player whose policy read fails once while pressing a gem pack or boss spawn button loses +0.10 / +1 / +2 pass Luck and sees "Not available" on luck items until another such press succeeds or they rejoin; nothing retries by itself.
- test: name `policy_failed_prompt_read_keeps_allowed`; lives in `src/server/ServerTest/ShopPurchaseTests.luau`; assertion: with `PaidRandomRestricted = false`, `ShopService.SetPolicy(function() error("down") end)`, `ShopService.PromptGems(p, "gems_1000")`: `flag("policy_failed_prompt_read_keeps_allowed", p:GetAttribute("PaidRandomRestricted") == false)`
- existing test pins code value: not checked
- confidence: medium

## Checked and found consistent
- DD:124-125 Stamina potion sources (Shop pack, daily login, codes), never Money -> MonetizationConfig.luau:97-105, DailyLoginConfig.luau:14, CodeConfig.luau:6; ShopService never awards Money.
- DD:179-181 up to 3 copies of each aura and trail, each at full price, one copy per slot -> MarketConfig.luau:123, MarketService.luau:79-88, 94-127 (cap test `>=`, full `item.Price` each time, no sell-back); pinned by SlotItemTests.luau:48-54, 75.
- DD:187 Saitamo base cruise 350; DD:545 999 Robux -> MonetizationConfig.luau:49; MonetizationTests.luau:74.
- DD:234 Speed Doubler passes removed -> not in MonetizationConfig.Gamepasses.
- DD:537 VIP +10% Money, +10% Luck -> GachaService.luau:774-782 (added to the additive part).
- DD:538 2x Auto-Roll halves the interval, floor 2 s becomes 1 s -> GachaService.luau:1042, UpgradeTree.luau:166.
- DD:539 Extra Roll I and II, 3 per tick -> GachaService.luau:464-467.
- DD:540 2x Money doubles race payouts -> GachaService.luau:881 (pads only; sales go through `MoneyService.Award` unscaled).
- DD:541 Lucky +1, ULTRA Lucky +2, additive -> GachaService.luau:783-784; off for restricted players (MONETIZATION_SPEC:51) -> :780.
- DD:543 Deep Stamina +25% additive -> GachaService.luau:777-778, StaminaConfig.luau:36.
- DD:544, 562 bag 80, + Inventory 100 -> BagConfig.luau:5-6, 21-23.
- DD:546 Server Luck unsold -> MonetizationConfig.luau:115-138 (`ProductId = 0`).
- DD:563 full bag blocks only rolls; grants ignore the cap -> GachaService.luau:389-392, 312-329; a full bag is `used >= cap` (:290), so the last space can be filled and no roll goes over.
- DD:566 auto sell `Chance` at most N, new discovery too, stays undiscovered; new save on at N = 1 -> BagConfig.luau:34-41, GachaService.luau:401-416, 1009-1011.
- DD:567 full bag with auto sell: rarer than N does not happen, Rolls and Turbo unmoved -> GachaService.luau:402-405.
- DD:568-570 last copy stays; sell spares; mass sell -> GachaService.luau:498-559 (count must be a whole number 1..Copies; NaN, inf, negatives, repeats refused).
- DD:571 sale prices not scaled -> GachaService.luau:412, 514, 551. BAG_AND_AUTOSELL_SPEC:40 price table -> BagConfig.luau:11-20 (Eternal 25,000 = DD:879).
- BAG_AND_AUTOSELL_SPEC:25 `SetAutoSell` n from 1 to 1e18 -> BagConfig.luau:7, 27-32.
- DD:610-611 count about 1 per 500 studs, Track 1 about 6, Track 10 about 44 -> PowerUpConfig.luau:10, 26 (2,952 / 500 -> 6; 21,994 / 500 -> 44).
- DD:613-616 Speed x1.2 for 1 s, may pass MAX_CRUISE -> PowerUpConfig.luau:7-8, RaceService.luau:590-591, 729.
- DD:617-620 Stamina hold 2 s, second pickup resets, no stacking -> PowerUpConfig.luau:9, RaceService.luau:738. POWERUP_SPEC:9 70 / 30 mix, 10%-90%, 150 gap -> PowerUpConfig.luau:11-13, 27-29 (gap holds for every length). POWERUP_SPEC vs DD 4.44: no contradiction found.
- DD:628 power-ups never saved, never pay Money -> RaceService.luau:212-214 (run state only).
- DD:939-940 restricted players -> PassService.luau:72-85, ShopService.luau:301, 322 (gem packs refused); SIDEKICK_SPEC gem pack prices 199 / 449 / 1,499 / 3,999 -> MonetizationConfig.luau:54-57.
- DD:946 pass ownership never saved -> PassService (attributes only).
- DD:414-416 daily task 5 Gems, weekly 25; daily login pays none -> GemConfig.luau:5-6, QuestService.luau:153, DailyLoginService (no Gems). Quest windows: UTC day; week starts Monday 00:00 UTC (QuestConfig.luau:67-80).
- DD:193 `/newplayer` keeps pending gifts and receipts -> PlayerData.luau:533.
- ProcessReceipt: one grant per PurchaseId, granted only after a save, in-flight and failed-save retries answered without a second grant -> ShopService.luau:134-165, 240-258; gift mailbox de-duplicates by PurchaseId (GiftMailbox.luau:26-27, PlayerData.luau:329).
- Codes: once per player, potions only -> ShopService.luau:352-362.
- Duels move no Money or Gems -> DuelService.luau:112-118 (only `DuelWins + 1`); no power-ups in duels (PowerUpTests.luau:175).
- Weather pick: 5 ids, equal chance (WeatherService.luau:78), every 15 min for 3 min.
- MONETIZATION_SPEC pass table (ids, prices, effects) -> MonetizationConfig.luau:40-49: all 10 rows match.

## Not checked
- Anything in Studio or on a live server: Roblox prompts, real receipts, whether `Touched` fires for the rig (ECON-11), whether the pass event can be forged (ECON-07).
- IVS documents (`~/Documents/RobloxGames/docs`) are not on this machine, so weather and duel numbers were not compared with their source.
- Offline tests were not run (`tools/lune/server_scenarios.luau`).
- VIP's -10% Sidekick summon cost, Gems spending, Relic and Sidekick selling (other slices); boss spawn product flow beyond receipt handling.
- Client display code (Details odds list, Shop cards) except where a server rule depends on it; section 6 odds percentages (`GachaConfig.Odds`) belong to the gacha slice.
- Stale section numbers in specs and comments (MONETIZATION_SPEC and BAG_AND_AUTOSELL_SPEC cite 4.35 / 4.36 for rules now in 4.39 / 4.41): noted, not filed.
- Quest targets and potion rewards (QuestConfig.luau:9-66): no rule states them, values not judged.

---

# Slice: Gems, Sidekicks (summon), Relics, Summon / Team Setup rules (commit a1e72285)

5 findings: 0 critical, 0 high, 1 medium, 4 low.

### SIDE-01  The rotation's Mythic never rotates: 4 listed Mythics (2 per world) can never be summoned
- severity: medium
- kind: a (also b: the "same Mythic in every slot" rule is written only in a test comment, not in the design doc or spec)
- rule: "Summon pool rotation (owner 2026-11-05): the pool rotates every 30 minutes, identical on all servers. Each rotation holds 1 Mythic, 2 Legendaries, 2 Rares and all Commons, plus 1 Secret" (docs/GAME_DESIGN_REQUIREMENTS.md:437). The spec lists three Mythics per world each at "0.5%" (docs/SIDEKICK_SPEC.md:53-55 `side_fist`, `side_knight`, `side_wyvern`; :171-173 `side_acrobat`, `side_brawler`, `side_general`) and "First three Sidekicks, for testing: ... Pochito, Igriz, Kaizel" (design doc :427). The only text behind the code: "Igriz as featured Mythic" (design doc :10), "Igriz is the featured Mythic" (SIDEKICK_SPEC.md:7), "Featured Mythic: Belleon" (SIDEKICK_SPEC.md:153, design doc :891). None says the featured Mythic is the Mythic of every slot.
- code: src/server/SidekickRotation.luau:45-48 `local featured = Config.Get(Config.FeaturedMythics[world])` / `if featured and featured.Rarity == "Mythic" and Art[featured.Id] and Art[featured.Id].Model then` / `rotation.Mythic = { featured.Id }`; src/shared/SidekickConfig.luau:8 `SidekickConfig.FeaturedMythics = { [1] = "side_knight", [2] = "side_general" }`. All six Mythics have a Model in src/shared/SidekickArt.luau, so the drawn Mythic is always overwritten.
- player experience: World 1 always offers Igriz, World 2 always Belleon. Purple Platina, Kaizel, Acro Silka and Kaijo No. 10 can never be summoned (pity pays "the rotation's Mythic", so pity cannot give them either), while the Index's Sidekicks page lists them. In World 1 (exactly 2 Legendaries and 2 Rares) the only thing the 30 minute rotation changes is the hidden Secret.
- test: name `w1_every_modelled_mythic_seen_over_200_slots`; lives in `src/server/ServerTest/SidekickRotationTests.luau`; assertion: `flag(prefix .. "seen_over_200_slots_" .. want[1], seen[want[1]] == true)` for every pool row with `want[2] == "Mythic"` (today the loop at :268-271 skips Mythics). Fails today; passes once the doc states "the featured Mythic fills every slot" (then the test is dropped) or the code rotates Mythics.
- existing test pins code value: yes, src/server/ServerTest/SidekickRotationTests.luau:210-211 and :273 `flag(prefix .. "featured_mythic_every_slot", featuredEverySlot, featured)`, comment "Owner 2026-11-12 (c4580fb ...): the same Mythic in every slot"; also SidekickPityTests.luau:56. Commit c4580fb4 is "Restore galaxy summon UI with character-specific auras"; no dated owner line in the design doc, spec or OWNER_QUESTIONS.md states it.
- confidence: medium (the owner may have decided this on 2026-11-12; the written rules do not record it)

### SIDE-02  Real source names ship in plain text in Sidekick and Relic server tests
- severity: low
- kind: f
- rule: "`catalog`: no real name in any id; the test keeps only hashes of the real names, never the names (owner 2026-10-28)." (docs/CHARACTER_GACHA_SPEC.md:295); change log "real-name checks in tests store hashes only" (docs/GAME_DESIGN_REQUIREMENTS.md:1077); src/server/ServerTest/CatalogTests.luau:95-96 "(owner 2026-10-28: the names never ship, not even in tests)".
- code: src/server/ServerTest/SidekickTests.luau:23-38 `local SOURCE_NAMES = { "pochita", "igris", "kaisel", "beru", "kasugai", "rika", "divine dog", "divine dogs", "star platinum", "kurama", "hawk", "ryuk", "chopper", "mahoraga", }`; src/server/ServerTest/RelicTests.luau:67 `local SOURCE_NAMES = { "sukuna", "gojo", "mahoraga", "sixeyes" } -- section 5; compared with letters only`. `default.project.json:35` maps all of `src/server` (ServerTest included) into the place. (Outside this slice, the same pattern: src/server/ServerTest/BossGuideTests.luau:16-22.)
- player experience: none in play; the published place file holds the "Based on" names the safeguard keeps out of the game.
- test: name `no_plain_source_names_in_tests`; lives in `src/server/ServerTest/CatalogTests.luau`; assertion: `flag("sidekick_tests_keep_hashes_only", type(require(script.Parent.SidekickTests).SOURCE_NAME_HASHES) == "table" and require(script.Parent.SidekickTests).SOURCE_NAMES == nil)` (the Sidekick and Relic name checks use the `{ length, hash }` rows CatalogTests uses).
- existing test pins code value: no
- confidence: high

### SIDE-03  Relic Common sell price: RELIC_SPEC says 5, code pays 2 (BAG spec says 2)
- severity: low (tunable: "**proposed**")
- kind: b
- rule: "pays Money by rarity through `MoneyService.Award`, not scaled by Money multis, using `BagConfig.SELL_PRICE`: Common 5, Rare 25, Epic 100, Legendary 500, Mythic 2,500, Secret 10,000 (**proposed**)" (docs/RELIC_SPEC.md:60). Other spec: "Common 2 (owner 2026-11-20, was 5)" (docs/BAG_AND_AUTOSELL_SPEC.md:40, written for characters).
- code: src/shared/BagConfig.luau:12 `Common = 2, -- audit 2026-11-20 (was 5)`; src/server/RelicService.luau:145 `local price = spec and not spec.Chest and BagConfig.SELL_PRICE[spec.Rarity]`
- player experience: selling a Common Relic (55% of every chest) pays $2, not the $5 the Relic spec lists.
- test: name `sell_price_common_as_spec`; lives in `src/server/ServerTest/RelicTests.luau`; assertion: `flag("sell_price_common_as_spec", BagConfig.SELL_PRICE.Common == 5, BagConfig.SELL_PRICE.Common, 5)` (or 2 once RELIC_SPEC is updated).
- existing test pins code value: no (RelicTests.luau:667-672 reads `BagConfig.SELL_PRICE` and only checks `price > 0`)
- confidence: high

### SIDE-04  Gems above 2^53 lose precision: at about 1e18 a summon costs nothing
- severity: low (not reachable by play; `/gems` admin command and a saved value up to 1e30 can reach it)
- kind: e
- rule: no rule found for a Gem cap (grep -n -i "gem" docs/GAME_DESIGN_REQUIREMENTS.md docs/SIDEKICK_SPEC.md shows none). Nearest: "Summon 1x costs 50 Gems; Summon 10x costs 500" (docs/SIDEKICK_SPEC.md:40).
- code: src/server/MoneyService.luau:15 `local MAX_MONEY = 1e30` ; :63 `local gems = math.min((player:GetAttribute("Gems") or 0) + math.floor(amount), MAX_MONEY)` ; :74 `gems -= math.floor(amount)` ; src/server/PlayerData.luau:195 `player:SetAttribute("Gems", cleanInt(data.Gems, 0, MAX_MONEY, 0))` ; src/server/AdminService.luau:277 `return n and n >= 0 and n <= MAX_MONEY and math.floor(n) or nil`. Checked offline (lune): `1e18 - 45 == 1e18` is true; `1e16 - 45` gives 9999999999999956 (charges 44).
- player experience: a balance set at 1e18 or more never drops when summoning (unlimited summons); between 2^53 and 1e18 each summon charges a rounded amount and small sell refunds (2 to 30) can be lost.
- test: name `gems_cap_keeps_whole_numbers`; lives in `src/server/ServerTest/GemTests.luau`; assertion: `flag("huge_gems_spend_exact", (function() local p = fresh(); p:SetAttribute("Gems", 2 ^ 53); money.AddGems(p, 1e18); local before = gems(p); money.SpendGems(p, 45); return before - gems(p) == 45 end)())`
- existing test pins code value: no (GemTests.luau:233 only checks `/gems 500`)
- confidence: high

### SIDE-05  SIDEKICK_SPEC contradicts itself and section 6 on "exactly 100%"
- severity: low (doc only; the code follows the stricter text)
- kind: b
- rule: "shows every outcome with its odds as a percentage (summing to exactly 100%) before purchase" (docs/GAME_DESIGN_REQUIREMENTS.md:936-937, section 6, fixed). Spec A: "opens a text dialog of the outcomes (no silhouette row, no exact-100% rounding required; the odds are still shown before any summon)" (docs/SIDEKICK_SPEC.md:11, owner 2026-11-12). Spec B: "the shown rates sum to exactly 100%" (docs/SIDEKICK_SPEC.md:100, owner 2026-11-20).
- code: src/client/SummonPanels.luau:413-415 `-- (Rotation.Odds, the roll weights), rounded so the shown numbers sum to exactly 100%.` and :443 `local steps = exactShares(values)`
- player experience: none today (Details sums to exactly 100%); a later edit following SIDEKICK_SPEC.md:11 would break section 6.
- test: name `details_rates_sum_exactly_100`; lives in `src/client/UiTest/UiSidekicks.luau`; assertion: sum of every Details unit row's shown percent `== 100` (exact, no tolerance). Passes today in code; the doc line :11 is what must change.
- existing test pins code value: not verified line by line (UiSidekicks.luau header :19 describes the Details states)
- confidence: high

## Checked and found consistent
- 4.35 "exactly five sources" (design doc :414-416) -> every `AddGems` call in src/server: RaceService.luau:496 (win branch only), QuestService.luau:153, ShopService.luau:216 (gem packs), SidekickService.luau:145 and :224 (auto-sell and hand sell), BossEventService.luau:321 (`stage ~= 1`, only `big_raga` has `Stages = 2`, BossCatalog.luau:20/45/86). No Gems in DuelService, DailyLoginService, CodeConfig, GiftService, RebirthService. `/gems` is an admin command.
- Duels, exhaustion, a losing finish, pad payouts pay none (design doc :415-416) -> RaceService.luau:482-499; pinned by GemTests.luau:152-196.
- Track n pays n, first clear 10 x n by `BestTrack` (SIDEKICK_SPEC.md:20) -> GemConfig.luau:9-16, RaceService.luau:493-499; rebirth does not touch `BestTrack` or Gems (GemTests.luau:266-269). World 2 first clear pays again (design doc :854) through the per-world `BestTrack`.
- Daily 5 / weekly 25 (SIDEKICK_SPEC.md:21) -> GemConfig.luau:5-6, QuestConfig.luau:17-64; claim once (QuestService.luau:144-153).
- Gem packs 1,000/199, 2,500/449, 10,000/1,499, 30,000/3,999 (SIDEKICK_SPEC.md:24-29) -> MonetizationConfig.luau:54-57.
- Restricted players cannot buy packs (SIDEKICK_SPEC.md:36, section 6 :939) -> ShopService.luau:322-323; unclear policy answer counts as restricted (:283).
- Summon 50 / 500, VIP 45 / 450 (SIDEKICK_SPEC.md:40, design doc :430) -> SidekickConfig.luau:11-12, SidekickService.luau:172-175; count must be 1 or 10 (:178).
- Rebirth 2 unlock, one free summon, never auto-sold, refusal does not use it up (design doc :424, SIDEKICK_SPEC.md:42, :132) -> SidekickConfig.luau:14, SidekickService.luau:124, :151-153, :192-207.
- HUD entries from rebirth 1 (design doc :423) -> SidekickConfig.luau:15 and its client readers.
- Listed odds sum to 100; every per-row value in SIDEKICK_SPEC tables (:46-57, :65-67, :164-175): rarity, odds, movement, cruise, stamina, hit, sell -> SidekickConfig.luau:25-354 (all 27 rows match).
- Rotation: 1800 s UTC slots, same on all servers, 2 Legendaries, 2 Rares, all Commons, 1 Secret, model-less rows out, remainder 1.001% split across Commons, sums to 100 (SIDEKICK_SPEC.md:72-77) -> SidekickRotation.luau:13, :29-76 (offline check: Commons 24.49967%, sum 100). Rolled odds are the published odds (SidekickService.luau:82-93 uses `Rotation.Odds`; `Config.Roll` normalises by the total).
- Luck never affects summons (design doc :429) -> `SidekickConfig.Roll` reads only its arguments; SidekickService never calls GachaService.Roll/Luck.
- Pity 300 / 100, threshold on the 300th / 100th summon, Mythic resets only its own count, Mythic wins a tie and the Legendary pays next, Secrets reset nothing, free summon counts, refused summon moves no count, saved per player, counts wait when the tier is not on offer (design doc :438, SIDEKICK_SPEC.md:80-82, :160) -> SidekickConfig.luau:16-17, :369-377, SidekickService.luau:112-149, :405-406, PlayerData.luau:398-399; pinned by SidekickPityTests.luau:40-41, :168-252, :379-443.
- Details shows updated odds when a guarantee is due, split evenly as the server picks (section 6 :938) -> SummonPanels.luau:424-440, SidekickService.luau:100-108.
- Bag 50, each summon its own entry, room needed after auto-sell, boss drop may overflow (design doc :432, SIDEKICK_SPEC.md:130-131, RELIC_SPEC.md:55) -> SidekickService.luau:132-134, :279-303.
- Sell: Gems refund under the cost (max 30 vs 45 VIP), equipped never sold, unknown id not sold (design doc :434) -> SidekickService.luau:210-227. Selling cannot create net Gems from paid summons; the free summon and boss drops sell for 2 to 30 Gems once each (within "selling a Sidekick").
- Equip one per character, replace returns the old item (design doc :440) -> SidekickService.luau:253-276, RelicService.luau:99-125.
- Sidekick cruise and stamina gain, speed inside MAX_CRUISE (design doc :421-422, :184) -> GachaService.luau:827-830, RaceConfig.luau (Cruise `math.min(..., MAX_CRUISE)`), RaceService.luau:311-325, GachaService.luau:852-860.
- Relics: 6 per boss, stat counts 1/1/2/3/4/6, priorities, universal Secret, all odds and bonuses of RELIC_SPEC.md:8-13, :19-25, :34-39, :46-52 -> RelicConfig.luau:11-152, :177-228 (both tables sum to 100; SidekickChance 0.00001 / 0.0001 = 0.001% / 0.01%).
- Relic sold for Money never Gems, worn not sold, chest not sold or equipped, Money first then removal (design doc :526, RELIC_SPEC.md:57-60) -> RelicService.luau:133-160, :112-114.
- Relic stat rules: Speed/Stamina on the wearer, Money/Luck while on the Team added like the tree bonus (RELIC_SPEC.md:63-65) -> GachaService.luau:790-797, :827-828.
- Chest opening: removes the chest, 1 Relic at its table, separate Sidekick roll (RELIC_SPEC.md:55) -> RelicService.luau:76-96.
- Team Setup contract: `TeamQuickPick` ordering, validation, 0.5 s cooldown, read-only (docs/team_setup_contract.md:50-55) -> GachaService.luau:689-735, :1253-1266, :34.
- 4.45 numbers "Many 500, Once 50", "+1K Gems / +2.5K Gems" (design doc :693, :707) -> SidekickConfig.luau:11-12, MonetizationConfig.luau:54-55.
- Sidekick and Relic ids and display names in src/shared carry no real name (section 5); no "Based on" field in SidekickConfig or RelicConfig.
- Remotes refuse before the save loads and while travelling (DataLoaded off), so a sale cannot lose its Gems to the travel freeze (SidekickService.luau:433-436, WorldTravel.luau:7).

## Not checked
- Look, layout, motion and labels of the summon page, Team Setup page, reveal, altar and transitions (4.45 and the client side of docs/team_setup_contract.md), including whether the contract's instance names still match the current client.
- Boss-event use of Sidekick Damage / Hit interval and Relic Damage / Attack Speed (4.37, boss slice).
- ShopService receipt commit / retry path for gem packs beyond reading it (shop slice).
- Client Auto summon loop timing, History, gem pack bonus badges.
- Tests were read, not run (no Studio; server_scenarios not executed).
- Whether `Random.new(slot * 1000003)` seeds identically across server builds (engine behaviour).

---

# Boss events audit (slice BOSS) - commit a1e72285

Scope read in full: `docs/GAME_DESIGN_REQUIREMENTS.md` 447-523 (4.37) and 413-419 (4.35), `docs/BOSS_EVENT_SPEC.md`
(flow, run rules, Dodge bar, Phase 2, rewards, team HUD, arena table, Elf Mage, Golden King, cards, paid spawn, saved
data), `docs/BOSS_GUIDE_SPEC.md`, `src/server/BossEventService.luau` (all 1,279 lines), `BossGate.luau`,
`BossGuide.luau`, `src/shared/BossEventConfig.luau`, `BossCatalog.luau`, `BossArenaConfig.luau`, `BossDodge.luau`,
`BossOsu.luau`, `BossGateConfig.luau`, `BossGuideConfig.luau`, the paid path in `src/server/ShopService.luau` 131-322
and `MonetizationConfig.BossSpawn`, and the grant paths `RelicService.GrantChest/Grant/OpenChest`,
`MoneyService.Award/AddGems`, `SidekickService.GrantDrop`.

Result: no fixed gameplay or economy number in the boss slice differs from the rules. All six findings are low:
two arithmetic/idempotency edge cases and four doc-side contradictions. Nothing was run in Studio; the edge cases are
read from the code, not reproduced.

### BOSS-01  Leave then rejoin before 3:00 gives a nearly dead boss up to 7,500 HP back
- severity: low
- kind: e (and d: rejoining has no rule)
- rule: "HP = 7,500 x players in the arena (owner 2026-11-06): a joiner adds 7,500 to both max and current HP. A leaver before teleporting closes removes 7,500 from both, never below 1 current HP (**proposed**)." (docs/BOSS_EVENT_SPEC.md:12). Rejoining: no rule found (`grep -n -i rejoin docs/BOSS_EVENT_SPEC.md docs/GAME_DESIGN_REQUIREMENTS.md` has no boss hit; the test brief says "NOT pinned, no rule found, implementer picks and reports: ... rejoining after leaving", src/server/ServerTest/BossEventTests.luau:114-115).
- code: src/server/BossEventService.luau:998 `event.Hp = math.min(math.max(event.Hp - Cfg.HpPerPlayer, 1), event.MaxHp)` and :845-846 `current.MaxHp += Cfg.HpPerPlayer` / `current.Hp += Cfg.HpPerPlayer`. Join is refused only by `elapsed >= Cfg.JoinSeconds or event.Stage == 2` (:782), so a leaver can come back in Phase 1 before 3:00. The floor is not symmetric: with 2 players and the boss at 100 / 15,000, a leave gives 1 / 7,500 and the rejoin gives 7,501 / 15,000. Each leave and rejoin while current HP is under 7,500 sets it back to 7,501; the remote cooldown is 0.25 s (:43).
- player experience: between 1:03 and 3:00 one player (or one who leaves and comes back for any reason) can undo up to 7,499 damage per cycle, so a strong server cannot finish Phase 1 before 3:00 while someone cycles; the rejoiner's own damage counter also restarts at 0. No HP or reward is created for anyone. Closed after 3:00 and in Phase 2.
- test: name `low_leave_rejoin_keeps_hp`; lives in `src/server/ServerTest/BossEventTests.luau` (after `low_leave_lowers_max`, line 2478); assertion: `S.Join(b); near("low_leave_rejoin_keeps_hp", S.State().Hp, low)` (today 7,501 against `low` <= 3,750)
- existing test pins code value: partly. The floor is pinned (BossEventTests.luau:2477 `eq("low_leave_floor_of_1", S.State().Hp, 1)`); a leave followed by a rejoin of the same player at the floor is not tested.
- confidence: high (arithmetic read from the code; not run)

### BOSS-02  A paid boss credit can be spent while its receipt has never been saved, so one purchase can start two events
- severity: low
- kind: e
- rule: "A receipt commits a saved `BossCredit`, then starts the event if the server is idle. Otherwise Spawn boss reads "Spawn boss (ready)", to use once inactive. A retry or a second buyer never loses or doubles a paid start." (docs/BOSS_EVENT_SPEC.md:201)
- code: src/server/ShopService.luau:163-164 `unsaved[purchaseId] = true` / `return Enum.ProductPurchaseDecision.NotProcessedYet` keeps the credit attribute after a failed save; :207 `creditsInFlight[player] = creditsInFlight[player] > 1 and creditsInFlight[player] - 1 or nil` then clears the only guard, so :181 `if creditsInFlight[player] then return false, "Please wait"` no longer refuses and `UseBossCredit` starts the event (:191-197; :196 `pcall(save, player)`, result ignored). If no later save of that session succeeds, the stored record holds neither the purchase id nor the spent credit; Roblox sends the receipt again next session, `table.find(s.Receipts, purchaseId)` (:246) misses, and `processBoss` grants and starts again.
- player experience: only when every save for that buyer fails from the purchase to the end of the session (a DataStore outage or a throttled key): 149 Robux then start two events on two servers. The opposite case, losing a paid start, cannot happen.
- test: name `fail_unsaved_credit_not_spendable`; lives in `src/server/ServerTest/BossPaidTests.luau` (section `save_failure`, after `fail_receipt_kept`, line 310, while `failSave` is still true); assertion: `eq("fail_unsaved_credit_not_spendable", (Shop.UseBossCredit(p)), false)` followed by `eq("fail_unsaved_no_event", active(), false)`
- existing test pins code value: no for this order. BossPaidTests.luau:307-316 pins that the credit is kept and that it is used after the retry is granted; :329-331 pins that a failed save of the use still grants. Neither uses the credit before a save holds it.
- confidence: medium (needs a whole session of failed saves; read from the code, not reproduced)

### BOSS-03  A death (or avatar reset) takes the player out of the event; the design doc allows only the leave option
- severity: low
- kind: a (and b)
- rule: "Everyone returns to the spawn at the end. A player can also leave the battle at any time with a leave option; there is no other early exit (owner 2026-11-05). Exhaustion never removes a player" (docs/GAME_DESIGN_REQUIREMENTS.md:461). The spec reads differently: "A death or leave mid-event does not break the player's return." (docs/BOSS_EVENT_SPEC.md:20)
- code: src/server/BossEventService.luau:269-271 `RunnerService.GetCharacter(player):FindFirstChildOfClass("Humanoid").Died:Once(function()` / `BossEventService.Leave(player, "Death")`. Nothing turns the reset button off (`grep -rn ResetButtonCallback src` has no hit). Leave pays nothing for a phase not yet defeated (:1002 pays the popup only `if member.Paid[1]`), and Join after 3:00 or in Phase 2 is refused (:782).
- player experience: a player who resets the avatar, or dies for any reason, in the arena is out for good after 3:00 and loses the reward of the phase in progress, whatever damage they dealt.
- test: name `death_is_not_an_early_exit`; lives in `src/server/ServerTest/BossEventTests.luau` (beside `death_out_of_event`, line 2600); assertion: `eq("death_is_not_an_early_exit", S.IsIn(dead), true)` (or the reverse rule written into 4.37, which makes the existing check the rule)
- existing test pins code value: yes (BossEventTests.luau:2599-2602 `S.Leave(dead, "Death")`, `eq("death_out_of_event", S.IsIn(dead), false)`; the brief at :19 lists reason "Death")
- confidence: medium (the hook is certain; whether a held avatar can die other than by reset was not tested in Studio)

### BOSS-04  Phase 2 adds 2:06 to the event timer in the spec and code; the design doc says 2 minutes
- severity: low
- kind: b
- rule: "The event lasts 8 minutes in total (owner 2026-11-05), and Phase 2's start adds 2 fresh minutes (owner 2026-11-06)" (docs/GAME_DESIGN_REQUIREMENTS.md:457) and "2 fresh minutes are added to the event's timer" (:502). Spec: "Phase 2 | Runs to the old end plus the scream plus 2 minutes (owner 2026-11-06), so at most 10:06." (docs/BOSS_EVENT_SPEC.md:15)
- code: src/server/BossEventService.luau:612 `current.EndsAt += Cfg.ScreamSeconds + Cfg.Phase2ExtraSeconds` (6 + 120, src/shared/BossEventConfig.luau:45-46)
- player experience: the timer shown at the top left gains 2:06, not 2:00, when Fully Adapted Raga appears; the 6 s are the scream, in which nobody deals damage, so fighting time gained is 2:00.
- test: name `stage_2_adds_two_minutes`; lives in `src/server/ServerTest/BossEventTests.luau`; assertion: `eq("stage_2_adds_two_minutes", S.State().EndsAt, endBefore + Cfg.Phase2ExtraSeconds)` with `endBefore` read just before the hit that defeats Phase 1 (fails today by `Cfg.ScreamSeconds`)
- existing test pins code value: yes, as a contract line (BossEventTests.luau:94-95 "EndsAt = old end + ScreamSeconds + Phase2ExtraSeconds")
- confidence: high

### BOSS-05  BOSS_EVENT_SPEC gives the Golden King's locked FOV as 60 in one place and 80 in another
- severity: low (value is **proposed**; doc-only)
- kind: b
- rule: "Camera: event FOV locked at 100 for the whole event (60 in the Golden King's arena, owner 2026-11-12, design doc 4.37 "Rework approvals"; 100 in the others)" (docs/BOSS_EVENT_SPEC.md:34) against "Camera (owner 2026-11-12, after playing; replaces eye 19.5, pitch 13, FOV 60): yaw 75, zoom 40, FOV 80, eye 10, pitch 8 (**proposed**, tuned in Studio; his arena only" (docs/BOSS_EVENT_SPEC.md:190) and "at his own value there (80 after the 2026-11-12 change) and 100 in the other arenas" (docs/GAME_DESIGN_REQUIREMENTS.md:518)
- code: src/shared/BossCatalog.luau:123 `Camera = { Yaw = 75, Pitch = 8, Zoom = 40, Eye = 10, Fov = 80 },` and src/shared/BossEventConfig.luau:34 `BossEventConfig.CameraFov = 100`
- player experience: none in game (code follows the design doc and spec line 190); a reader of spec line 34 gets the replaced value.
- test: name `spec_king_fov_one_value`; lives in `src/server/ServerTest/BossKingTests.luau` only as a doc check if the repo wants one; the code side is already asserted. Assertion in that file's style: `eq("camera_fov_80", cam.Fov, 80)` (passes today; the fix is the spec line)
- existing test pins code value: yes (BossKingTests.luau:860 `eq("camera_fov_80", cam.Fov, 80)`, :866 `eq("event_fov_still_100", Cfg.CameraFov, 100)`)
- confidence: high

### BOSS-06  Design doc says the popup gives 3 minutes to teleport; spec and code close the invite popup after 3 seconds
- severity: low (doc wording; the 3 minute teleport window itself matches)
- kind: b
- rule: "Every 30 minutes (per server), a popup gives players 3 minutes to teleport to the event, or decline." (docs/GAME_DESIGN_REQUIREMENTS.md:456) against "0:00-3:00, plaza | The invite shows for 3 s (owner 2026-11-05), then closes. Until teleporting closes, the Bosses button at the very top left glows and pulses in size." (docs/BOSS_EVENT_SPEC.md:9). No 3 second invite rule in the design doc (searched 4.37 and the change log for "invite").
- code: src/shared/BossEventConfig.luau:15 `BossEventConfig.InviteSeconds = 3 -- owner: then teleporting stays open from the Boss button` and :11 `BossEventConfig.JoinSeconds = 180 -- teleporting closes and HP locks`; server side src/server/BossEventService.luau:782 `if elapsed >= Cfg.JoinSeconds or event.Stage == 2 then`
- player experience: the Teleport / Decline popup is on screen for 3 seconds; after that the only way in is the Bosses button (hidden below rebirth 1) or, in World 2, the gate, until 3:00.
- test: name `invite_seconds_is_3` exists; lives in `src/client/UiTest/UiBossEvent.luau`; assertion: `check(res, "invite_seconds_is_3", Cfg.InviteSeconds, 3)` (passes today; it would have to read 180 if the design doc line is the rule)
- existing test pins code value: yes (src/client/UiTest/UiBossEvent.luau:892)
- confidence: high

## Checked and found consistent
- 4.37:456 every 30 minutes per server -> BossEventConfig.luau:8 `IntervalSeconds = 1800`; fixed grid, a mark inside an event is skipped, a purchase does not move it (spec:18) -> BossEventService.luau:1189-1198
- 4.37:456 no Sidekick, locked out -> BossEventService.luau:788-791 (`AutoTeam` empty -> "Needs a Sidekick"); ShopService.luau:189, 313
- 4.37:457-460 prep 60 s, join closes 3:00 or at Phase 1's defeat, total 8:00, rise 1.5 s, fight at 3 s -> BossEventConfig.luau:10-18; BossEventService.luau:782, 1083-1100
- 4.37:458, 460 saved team if still valid, else auto team; no edits after the spawn -> BossEventService.luau:468-482, 498-500, 815, 1086
- 4.37:462 a player in a duel can teleport in -> BossEventService.luau:806-809
- 4.37:464 149 Robux, not buyable during an event, needs a Sidekick -> MonetizationConfig.luau:154-158; ShopService.luau:308-314; receipt recorded once, retry answered without a second grant -> ShopService.luau:134-165, 246-259
- 4.37:469 Slice 15% / 30%, statuses 15 s / 20 s, Adapted 10%, stacking, Vulnerable x1.5 -> BossEventConfig.luau:20, 50, 56-59; BossEventService.luau:687-700. Note: an undodged Slice sets Vulnerable again, so every undodged Slice after a player's first hit costs 22.5% / 45% until Phase 2 starts (pinned, BossEventTests.luau:1630, 3650)
- 4.37:470 one boss at random per event, uniform over 3 -> BossEventService.luau:260-265; BossCatalog.luau:13
- 4.37:471-473 lightning 20%, barrage 30%, golem 1,000 HP per player, golem hit 15% and 20% less damage, boss immune while it stands -> BossCatalog.luau:47-62; BossEventService.luau:122-142, 651-658
- 4.37:472 3 circles, 0.9 s apart, ring 1.5 s -> BossOsu.luau:8-15 (tolerance 0.35 s and leads as spec:161-162)
- 4.37:475, 478 lane cap 100 studs/s in the colosseum and the King's arena, none in the sky arena -> BossArenaConfig.luau:102, 124
- 4.37:479-481 Gates 20%, Enuma Elish 40%, Shield Gates no cost and no bar, Fortified 40% from everyone until his next move -> BossCatalog.luau:89-105; BossEventService.luau:206-218, 704-707, 907-910
- 4.37:476, 483 mage and king: one stage, own chest, Phase 1 Money -> BossCatalog.luau:45, 63, 86, 107; BossEventService.luau:315-322
- 4.37:487 Dodge bar 1 to 2 s, faster in Phase 2 -> BossDodge.luau:12 (1.5 / 1.1); one press per move, server window -> BossEventService.luau:890-931
- 4.37:490 7 lanes -> BossArenaConfig.luau:10, 87, 112; an 8th player is refused -> BossEventService.luau:803-805
- 4.37:492 team exhausted wait 8.5 s -> BossEventConfig.luau:13
- 4.37:493 per-character hits, speed scale at most +100% -> BossEventConfig.luau:81-83; BossEventService.luau:524-532; overkill clamped -> :651
- 4.37:494 HP grows with players until teleporting closes, then locks -> BossEventService.luau:845-846, 995-999 (7,500 per player, spec:12)
- 4.37:502 Phase 2: Phase 1's pay at once, 6 s scream, HP = Phase 1 max + 50,000, exhausted team revives at the scream's end -> BossEventConfig.luau:44-47; BossEventService.luau:605-625
- 4.37:503 only a defeat pays; 5% of the phase's own HP; 100,000 Money; 1,000 Gems; Phase 1 timeout pays nothing; a leaver keeps Phase 1 only -> BossEventConfig.luau:48-52; BossEventService.luau:577-588, 1053-1062, 1001-1004. Each stage is paid from one place once; a rejoin cannot be paid twice (Join is closed in Phase 2)
- 4.35:415 1,000 Gems for Fully Adapted Raga, paid spawns included -> BossEventService.luau:321 (no check of `Source`)
- 4.37:505 Sidekick roll 0.001% / 0.01%, may overflow the bag -> RelicConfig.luau:192, 203, 214, 225; RelicService.luau:91-94; SidekickService.luau:294-303
- Chest tables sum to 100: Phase 1 lists 55 + 28 + 12 + 4 + 0.9 + 0.1 (RelicConfig.luau:16-59), Adapted 38.5 + 30 + 20 + 8 + 3 + 0.5 (:177)
- 4.37:448-455 gate and guide on in World 2 only, guide silent below rebirth 1, text only -> BossGateConfig.luau:14-15, 48-50; BossGuideConfig.luau:15-31; BossGuide.luau (no remote)
- BOSS_GUIDE_SPEC lines table -> BossGuideConfig.luau:34-64 (word for word; 30 and 5 read from config)
- 4.36:426 a Sidekick is the only event lock (no server rebirth check on Join) -> BossEventService.luau:775-791
- World travel leaves the event before the freeze -> WorldTravel.luau:52
- World 2 arena heights and sites (spec:102, 162) -> BossArenaConfig.luau:14, 84
- Section 5: boss ids and names (`boss_raga` / Big Raga, `boss_mage` / The Elf Mage, `boss_king` / The Golden King) carry no source name; source names in `src/` only as banned-word lists in tests (BossGuideTests.luau:16-21). "Enuma Elish" and "Key of Babylon" are shown to players, as 4.37:480, 482 write them

## Not checked
- Client drawing, layouts, key frames, effects and every visual rule (4.37:507-522 and the spec's "Animation rework").
- Relic bonuses, Relic names and 4.38 as a whole (only chest odds sums and the Sidekick roll were read).
- The move schedules baked in `src/late/Boss*Poses.luau` beyond the event times (cycle lengths 32.55 s and 38.85 s were not recomputed).
- The invite popup, the Bosses popup and its Details odds (client UI), and whether a rebirth 0 player sees the invite.
- `AdminService` boss commands and analytics events.
- Nothing was run: no Studio, and the offline suites (`tools/lune/server_scenarios.luau`) were not executed for this slice.
- OWNER_QUESTIONS 2026-11 item 3 (Awakening stars raise boss damage through cruise) is still open with the owner; not reported.

---

# World 2 and cross-world rules: audit findings (commit a1e72285)

Slice: design doc 4.47 (lines 813-893), 4.9 (135-148), 4.25 (351-354); `docs/WORLD2_SPEC.md` (Place, Save, Travel and
gate, World HUD and welcome, Tracks, Rewards, Cast in game, Awakening, Release notes); `docs/WORLD2_CAST.md`.

Result in one line: no code number, cost, odds value, unlock condition or reward table in this slice differs from the
written rules. All 43 World 2 character files match the three spec tables (id, name, rarity, category, Chance,
SpeedMulti). The 7 findings below are interactions between two rules, behaviour with no rule, arithmetic limits and
doc-only contradictions. Offline runs at this commit: `world2_tracks`, `world2_cast`, `world2_sendback`, `awakening`,
`world2_team`, `world2_rewards`, `world_id_race` all pass in World 1 and World 2 (0 failures).

Already raised in `docs/OWNER_QUESTIONS.md` and so NOT repeated here: World 2 Money step x2 vs x1 (2026-11-24 item 1),
stars give no cruise past the 800 cap (item 2), stars raise boss damage (item 3), upgrade gates read World 2's own
`BestTrack` (item 4), odds near 1 in 9e18 below `Random:NextNumber` resolution (w2-cast item 9), emphasized roll counts
World 1 discoveries (roll_anim item 1), Eternal exactly 9e18 (answered).

---

### W2-01  Boss events in World 2: a carried World 1 team hits weaker and runs at x0.1, while the rule says boss events run "unchanged"
- severity: medium
- kind: b (two rules meet; d for the resulting behaviour)
- rule: "Boss events in World 2 (owner 2026-11-24): World 1's boss events run in World 2 unchanged (except the sky arena's height, World 2 about 2,330, owner 2026-11-27), with a team of 3 as in" (docs/GAME_DESIGN_REQUIREMENTS.md:865) and "A World 1 character (Saitamo included) runs at x0.1 of its final cruise in World 2." (docs/GAME_DESIGN_REQUIREMENTS.md:882; x0.1 is marked **proposed** at line 833-834). Boss hit rule: "Speed scale (**placeholder**) = 1 + min(1, cruise / 800), from that character's cruise, so at most +100%." (docs/BOSS_EVENT_SPEC.md:35). No rule says whether the x0.1 carry applies inside a boss event (grep `x0\.1|CARRY|carried` over docs/BOSS_EVENT_SPEC.md, docs/OWNER_QUESTIONS.md, docs/BUGS.md: no boss hit).
- code: src/server/BossEventService.luau:530-531 `local cruise = GachaService.CruiseFor(player, id, slot, team)` / `return spec.Damage * RelicService.Multi(player, id, "Damage") * Cfg.SpeedScale(cruise), spec`; src/shared/RaceConfig.luau:66-67 `local carry = (world or WorldConfig.Id) == 2 and spec and spec.World == 1 and RaceConfig.CARRY_CRUISE or 1` / `return math.min(base * category * multi, RaceConfig.MAX_CRUISE) * carry`; src/shared/BossEventConfig.luau:82 `return 1 + math.min(1, cruise / FULL_SCALE_CRUISE)`.
- player experience: the same World 1 character with the same Sidekick and Relic deals less per hit in a World 2 boss event than in World 1: at cruise 800 the scale is 2.0 in World 1 and 1.1 in World 2 (80 studs/s), 45% less damage; its lap speed in the sky arena (no speed cap) is also x0.1. Boss damage decides event rewards and the damage share. World 2 characters and the starters are not affected.
- test: name `boss_hit_same_in_both_worlds`; lives in `src/server/ServerTest/World2CastTests.luau` (`world2_cast`, runs in both places); assertion: `flag("boss_hit_same_in_both_worlds", near(BossEventConfig.SpeedScale(GachaService.CruiseFor(p, "leaf_hero", 1)), BossEventConfig.SpeedScale(RaceConfig.Cruise(CharacterCatalog.Get("leaf_hero"), multi, 1))))` (World 2: 1.1 against 2.0 today for a capped character; passes once the owner either exempts boss events from the carry or writes that the carry applies there and the test is turned round).
- existing test pins code value: partly. src/server/ServerTest/BossEventTests.luau:29 pins "A hit = Worn(team[slot]).Damage x RelicService.Multi(player, id, "Damage") x Cfg.SpeedScale(GachaService.CruiseFor(player, id, ..." in whichever place it runs; no test compares the two worlds.
- confidence: high on the mechanics, medium on whether "unchanged" was meant to cover damage.

### W2-02  An arrival that may not enter World 2 plays there unfrozen until the arrival check decides, and keeps what it earned
- severity: low
- kind: d
- rule: "Gate: a World 2 gate stands in the World 1 spawn plaza. It is **locked for everyone** for now ("COMING SOON"); admins travel with `/world2` and back with `/world1`." (docs/GAME_DESIGN_REQUIREMENTS.md:816). Spec: "An admin check that fails ("unknown") is asked again up to `ADMIN_RECHECKS` times, then the player counts as no admin." (docs/WORLD2_SPEC.md:156-157) and "Every other key, per world and shared, is written together as before (`Fold` `keep`, while the player's runtime attribute `SendingBack` is on; not saved)." (docs/WORLD2_SPEC.md:119-121). No rule says whether such an arrival may roll, run or be paid while it waits (grep `SendingBack` in src outside tests: only src/server/PlayerData.luau:458 and src/server/WorldTravel.luau).
- code: src/server/WorldTravel.luau:328-334 `if unknown and recheck < WorldTravel.ADMIN_RECHECKS then task.delay(WorldTravel.ADMIN_RECHECK, function() ... WorldTravel.Arrived(player, recheck + 1)` (the player is not frozen meanwhile; `ADMIN_RECHECK = 10`, `ADMIN_RECHECKS = 6`, lines 111-112); src/server/WorldTravel.luau:350-351 `while player.Parent and not decided() and os.clock() < deadline do task.wait(0.5)` (the check polls, so up to 0.5 s plus the rank lookup passes between `DataLoaded` and the freeze for every refused arrival); src/server/MoneyService.luau:38-39 `return player:GetAttribute("Travelling") == true` (the only pay guard); src/server/GachaService.luau:385 `if player:GetAttribute("Travelling") == true then` (the only roll guard).
- player experience: a non-admin who lands in the World 2 place (BUGS.md w2-sendback-stale-team names the path: "A non-admin who joins the World 2 place directly") while group rank lookups fail can play World 2 for about 60 s plus lookup time: auto-rolls from the World 2 pool (the characters and their Index stat points are shared and stay), a won Track 1 pays $63,281,250,000 x Money multi and first-clear Gems, and all of it is saved before they are sent back. With lookups working the window is at most about 0.5 s (one auto-roll tick at most). The gate being closed does not stop either.
- test: name `unknown_arrival_is_not_paid`; lives in `src/server/ServerTest/World2SendBackTests.luau` (`world2_sendback`, after `unknown_not_sent_yet`); assertion: `flag("unknown_arrival_is_not_paid", require(Server.MoneyService).Award(unsure, 100) == nil and require(Server.GachaService).RollTick(unsure) == nil)` (both succeed today; passes once a rule says a waiting arrival earns nothing and the code follows, or is dropped if the owner rules that it may play).
- existing test pins code value: yes, for the save only: src/server/ServerTest/World2SendBackTests.luau:124-129 `"unknown_world2_progress_kept"` (`uw.BestTrack == 3 and u.Gems == 500`) and :100-101 `guest_world2_progress_kept`, `guest_gems_kept`. Nothing pins earning during the wait.
- confidence: medium (read from code; the "unknown" branch needs Roblox's group API to fail, which a player cannot force).

### W2-03  Money past 2^53 (about 9.007e15) is no longer exact: small awards and small prices round away
- severity: low
- kind: e
- rule: "Limits: all are whole numbers below 2^53 (exact in a double) and far under the Money cap (1e30, `MoneyService`, `PlayerData`)" (docs/WORLD2_SPEC.md:231-232). That sentence covers the pad `Cash` only; no rule covers the balance (grep `2^53|1e30|money cap` over docs/GAME_DESIGN_REQUIREMENTS.md lines 1-954 and docs/*_SPEC.md: this line only).
- code: src/server/MoneyService.luau:52 `money.Value = math.min(money.Value + amount, MAX_MONEY)`; :54 `player:SetAttribute("MoneyEarned", math.min((player:GetAttribute("MoneyEarned") or 0) + amount, MAX_MONEY))`; spends: src/server/UpgradeService.luau:194 `money.Value -= UpgradeTree.Price(tileId)`, src/server/MarketService.luau:87, src/server/BoostService.luau:152 `money.Value -= item.Price`. World 2 Track 10 pad: 32,400,000,000,000 (src/shared/PayoutCurve.luau:36), times the Money multi and the checkpoint bonus (up to x3), so 2^53 is under 280 base wins away.
- player experience: once the balance passes 9.007e15 every award is rounded to the balance's step (2 at 1e16, 16 at 1e17, 256 at 1.2e18, 131,072 at 1.2e21). A Common auto-sell ($2, src/shared/BagConfig.luau:12) adds $0 from 3.6e16 on; World 1 Track 1's $100 adds $0 from about 1.2e18; the boss Phase 1 $100,000 (src/shared/BossEventConfig.luau:48) rounds to 0 or 131,072 from about 1.2e21. A price below half the step is checked (`money.Value < item.Price`) and then subtracts nothing. Amounts involved are under 1e-16 of the balance. Saved values stay finite doubles; the leaderstat is a NumberValue (src/server/MoneyService.luau:29), so nothing overflows.
- test: name `money_exact_past_2_53`; lives in `src/server/ServerTest/World2RewardsTests.luau` (`world2_rewards`, new section); assertion: `money.Value = 2 ^ 53; MoneyService.Award(p, 1); flag("money_exact_past_2_53", money.Value == 2 ^ 53 + 1, money.Value, 2 ^ 53 + 1)` (fails today: the value stays 2^53; passes once a rule states the precision the game accepts and the code or the test's limit follows it).
- existing test pins code value: no (src/server/ServerTest/World2RewardsTests.luau:17-30 pins the pad Cash table only).
- confidence: high.

### W2-04  MONEY EARNED leaderboard stops ranking at 9e18; the code calls it a shortcut "for World 2 Money", no rule states it
- severity: low
- kind: e (d: no rule)
- rule: no rule found. grep `9e18` over docs/*.md gives only the Eternal odds cap: "Eternal odds are at most 1 in 9e18 (owner 2026-11-24), the RarestCharacter board's cap" (docs/GAME_DESIGN_REQUIREMENTS.md:880-881). `docs/LEADERBOARD_SPEC.md`, which the code names as its spec (src/shared/LeaderboardConfig.luau:2, src/server/LeaderboardService.luau:2), does not exist in docs/.
- code: src/server/LeaderboardService.luau:83-85 `-- shortcut: OrderedDataStore holds int64, so scores past 9e18 (World 2 Money) tie at the top; switch the` / `-- MoneyEarned board to a log-scaled score if that matters.` / `return math.min(math.floor(value), 9e18)`; the lifetime counter itself runs to 1e30 (src/server/MoneyService.luau:54, src/server/PlayerData.luau:40 `local MAX_MONEY = 1e30 -- owner 2026-10-27: World 2 payouts reach about 1e20`).
- player experience: every player whose lifetime Money passes $9e18 shows the same score on the MONEY EARNED board and their order among themselves is arbitrary. World 2 Track 10 pays 3.24e13 per win before multis, so this is about 2.8e5 base wins, fewer with the Money multi, the 2x pass and the checkpoint bonus. Nothing is lost from the save.
- test: name `money_earned_board_orders_past_9e18`; lives in `src/server/ServerTest/Scenarios.luau` next to the existing leaderboard scenario (or the file that holds `LeaderboardService.Scores` checks); assertion: `a:SetAttribute("MoneyEarned", 1e19); b:SetAttribute("MoneyEarned", 1e20); flag("money_earned_board_orders_past_9e18", LeaderboardService.Scores(b).MoneyEarned > LeaderboardService.Scores(a).MoneyEarned)` (fails today: both are 9e18).
- existing test pins code value: not checked in full (no `9e18` literal next to `MoneyEarned` found in src/server/ServerTest by grep).
- confidence: high.

### W2-05  WORLD2_CAST.md still says the cast is drafts with no game code and every name, rarity and id proposed; the design doc and the code have it in game with names and ids final
- severity: low
- kind: b (doc only)
- rule: "Every name, rarity and id is **proposed** until the owner approves the drafts. Rules: design doc 4.47 and section 5. "Based on" names stay in docs and never ship. Drafts only: no upload, no catalog row, no game code." (docs/WORLD2_CAST.md:4-5) against "the owner approved: the names and ids as final, the uploads, the model-loading rule, ..." (docs/GAME_DESIGN_REQUIREMENTS.md:873-875) and "Ids are final (owner 2026-11-24)." (docs/WORLD2_SPEC.md:626).
- code: the 43 catalog rows exist, e.g. src/shared/Characters/fr_great.luau:4-8 `Id = "fr_great",` / `Name = "Serye",` / `World = 2,` / `Rarity = "Eternal",` / `Chance = 8e18,`; the 12 Sidekicks in src/shared/SidekickConfig.luau `Lists[2]`.
- player experience: none; a reader of WORLD2_CAST.md would take the ids as still changeable, and ids are permanent save keys.
- test: name `world2_cast_doc_states_final_ids`; no code test applies (doc-only); a docs check would be `assert(not string.find(readFile("docs/WORLD2_CAST.md"), "no catalog row, no game code", 1, true))`.
- existing test pins code value: yes for the code side: src/server/ServerTest/World2CastTests.luau (`world2_cast`, 121 checks, pass) pins the ids, names and rarities.
- confidence: high.

### W2-06  "A per-world cruise table" (design doc) has no code: one rarity table serves both worlds, with a x0.1 carry factor
- severity: low
- kind: c
- rule: "Speed: a per-world cruise table; the studs/s band stays World 1's (48-800). World 1 characters run at x0.1 there (**proposed**), World 2 adds the Eternal rarity (780, **proposed**)." (docs/GAME_DESIGN_REQUIREMENTS.md:833-834). Later lines of the same section describe only the carry: "A World 1 character (Saitamo included) runs at x0.1 of its final cruise in World 2. ... World 2 characters run in World 1 at full cruise." (docs/GAME_DESIGN_REQUIREMENTS.md:882-883), and the spec: "`RaceConfig.Cruise(spec, multi, world)`: `CARRY_CRUISE` 0.1 for a spec with `World = 1` in World 2." (docs/WORLD2_SPEC.md:571).
- code: src/shared/RaceConfig.luau:13-22 one `RaceConfig.RARITY_BASE = { Common = 24, ... Secret = 700, Eternal = 780 }` (grep `RARITY_BASE` in src/shared, src/server: no per-world variant); src/shared/RaceConfig.luau:23 `RaceConfig.CARRY_CRUISE = 0.1`; a code comment still names the table: src/shared/NpcConfig.luau:45 `-- World 2 (design doc 4.47, docs/WORLD2_SPEC.md "Tracks"): same speeds as World 1's table (the per-world cruise table`.
- player experience: none if the carry factor is what "per-world cruise table" meant: a World 2 Common still runs 24 studs/s against a 48 studs/s Track 1 enemy, exactly as in World 1. If a separate World 2 table was meant, World 2 cruise values would differ from what ships.
- test: name `world2_cruise_table_rule`; lives in `src/server/ServerTest/World2CastTests.luau` (`world2_cast`); assertion (only if the owner wants a separate table): `flag("world2_cruise_table_rule", type(RaceConfig.RARITY_BASE_BY_WORLD) == "table" and RaceConfig.RARITY_BASE_BY_WORLD[2] ~= nil)`; otherwise the fix is the design doc sentence and no test.
- existing test pins code value: yes, `world2_cast` pins the carry (x0.1 for World 1 specs in World 2, full cruise the other way) and Eternal 780.
- confidence: medium (the sentence may simply be the older wording of the carry rule).

### W2-07  Design doc 4.47 calls the Eternal cruise 780 both "proposed" and owner-approved; the code comments say "proposed" for all four Eternal numbers
- severity: low
- kind: b (doc only; decides whether 780 / 32 s / 5 s / 25,000 are tunable)
- rule: "World 2 adds the Eternal rarity (780, **proposed**)." (docs/GAME_DESIGN_REQUIREMENTS.md:834) against "the owner approved: the names and ids as final, the uploads, the model-loading rule, full cruise in World 1, the starters' exemption, no Secrets, shared pity, the per-world Index, the Day 7 cap, the Eternal numbers, the Sidekick attack poses. Other numbers **proposed**" (docs/GAME_DESIGN_REQUIREMENTS.md:873-875) and "Rarity Eternal, above Secret, World 2 only: cruise 780, stamina 32 s, roll hold 5 s, sells for 25,000." (docs/GAME_DESIGN_REQUIREMENTS.md:879).
- code: values equal the rule; the comments disagree with the approval: src/shared/RaceConfig.luau:21 `Eternal = 780, -- World 2 (design doc 4.47), proposed`; src/shared/StaminaConfig.luau:17 `Eternal = 32, -- World 2 (design doc 4.47), proposed`; src/shared/RollAnimConfig.luau:25 `Eternal = 5, -- World 2 (design doc 4.47), proposed`; src/shared/BagConfig.luau:19 `Eternal = 25000, -- World 2 (design doc 4.47), proposed`.
- player experience: none today. An agent reading line 834 or the code comments would treat the four numbers as tunable; line 873-875 makes them fixed.
- test: name `eternal_numbers_fixed`; lives in `src/server/ServerTest/World2CastTests.luau` (`world2_cast`); assertion: `flag("eternal_numbers_fixed", RaceConfig.RARITY_BASE.Eternal == 780 and StaminaConfig.RARITY_SECONDS.Eternal == 32 and RollAnimConfig.HOLD.Eternal == 5 and BagConfig.SELL_PRICE.Eternal == 25000)` with literals (table field names to be taken from the modules); it passes today, so the change that makes doc and code agree is the wording at line 834 and the four comments.
- existing test pins code value: yes for cruise 780 in `world2_cast`; the other three not confirmed line by line.
- confidence: high.

---

## Checked and found consistent
- GDR:814-815 separate place, `WorldId = 2` -> world2.project.json:19-24 (only difference from default.project.json besides the name); src/shared/WorldConfig.luau:36-37 (clamped 1..COUNT, default 1).
- WORLD2_SPEC:10-11 place ids 102957063656302 / 79352569024576, `GATE_OPEN = false` -> src/shared/WorldConfig.luau:12-15, :23.
- GDR:816-818 gate locked, opening rule Track 10 beaten and rebirth >= 5, no Money cost, nothing resets -> src/shared/WorldConfig.luau:23-27; src/server/WorldTravel.luau:89-106 (`< GATE_TRACK`, `< GATE_REBIRTH`, no off-by-one; World 2 reads `World1BestTrack`, src/server/PlayerData.luau:297); pinned by WorldTests `world_gate_rule` (:746-747).
- GDR:816 admins `/world2`, `/world1`; a locked gate never sends -> src/server/AdminService.luau:621-631; src/server/WorldTravel.luau:382-384; src/shared/SpawnArea.luau:710-719.
- GDR:819-820 shared vs per-world keys -> src/shared/WorldConfig.luau:19 (`BestTrack, Checkpoint, RaceBestTimes, Team, Equipped`), src/shared/WorldSave.luau:74-127 (World 1 top level untouched from World 2; unknown `Worlds.W2` keys kept); Money, Gems, RebirthLevel, Cars, Copies, StatAlloc, Sidekicks, Relics at top level in src/server/PlayerData.luau:387-437.
- GDR:842-846 arrival resets nothing, first entry carries World 1's team, starter-only World 2 team counts as none, no starter choice -> src/shared/WorldSave.luau:66-71, :87-89; src/server/GachaService.luau:625-628.
- GDR:847-851 team of 3 in World 2, a stored team of 4 loses nothing -> src/shared/StaminaConfig.luau:24; src/server/GachaService.luau:38, Apply trim; test `world2_team`.
- GDR:852-853 + WORLD2_SPEC:630-648 Awakening: 5 stars, costs 1/2/4/8/16, +3% cruise and stamina per star, World 2 only, refusals, stars before the cap then carry, saved under `Worlds.W2.Awakening` -> src/shared/AwakeningConfig.luau:6-9; src/server/GachaService.luau:214-259, :829, :976-983; src/server/RaceService.luau:323; src/server/BossEventService.luau:440; test `awakening`. No double spend (no yield between the Copies check and the write).
- GDR:854-856 + WORLD2_SPEC:215-236 rewards: Track N Cash = 31,640,625,000 x 2^N, table values, first-clear Gems per world, nothing paid while Travelling -> src/shared/PayoutCurve.luau:10-11, :35-40; src/shared/TrackBuilder.luau:102-103; src/server/RaceService.luau:479-499; src/server/MoneyService.luau:38-46; test `world2_rewards`.
- WORLD2_SPEC:231 "$63.3b" to "$32.4t" -> src/shared/HudFormat.luau:40-60 (suffixes reach 1e33, above the 1e30 cap).
- GDR:857-859 welcome once per save -> src/server/WorldWelcome.luau:24-37; src/shared/WorldSave.luau:16, :46-49, :76-79 (one-way flag).
- GDR:865-866 boss team of 3 in World 2 -> TEAM_SIZE 3 (see W2-01 for damage).
- GDR:876-878 43 World 2 characters, catch-all Mumon Rider, World 2 rolls only its own, odds sum to 100% -> 43 files with `World = 2` in src/shared/Characters; src/shared/CharacterCatalog.luau:110-129, :148-150; src/shared/GachaConfig.luau:51-101.
- WORLD2_SPEC:577-619, CHARACTER_GACHA_SPEC World 2 table, WORLD2_CAST tables -> all 43 files: id, name, rarity, category, Chance, SpeedMulti equal (scripted diff, 0 differences); villain rarity counts 2 Epic / 3 Legendary / 4 Mythic hold.
- GDR:879-881 Eternal 780 / 32 s / 5 s / 25,000, no Secret characters in World 2, Eternal Chance <= 9e18 and each different -> src/shared/RaceConfig.luau:21; StaminaConfig.luau:17; RollAnimConfig.luau:25; BagConfig.luau:19; Chances 6e18, 7e18, 8e18, 9e18; no `Rarity = "Secret"` among the 43.
- GDR:882-883 x0.1 carry for World 1 characters (Saitamo included), starters exempt, World 2 characters full cruise in World 1, Kami not reduced -> src/shared/RaceConfig.luau:56-68; src/shared/CharacterCatalog.luau:72-76 (`World = 1` on the exclusive), :44-67 (picks have no World).
- GDR:884-885 discoveries and stat points shared -> src/server/GachaService.luau:169-186 (counts every world's rollable ids).
- GDR:886 series names Dandadun, Kaijo No. 8, Frierin -> src/shared/SeriesCatalog.luau:57-73; grep for the real titles and the "Based on" names in src/ (non-test files): none.
- GDR:887 + WORLD2_SPEC:195-206 enemies per track, Track 10 Makina; NPC speeds as World 1 (Track 6: 190; Tracks 9, 10 by formula, 779 at Track 10) -> src/shared/NpcConfig.luau:47-62.
- GDR:888 Day 7 in World 2 capped at Legendary -> src/shared/DailyLoginConfig.luau:9; src/server/DailyLoginService.luau (GuaranteedPick).
- GDR:891-892 + SIDEKICK_SPEC:151-154 World 2 Sidekick set of 12, numbers of World 1's row of the same rarity, featured Belleon, odds sum 100 -> src/shared/SidekickConfig.luau:8, Lists[2] (scripted: both lists sum to 100.0, rows equal per rarity).
- GDR:136 (4.9) lengths and WORLD2_SPEC:193 "target lengths unchanged" -> test `world2_tracks` (121 checks pass, each length within tolerance of the chain target).
- GDR:352-354 (4.25) track loading -> src/server/Main.server.luau:73-74, :246; src/server/RaceService.luau:273-274; no world branch, same in World 2.
- WORLD2_SPEC:143-157 travel: release save before teleport, freeze, one trip at a time, failure retakes the lock, arrival tries then kick -> src/server/WorldTravel.luau:171-251, :262-307. Cross-world duplication paths checked and closed: every service refuses a frozen player (`DataLoaded` off: UpgradeService:268, MarketService:142, BoostService:117/139, QuestService:161, CheckpointService:20, RebirthService:64; `Travelling`: MoneyService:39, GachaService:233/385/645, GiftService:48, ShopService:46, RaceService:102/481); the leave save and autosave skip a frozen player (src/server/PlayerData.luau:369-374); a late retake is refused when the other place holds the lock (:445-448).
- Rebirth per world: rebirth sets only Money to 0 and raises the shared level; no per-world key is touched -> src/server/RebirthService.luau:81-88.
- World-id handling: `SaveKey(1) = nil`, `SaveKey(2) = "W2"`; `TrackCash(n, 2)` only for world 2; `MAX_GUARANTEED_RARITY[2]`; `FeaturedMythics[2]` -> no off-by-one found.
- RarestCharacter board: Chance 9e18 passes `whole()` unchanged and is below int64 max -> src/server/LeaderboardService.luau:85.

## Not checked
- Client side: Index per world (GDR:884), World label, travel toast, welcome popup words, Awaken bar, `ArrivalState.IsNew`, Details odds display (UI, src/client).
- Model loading rule (GDR:889-890, CharacterModelService), plaza look, lighting, skies, track effects, meshes, Blender-first approvals (scenery).
- Studio-only behaviour: real `TeleportService`, `Random:NextNumber` resolution at 1 in 9e18 (open, OWNER_QUESTIONS w2-cast item 9), real DataStore session-lock timing between the two places, whether a non-admin can in practice join the World 2 place directly.
- World 1 rules reached from this slice but owned by other slices: rebirth costs and totals, upgrade prices, Sidekick pity, daily login Day 7 in World 1, section 5 name safeguards beyond the World 2 series names and the grep above.
- `WorldTests.luau` scenarios (`:make` suite) were read for the gate rule but not run offline; the seven scenarios listed at the top were run.
- Section 4.47 lines on HUD look, plaza, concepts (821-841, 860-864).
