# Admin Commands Spec

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.

Cited by: `src/server/AdminService.luau:5`, `src/server/Main.server.luau:380`, `src/server/RunnerService.luau:459`,
`src/server/ServerTest/Scenarios.luau:9061` (`Scenarios.admin`), `src/shared/VfxArea.luau:2`,
`src/client/VfxShowcase.client.luau:2`.

IVS names: `/give <carId>` and `/equip <carId>` keep the IVS word "car"; here a car id is a character id.

## 1. Purpose and trust

Chat commands for the owner to set up test states without the Studio command bar. Brief (user, 2026-10-01, quoted at
`src/server/ServerTest/Scenarios.luau:9062-9063`): "chat admin commands so the owner can set stats while testing
instead of using the Studio command bar. Server-only; non-admins can never change anything."

- The server parses and runs every command (`AdminService.Run`, `src/server/AdminService.luau:771`). The only remote
  is the reply to the sender, `Remotes.AdminMessage` (`src/server/AdminService.luau:793-798`).
- `Client/AdminChat` shows the reply as `[Admin]` system lines in chat, one per line of text, HTML-escaped; without
  TextChatService it prints (`src/client/AdminChat.client.luau:14-28`). Display only.
- Commands register as hidden `TextChatCommand`s named `Admin_<name>` (`AutocompleteVisible = false`), or through
  `Player.Chatted` on legacy chat (`src/server/AdminService.luau:800-837`).
- `Run` never errors: a script error replies "Command failed." (`src/server/AdminService.luau:771-778`).
- A command that did something is logged on the server as `[ADMIN] <sender>: <text>`
  (`src/server/AdminService.luau:764-766`).
- `AdminService` is a non-required boot step (`src/server/Main.server.luau:380`): a failure there does not stop the
  game.
- DD 3 (line 48): "Server decides every number that matters; the client only displays".

## 2. Who may use them

`AdminService.IsAdmin(player)` (`src/server/AdminService.luau:79-133`), config in `src/server/AdminConfig.luau`
(server-only; clients never see the list):

| Who | Admin | Ref |
|---|---|---|
| A UserId listed in `AdminConfig.UserIds` (empty today) | yes | `AdminConfig.luau:6-8`, `AdminService.luau:85` |
| The place creator, for a user-owned place | yes | `AdminService.luau:88-90` |
| Group-owned place: group rank >= `GROUP_MIN_RANK` (255, group owner) | yes | `AdminConfig.luau:9`, `AdminService.luau:124` |
| Anyone, while running in Studio (`ALLOW_IN_STUDIO = true`) | yes | `AdminConfig.luau:10`, `AdminService.luau:132` |
| A player who left, `nil`, a destroyed stand-in | no | `AdminService.luau:80-82` |
| Everyone else | no | `AdminService.luau:132` |

Group rank lookups (shared with World 2 travel; `docs/WORLD2_SPEC.md` "Travel" has the same rules):

| Name | Value | Meaning | Ref |
|---|---|---|---|
| `RANK_TRIES` | 3 **proposed** (code: placeholder) | `GetRankInGroup` tries per check | `AdminService.luau:59` |
| `RANK_WAIT` | 1 s **proposed** (code: placeholder) | wait between tries | `AdminService.luau:60` |
| `RANK_RETRY_AFTER` | 5 s (placeholder, `WORLD2_SPEC`) | a lookup that failed every try is held; checks answer "unknown" at once | `AdminService.luau:63` |
| `RANK_LOOK_TIMEOUT` | 10 s (placeholder, `WORLD2_SPEC`) | longest wait for another check's running lookup | `AdminService.luau:66` |

- A successful rank is cached per player for the session (`AdminService.luau:39`, `:108`).
- "unknown" (`false, "unknown"`) is never an admin (`AdminService.luau:127-129`); `WorldTravel`'s arrival check asks
  again (`docs/WORLD2_SPEC.md` "Travel").
- A non-admin's command replies "You are not an admin." and changes nothing (`AdminService.luau:708-710`).

## 3. Parsing and targets

- A command is a chat line starting with `/`; the first word, lower-cased, is the name (`AdminService.Parse`,
  `AdminService.luau:136-148`). An unknown name replies "Unknown command. Type /help." (`:713-715`).
- Numbers (`AdminService.ParseNumber`, `:151-174`): `1500`, `1,500`, `1.5k`, `2m`, `3b`, `1t`, `1e6`, `-50`. Suffixes
  k / m / b / t = 1e3 / 1e6 / 1e9 / 1e12 (`:37`). NaN and infinity are refused.
- Target (`resolveTargets`, `:177-201`): `me` (default), `all`, or the start of one player's Name or DisplayName. No
  match: "No player matches '<word>'."; several: "'<word>' matches several players."
- The last word is the target when there is one argument too many; for `/roll`, also when the single argument is not
  a number (`:730-736`).
- Wrong argument count or a value that fails the command's check replies "Usage: <usage>" and changes nothing
  (`:720-726`, `:737-743`). Every check runs before anything changes.
- A target with `Travelling` on (frozen by `WorldTravel` for a trip) is refused with "<name> is travelling"
  (`:752-754`). Commands marked "no target" below act on the sender and skip that check.
- With several targets the reply is "done for N players" or "failed for N players" (`:761-763`).
- `MAX_MONEY` is 1e30, the same cap as `PlayerData` (`:36`).

## 4. Commands

Order as `/help` lists them (`ORDER`, `AdminService.luau:669-696`). "[player]" = optional target (section 3).

| Command | What it does | Limits | Ref |
|---|---|---|---|
| `/help` | Lists every command with its usage and help line | no target | `:219-225`, `:698-705` |
| `/money <amount> [player]` | Sets Money | 0 to 1e30, floored | `:226-239` |
| `/addmoney <amount> [player]` | Adds Money; a minus takes it; result clamped 0 to 1e30 | abs <= 1e30 | `:240-254` |
| `/givemoney <amount> [player]` | Adds positive Money, clamped | > 0, <= 1e30 | `:255-269` |
| `/gems <amount> [player]` | Sets the `Gems` attribute | 0 to 1e30, floored | `:270-283` |
| `/sidekick <id> [player]` | Adds one Sidekick to the bag (`SidekickService.Grant`) | id in `SidekickConfig` | `:284-297` |
| `/relic <id> [player]` | Adds one Relic to the bag (`RelicService.Grant`) | id in `RelicConfig` | `:298-311` |
| `/relics [player]` | Adds one of every Relic (a universal Relic once) | none | `:312-333` |
| `/boss [raga\|mage\|king]` | No event: starts a boss event now (random boss, or the one named). Event running: ends it with `Timeout`, paying nothing | no target | `:334-354` |
| `/elfboss` | Starts The Elf Mage's event (owner 2026-11-11) | no target | `:355-368` |
| `/skiptime` | Skips the running event's 1 minute preparation (owner 2026-11-12, for tests) | no target | `:369-382` |
| `/setrebirth <level> [player]` | Sets the rebirth level; Money is not reset; refreshes points and multipliers | 0 to 1e6 | `:383-398` |
| `/luck <multiplier> [player]` | Sets the session-only `AdminLuck` multiplier | 1 to 1e30 | `:399-412` |
| `/giveluck <multiplier> [player]` | Same as `/luck` | 1 to 1e30 | `:413-426` |
| `/resetluck [player]` | Removes `AdminLuck` | none | `:427-439` |
| `/weather <clear\|rain\|night\|gold\|aurora\|off>` | Sets the server weather (`off` ends it) | no target | `:440-459` |
| `/give <carId\|all> [player]` | Adds a rollable character (or every rollable one) to the index | rollable ids only | `:460-484` |
| `/narito [player]` | Adds Narito (`leaf_hero`) to the index (`/give leaf_hero`) | none | `:485-496` |
| `/kami [player]` | Gives and equips Kami (section 5) | none | `:497-513` |
| `/equip <carId> [player]` | Equips an owned character, during a run too (section 5) | id in the catalog and owned | `:514-529` |
| `/roll [count] [player]` | Rolls the gacha now, stops at the first refused roll | 1 to `MAX_ROLLS` (100, **proposed**) | `:530-557`, `AdminConfig.luau:11` |
| `/wipe [player]` | Live reset of progress (section 6) | none | `:558-588` |
| `/newplayer` | Erases the sender's own save and kicks them (section 6) | no target | `:589-607` |
| `/tp <track number\|vfxarea\|home> [player]` | Moves the racing runner to a track start, or puts the avatar on foot at the VFX showcase area or the spawn | track >= 1, integer | `:633-666` |
| `/world1 [player]` | Sends to the World 1 place (`WorldTravel.Go`) | `WorldTravel` rules | `:609-620` |
| `/world2 [player]` | Sends to the World 2 place | `WorldTravel` rules | `:621-632` |

Notes:
- DD 4.13 (line 192): "Removed: `leaderstats.Speed`, Speed gain while running, Speed rewards and codes". There is no
  `/speed` or `/addspeed` (`AdminService.luau:2-3`; `Scenarios.luau:9070`).
- `AdminLuck` multiplies `GachaService.Luck` when it is a number >= 1 (`src/server/GachaService.luau:909-912`). It is
  an attribute only, never saved.
- `/boss`, `/elfboss`, `/skiptime`, `/gems`, `/relic`, `/relics` are also listed in `docs/BOSS_EVENT_SPEC.md` "Saved
  data" and "Admin".
- `/tp <n>` calls the run's `JumpToTrack` (`src/server/RaceService.luau:617-630`); with no run: "no runner is
  racing"; no track with that number: "there is no Track n".
- `/tp vfxarea` / `/tp home` call `RunnerService.Teleport` (`src/server/RunnerService.luau:461-473`): auto racing
  stops first, then the avatar is held on foot like the walk spawn. No live avatar: "no avatar to move".
- `/world1` and `/world2`: DD 4.47 (line 841): "It is **locked for everyone** for now ("COMING SOON"); admins travel
  with `/world2` and back with `/world1`." `WorldTravel.CanEnter` judges the target, not the sender
  (`src/server/WorldTravel.luau:89-106`): `/world2 <non-admin>` is refused "COMING SOON" while the gate is shut.
  Travel is refused in Studio and in the world the player is already in (`WorldTravel.luau:171-192`).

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
| Ownership | the session attribute `AdminKami`, set by `/kami` | `AdminService.luau:507`, `src/server/GachaService.luau:263-265` |
| Saved | never: dropped from the saved team | `GachaService.luau:946` |
| World 2 | "Kami's `AdminCruise` is never reduced" | `docs/WORLD2_SPEC.md` "Cast in game" |

- `GachaService.Equip(player, id, admin)` (`src/server/GachaService.luau:601-626`) refuses while `AutoRacing`, except
  Kami with `AdminKami` (`/kami`) and `admin = true` (`/equip`, `AdminService.luau:524`).
- On foot, the equip puts the character on slot 1 (a character already on another slot swaps)
  (`GachaService.luau:613-623`). During a run it only sets `EquippedCharacter`; `RunnerService.ApplyCharacter`
  re-skins the live runner and the run takes the new cruise at once (`src/server/RunnerService.luau:476-487`). See
  Open.
- Security test `equip_mid_run_admin_kami_cruise` (SecurityAuditTests) stays the rule (ruling table).

## 6. Resets: /wipe and /newplayer

DD 4.13 (lines 200-203): "`/newplayer` erases the sender's own save and kicks them, so the next join is a brand new
player (starter popup, 4.21; arrival flow, 4.24). It takes no target. Only pending gifts and their receipts stay, so a
paid gift is not lost or paid twice. [...] `/wipe` stays as it is: a live reset of progress with no starter popup."

`/newplayer` (`AdminService.luau:589-607`):
- No target (`NoTarget`); `/newplayer <name>` is a usage error.
- `PlayerData.ResetToNew` (`src/server/PlayerData.luau:711-741`) rewrites the save to only `GiftMailbox`,
  `GiftReceipts` and `SessionSeq` (session numbering, D-03), then blocks every later save of this session. Refused
  while the save is not loaded, failed, has no store, or is locked elsewhere: "Could not reset the save".
- The kick is deferred so the reply goes first. Kick text: "Save erased. Rejoin (in Studio: Stop, then Play) to start
  as a new player." (`AdminService.luau:604`, **proposed** wording).

`/wipe [player]` (`AdminService.luau:558-588`) resets, live, with no kick and no starter popup: Money 0, Gems 0,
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
| `CENTER` | (5000, 0, 0), east of the chain's grass (ends near x = 4500) | `VfxArea.luau:8` |
| `FLOOR_SIZE` | 360 x 1 x 140 studs, road colour (120, 130, 150), SmoothPlastic | `VfxArea.luau:9`, `:48` |
| `SHOW_RADIUS` | 400 studs: showcase built while the avatar is this close; sign `MaxDistance` | `VfxArea.luau:10`, `:54` |
| `LANE_GAP` | 38 studs between loops | `VfxArea.luau:11` |
| Spawn | near edge of the floor (12 studs in), 3.5 studs up, facing the centre | `VfxArea.luau:27-30` |
| Loop radius, speed | trail 16 studs, aura 9 studs, 45 studs/s | `src/client/VfxShowcase.client.luau:14` |
| Poll | every 1 s; the Heartbeat stepper runs only while built | `VfxShowcase.client.luau:53-67` |

- Items, one lane each, left to right: trails `rainbow_trail`, `solar_trail`, `void_trail`, `frost_trail`,
  `prism_trail`; auras `azure_aura`, `ember_aura`, `galaxy_aura`, `ascended_aura` (a draft, not sold)
  (`VfxArea.luau:12-22`).
- The server builds the floor lazily, on the first `/tp vfxarea`, so no live server pays for it until an admin goes
  there (`AdminService.luau:648-650`). Its ground is cleared from terrain at boot as an XZ box
  (`src/server/Main.server.luau:250-253`).
- Sign: "VFX SHOWCASE · /tp home" (`VfxArea.luau:57`).
- Client only (`VfxShowcase.client.luau`): within `SHOW_RADIUS` it builds one local runner per item (the starter's
  model wearing that effect through `RunnerEffects.ApplyProfile`) and runs each around its lane; it destroys them when
  the avatar leaves. Nothing replicates.

## Open
- Mid-run `/kami` and `/equip` do not put the character on slot 1; they only change `EquippedCharacter` and re-skin
  the live runner (`src/server/GachaService.luau:613-624`). `docs/TEAM_AND_STAMINA_SPEC.md` "Team editor": "The admin
  commands `/kami` and `/equip` also equip on slot 1 and keep working during a run". DD 4.13 says only that they "keep
  working during a run". Question: must a mid-run admin equip also write slot 1 of `Team`? (ruling "Admin equips
  mid-run")
- `src/shared/VfxArea.luau:21` cites a design doc heading "Draft aura" for `ascended_aura`; the DD has no such
  heading. Comment only.
- `src/client/VfxShowcase.client.luau:14` calls 45 studs/s "the cruise speed at Speed 0"; the Speed stat is retired
  (DD 4.13, owner 2026-11-01). Comment only; the showcase speed has no rule.
