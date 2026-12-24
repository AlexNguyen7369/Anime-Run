# Admin Commands Spec

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/AdminService.luau:5`, `src/server/Main.server.luau:472`, `src/server/RunnerService.luau:464`,
`src/server/ServerTest/Scenarios.luau:9624` (`Scenarios.admin`), `src/shared/VfxArea.luau:2`,
`src/client/VfxShowcase.client.luau:2`.

IVS names: `/give <carId>` and `/equip <carId>` keep the IVS word "car"; here a car id is a character id.

## 1. Purpose and trust

Chat commands for the owner to set up test states without the Studio command bar. Brief (user, 2026-10-01, quoted at
`src/server/ServerTest/Scenarios.luau:9625-9626`): "chat admin commands so the owner can set stats while testing
instead of using the Studio command bar. Server-only; non-admins can never change anything."

- The server parses and runs every command (`AdminService.Run`, `src/server/AdminService.luau:788`). The only remote
  is the reply to the sender, `Remotes.AdminMessage` (`src/server/AdminService.luau:810-815`).
- `Client/AdminChat` shows the reply as `[Admin]` system lines in chat, one per line of text, HTML-escaped; without
  TextChatService it prints (`src/client/AdminChat.client.luau:14-28`). Display only. Tested offline by
  `tools/lune/admin_chat_test` (in `tools/lune/offline_suite`, 2026-12-21).
- Commands register as hidden `TextChatCommand`s named `Admin_<name>` (`AutocompleteVisible = false`), or through
  `Player.Chatted` on legacy chat (`src/server/AdminService.luau:817-854`).
- `Run` never errors: a script error replies "Command failed." (`src/server/AdminService.luau:788-795`).
- A command that did something is logged on the server as `[ADMIN] <sender>: <text>`
  (`src/server/AdminService.luau:781-783`).
- `AdminService` is a non-required boot step (`src/server/Main.server.luau:472`): a failure there does not stop the
  game.
- DD 3 (line 48): "Server decides every number that matters; the client only displays".

## 2. Who may use them

`AdminService.IsAdmin(player)` (`src/server/AdminService.luau:80-134`), config in `src/server/AdminConfig.luau`
(server-only; clients never see the list):

| Who | Admin | Ref |
|---|---|---|
| A UserId listed in `AdminConfig.UserIds` (empty today) | yes | `AdminConfig.luau:6-8`, `AdminService.luau:86` |
| The place creator, for a user-owned place | yes | `AdminService.luau:89-91` |
| Group-owned place: group rank >= `GROUP_MIN_RANK` (255, group owner) | yes | `AdminConfig.luau:9`, `AdminService.luau:125` |
| Anyone, while running in Studio (`ALLOW_IN_STUDIO = true`) | yes | `AdminConfig.luau:10`, `AdminService.luau:133` |
| A player who left, `nil`, a destroyed stand-in | no | `AdminService.luau:81-83` |
| Everyone else | no | `AdminService.luau:133` |

Group rank lookups (shared with World 2 travel; `docs/WORLD2_SPEC.md` "Travel" has the same rules):

| Name | Value | Meaning | Ref |
|---|---|---|---|
| `RANK_TRIES` | 3 **proposed** (code: placeholder) | `GetRankInGroup` tries per check | `AdminService.luau:60` |
| `RANK_WAIT` | 1 s **proposed** (code: placeholder) | wait between tries | `AdminService.luau:61` |
| `RANK_RETRY_AFTER` | 5 s (placeholder, `WORLD2_SPEC`) | a lookup that failed every try is held; checks answer "unknown" at once | `AdminService.luau:64` |
| `RANK_LOOK_TIMEOUT` | 10 s (placeholder, `WORLD2_SPEC`) | longest wait for another check's running lookup | `AdminService.luau:67` |

- A successful rank is cached per player for the session (`AdminService.luau:40`, `:109`).
- "unknown" (`false, "unknown"`) is never an admin (`AdminService.luau:128-130`); `WorldTravel`'s arrival check asks
  again (`docs/WORLD2_SPEC.md` "Travel").
- A non-admin's command replies "You are not an admin." and changes nothing (`AdminService.luau:725-727`).

## 3. Parsing and targets

- A command is a chat line starting with `/`; the first word, lower-cased, is the name (`AdminService.Parse`,
  `AdminService.luau:137-149`). An unknown name replies "Unknown command. Type /help." (`:730-732`).
- Numbers (`AdminService.ParseNumber`, `:152-175`): `1500`, `1,500`, `1.5k`, `2m`, `3b`, `1t`, `1e6`, `-50`. Suffixes
  k / m / b / t = 1e3 / 1e6 / 1e9 / 1e12 (`:38`). NaN and infinity are refused.
- Target (`resolveTargets`, `:178-202`): `me` (default), `all`, or the start of one player's Name or DisplayName. No
  match: "No player matches '<word>'."; several: "'<word>' matches several players."
- The last word is the target when there is one argument too many; for `/roll`, also when the single argument is not
  a number (`:747-753`).
- Wrong argument count or a value that fails the command's check replies "Usage: <usage>" and changes nothing
  (`:737-743`, `:754-760`). Every check runs before anything changes.
- A target with `Travelling` on (frozen by `WorldTravel` for a trip) is refused with "<name> is travelling"
  (`:769-771`). Commands marked "no target" below act on the sender and skip that check.
- With several targets the reply is "done for N players" or "failed for N players" (`:778-780`).
- `MAX_MONEY` is 1e30, the same cap as `PlayerData` (`:37`).

## 4. Commands

Order as `/help` lists them (`ORDER`, `AdminService.luau:686-713`). "[player]" = optional target (section 3).

| Command | What it does | Limits | Ref |
|---|---|---|---|
| `/help` | Lists every command with its usage and help line | no target | `:220-226`, `:715-722` |
| `/money <amount> [player]` | Sets Money | 0 to 1e30, floored | `:227-240` |
| `/addmoney <amount> [player]` | Adds Money; a minus takes it; result clamped 0 to 1e30 (exact through `MoneyService.Adjust` while `BigMoney.LIVE`) | abs <= 1e30 | `:241-259` |
| `/givemoney <amount> [player]` | Adds positive Money, clamped (exact through `MoneyService.Adjust` while `BigMoney.LIVE`) | > 0, <= 1e30 | `:260-278` |
| `/gems <amount> [player]` | Sets the `Gems` attribute | 0 to 1e30, floored | `:279-292` |
| `/sidekick <id> [player]` | Adds one Sidekick to the bag (`SidekickService.Grant`) | id in `SidekickConfig` | `:293-306` |
| `/relic <id> [player]` | Adds one Relic to the bag (`RelicService.Grant`) | id in `RelicConfig` | `:307-320` |
| `/relics [player]` | Adds one of every Relic (a universal Relic once) | none | `:321-342` |
| `/boss [raga\|mage\|king]` | No event: starts a boss event now (random boss, or the one named). Event running: ends it with `Timeout`, paying nothing | no target | `:343-363` |
| `/elfboss` | Starts The Elf Mage's event (owner 2026-11-11) | no target | `:364-377` |
| `/skiptime` | Skips the running event's 1 minute preparation (owner 2026-11-12, for tests) | no target | `:378-391` |
| `/setrebirth <level> [player]` | Sets the rebirth level; Money is not reset; refreshes points and multipliers | 0 to 1e6 | `:392-409` |
| `/luck <multiplier> [player]` | Sets the session-only `AdminLuck` multiplier | 1 to 1e30 | `:410-423` |
| `/giveluck <multiplier> [player]` | Same as `/luck` | 1 to 1e30 | `:424-437` |
| `/resetluck [player]` | Removes `AdminLuck` | none | `:438-450` |
| `/weather <clear\|rain\|night\|gold\|aurora\|off>` | Sets the server weather (`off` ends it) | no target | `:451-470` |
| `/give <carId\|all> [player]` | Adds a rollable character (or every rollable one) to the index | rollable ids only | `:471-495` |
| `/narito [player]` | Adds Narito (`leaf_hero`) to the index (`/give leaf_hero`) | none | `:496-507` |
| `/kami [player]` | Gives and equips Kami (section 5) | none | `:508-524` |
| `/equip <carId> [player]` | Equips an owned character, during a run too (section 5) | id in the catalog and owned | `:525-540` |
| `/roll [count] [player]` | Rolls the gacha now, stops at the first refused roll | 1 to `MAX_ROLLS` (100, **proposed**) | `:541-568`, `AdminConfig.luau:11` |
| `/wipe [player]` | Live reset of progress (section 6) | none | `:569-605` |
| `/newplayer` | Erases the sender's own save and kicks them (section 6) | no target | `:607-624` |
| `/tp <track number\|vfxarea\|home> [player]` | Moves the racing runner to a track start, or puts the avatar on foot at the VFX showcase area or the spawn | track >= 1, integer | `:650-683` |
| `/world1 [player]` | Sends to the World 1 place (`WorldTravel.Go`) | `WorldTravel` rules | `:626-637` |
| `/world2 [player]` | Sends to the World 2 place | `WorldTravel` rules | `:638-649` |

Notes:
- DD 4.13 (line 192): "Removed: `leaderstats.Speed`, Speed gain while running, Speed rewards and codes". There is no
  `/speed` or `/addspeed` (`AdminService.luau:2-3`; `Scenarios.luau:9741`).
- `AdminLuck` multiplies `GachaService.Luck` when it is a number >= 1 (`src/server/GachaService.luau:1002-1005`). It is
  an attribute only, never saved.
- `/boss`, `/elfboss`, `/skiptime`, `/gems`, `/relic`, `/relics` are also listed in `docs/BOSS_EVENT_SPEC.md` "Saved
  data" and "Admin".
- `/tp <n>` calls the run's `JumpToTrack` (`src/server/RaceService.luau:775-788`); with no run: "no runner is
  racing"; no track with that number: "there is no Track n".
- `/tp vfxarea` / `/tp home` call `RunnerService.Teleport` (`src/server/RunnerService.luau:466-478`): auto racing
  stops first, then the avatar is held on foot like the walk spawn. No live avatar: "no avatar to move".
- `/world1` and `/world2`: DD 4.47 (line 861): "It is **locked for everyone** for now ("COMING SOON"); admins travel
  with `/world2` and back with `/world1`." `WorldTravel.CanEnter` judges the target, not the sender
  (`src/server/WorldTravel.luau:95-112`): `/world2 <non-admin>` is refused "COMING SOON" while the gate is shut.
  Travel is refused in Studio and in the world the player is already in (`WorldTravel.luau:177-197`).

## 5. Kami and mid-run equips

DD 4.13 (lines 195-199): "Admin test runner Kami: admin command `/kami [player]` gives and equips Kami for the session
only (never saved, never rolled, not in the index). Kami cruises at 800 studs/s, equal to `MAX_CRUISE`. Kami has
infinite stamina and wears Narito's (`leaf_hero`) model and runs his NinjaRun (owner 2026-11-09). The admin commands
`/kami` and `/equip` keep working during a run (admin test tools); only the player's own single equip (Index, roll
toast) is refused mid-run (owner 2026-11-30, approved as recommended)."

Ruling "Admin equips mid-run" (`docs/audit/2026-11-29/rulings-2026-11-30.md`): "`/kami` and `/equip` keep working
mid-run; only the player's own equip is refused". Also `docs/TEAM_AND_STAMINA_SPEC.md` "Team editor".

| Fact | Value | Ref |
|---|---|---|
| Kami id | `kami` (reserved; no catalog entry may use it) | `src/shared/CharacterCatalog.luau:28`, `:96` |
| Cruise | 800 studs/s, `AdminCruise`, used as-is | `CharacterCatalog.luau:35`, `src/shared/RaceConfig.luau:57-58` |
| Stamina | infinite (`math.huge`) | `CharacterCatalog.luau:35` |
| Model, run | `leaf_hero`, `NinjaRun` | `CharacterCatalog.luau:38-39` |
| Ownership | the session attribute `AdminKami`, set by `/kami` | `AdminService.luau:518`, `src/server/GachaService.luau:291-293` |
| Saved | never: dropped from the saved team | `GachaService.luau:1038` |
| World 2 | "Kami's `AdminCruise` is never reduced" | `docs/WORLD2_SPEC.md` "Cast in game" |

- `GachaService.Equip(player, id, admin)` (`src/server/GachaService.luau:680-705`) refuses while `AutoRacing`, except
  Kami with `AdminKami` (`/kami`) and `admin = true` (`/equip`, `AdminService.luau:535`).
- On foot, the equip puts the character on slot 1 (a character already on another slot swaps)
  (`GachaService.luau:692-702`). During a run it only sets `EquippedCharacter`; `RunnerService.ApplyCharacter`
  re-skins the live runner and the run takes the new cruise at once (`src/server/RunnerService.luau:482-508`). See
  Open.
- Security test `equip_mid_run_admin_kami_cruise` (SecurityAuditTests) stays the rule (ruling table).

## 6. Resets: /wipe and /newplayer

DD 4.13 (lines 200-203): "`/newplayer` erases the sender's own save and kicks them, so the next join is a brand new
player (starter popup, 4.21; arrival flow, 4.24). It takes no target. Only pending gifts and their receipts stay, so a
paid gift is not lost or paid twice. [...] `/wipe` stays as it is: a live reset of progress with no starter popup."

`/newplayer` (`AdminService.luau:607-624`):
- No target (`NoTarget`); `/newplayer <name>` is a usage error.
- `PlayerData.ResetToNew` (`src/server/PlayerData.luau:744-778`) rewrites the save to only `GiftMailbox`,
  `GiftReceipts` and `SessionSeq` (session numbering, D-03), then blocks every later save of this session. Refused
  while the save is not loaded, failed, has no store, or is locked elsewhere: "Could not reset the save".
- The kick is deferred so the reply goes first. Kick text: "Save erased. Rejoin (in Studio: Stop, then Play) to start
  as a new player." (`AdminService.luau:621`, **proposed** wording).

`/wipe [player]` (`AdminService.luau:569-605`) resets, live, with no kick and no starter popup: Money 0, Gems 0,
`BossCredit` 0, rebirth 0 (attribute and leaderstat), Luck / Money / Speed potion boosts and their timers, the daily
streak (`DailyStreak` 0, `DailyLast` -1), characters, team, rolls and stat points (`GachaService.Apply({})`),
upgrades and turbo count (`UpgradeService.Apply({})`, after the gacha reset), Sidekicks and summon pity
(`SidekickService.Apply({})`), Relics (`RelicService.Apply({})`). It does not touch `BestTrack`, `Checkpoint`, owned
auras and trails, quests or World 2 keys.

## 7. VFX showcase area (owner 2026-10-26)

A flat test floor far east of the track chain, reached only with `/tp vfxarea` (`src/shared/VfxArea.luau:2-3`). Every
number is **proposed**.

| Name | Value | Ref |
|---|---|---|
| `CENTER` | (5000, 0, 0), east of the chain's grass (ends near x = 4500) | `VfxArea.luau:9` |
| `FLOOR_SIZE` | 360 x 1 x 140 studs, road colour (120, 130, 150), SmoothPlastic | `VfxArea.luau:10`, `:49` |
| `SHOW_RADIUS` | 400 studs: showcase built while the avatar is this close; sign `MaxDistance` | `VfxArea.luau:11`, `:56` |
| `LANE_GAP` | 38 studs between loops | `VfxArea.luau:12` |
| Spawn | near edge of the floor (12 studs in), 3.5 studs up, facing the centre | `VfxArea.luau:28-31` |
| Loop radius, speed | trail 16 studs, aura 9 studs, 45 studs/s | `src/client/VfxShowcase.client.luau:14` |
| Poll | every 1 s; the Heartbeat stepper runs only while built | `VfxShowcase.client.luau:53-67` |

- Items, one lane each, left to right: trails `rainbow_trail`, `solar_trail`, `void_trail`, `frost_trail`,
  `prism_trail`; auras `azure_aura`, `ember_aura`, `galaxy_aura`, `ascended_aura` (a draft, not sold)
  (`VfxArea.luau:13-23`).
- The server builds the floor lazily, on the first `/tp vfxarea`, so no live server pays for it until an admin goes
  there (`AdminService.luau:665-667`). Its ground is cleared from terrain at boot as an XZ box
  (`src/server/Main.server.luau:266-269`).
- Sign: "VFX SHOWCASE · /tp home" (`VfxArea.luau:59`).
- Client only (`VfxShowcase.client.luau`): within `SHOW_RADIUS` it builds one local runner per item (the starter's
  model wearing that effect through `RunnerEffects.ApplyProfile`) and runs each around its lane; it destroys them when
  the avatar leaves. Nothing replicates.
- As built (written into this spec by the owner 2026-12-24, "go ahead with your rulings to the questions"; numbers **proposed**):
  - "Within `SHOW_RADIUS`" includes the edge: the avatar's `HumanoidRootPart` at `SHOW_RADIUS` or less from `CENTER`
    (`<=`, `VfxShowcase.client.luau:57`). With no character (or no `HumanoidRootPart`) nothing is built.
  - The runners stand at `RunnerFactory.HIP_HEIGHT` over the floor, face along their loop and move the way they face,
    with the run cycle at the loop `SPEED` (`RunnerVisual.Advance`, `:43-51`).
  - The local runners sit in a `Workspace.VfxShowcase` folder, each named for its item id (`:19-34`). Leaving destroys
    the folder; coming back builds a fresh one (`:55-66`).
- Tested offline by `tools/lune/vfx_showcase_test` (in `tools/lune/offline_suite`, 2026-12-21): built only within
  `SHOW_RADIUS`, one runner per item in order wearing it, each round its own lane at its loop radius and speed, cleared on
  leaving and built fresh on return.

## Open
- Mid-run `/kami` and `/equip` do not put the character on slot 1; they only change `EquippedCharacter` and re-skin
  the live runner (`src/server/GachaService.luau:692-703`). `docs/TEAM_AND_STAMINA_SPEC.md` "Team editor": "The admin
  commands `/kami` and `/equip` also equip on slot 1 and keep working during a run". DD 4.13 says only that they "keep
  working during a run". Question: must a mid-run admin equip also write slot 1 of `Team`? (ruling "Admin equips
  mid-run") Still open: no merged commit changed `GachaService.Equip`'s mid-run branch; the question is listed in
  `docs/OWNER_QUESTIONS.md:586`.
- `src/shared/VfxArea.luau:22` cites a design doc heading "Draft aura" for `ascended_aura`; the DD has no such
  heading. Comment only. Still open.
- `src/client/VfxShowcase.client.luau:14` calls 45 studs/s "the cruise speed at Speed 0"; the Speed stat is retired
  (DD 4.13, owner 2026-11-01). Comment only; the showcase speed has no rule. Still open.
