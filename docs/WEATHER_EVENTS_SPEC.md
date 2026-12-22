# Weather events

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/WeatherConfig.luau`, `src/server/GachaService.luau`, `src/shared/HudFormat.luau`,
`src/client/ProgressionUi.client.luau`, `src/server/ServerTest/Phase2Tests.luau`, `src/client/UiTest/UiSpec.luau`,
`src/client/UiTest/UiProgression.luau`, `src/client/UiTest/UiResponsive.luau`.

Design doc rules:

- DD 3, line 45 (carried over from IVS; amended 2026-12-16 by 4.55): "Weather events (Rain, Night Race, Gold Rush,
  Clear, Aurora); 3 event-only characters, not rollable, dropped during their own weather (4.55, owner 2026-12-16),
  listed in the Index as undiscovered tiles, kept in saves that own them (owner 2026-11-03); numbers and the Night Race
  cap: 4.49 (owner 2026-11-30, approved as recommended)".
- DD 4.49, lines 996-998 (owner 2026-11-30, approved as recommended): "Weather numbers are the shipped
  `WeatherConfig` values (a pick every 15 minutes lasting 3 minutes, 5 events at equal chance; Rain Luck x2; Night
  Race Money x2 and NPC speed x1.25; Gold Rush Money x3; Aurora Luck x1.5 and Money x1.5; **placeholders**), to be
  written into `docs/WEATHER_EVENTS_SPEC.md` from the code for review (ECON-13)".
- DD 4.49, lines 999-1001 (CORE-02, ECON-02, owner 2026-11-30, approved as recommended): "weather never lifts an enemy
  to `MAX_CRUISE` or above (4.13): after the weather multiplier an enemy's speed is capped at `MAX_CRUISE - 1` (799
  studs/s, **proposed**), so a team at 800 can still win Track 10 during a Night Race."
- DD 4.13, line 179: `MAX_CRUISE` is 800 studs/s (fixed; `src/shared/RaceConfig.luau:10`).
- Change log: 2026-10-28 (line 1260) "weather events carry over with 3 event-only characters (Giyo, Toje, Rojer)";
  2026-11-03 (line 1281) "event-only characters not rollable, stay in the Index".

## Schedule

- One weather at a time, server-wide. A weather starts every `INTERVAL`, start to start, and lasts `DURATION`
  (`src/shared/WeatherConfig.luau:5-7`). An expiry does not move the next start (`src/server/WeatherService.luau:72-76`).
- At each start the server picks one id from `Order` with equal chance (`src/shared/WeatherConfig.luau:8-9`,
  `src/server/WeatherService.luau:77-79`). Clear is a real pick with its own 3 minutes and no effect.
- Between weathers the id is `""` (none). The first weather comes one `INTERVAL` after the server starts
  (`src/server/WeatherService.luau:114`, `:62`).
- The server ticks once a second, and not while server tests run; one failed tick never ends the loop
  (`src/server/WeatherService.luau:115-125`).
- `WeatherService.SetEvent(id, at)` (server and tests only; no remote) sets a weather and restarts the `INTERVAL`
  from `at`; an unknown id or a bad time is refused and changes nothing (`src/server/WeatherService.luau:51-65`).
- Replicated as `ReplicatedStorage` attributes `WeatherEvent` (id) and `WeatherEndsAt` (server time)
  (`src/server/WeatherService.luau:22-24`).

| Number | Value | Where | Status |
|---|---|---|---|
| `INTERVAL` | 15 min, start to start | `src/shared/WeatherConfig.luau:6` | **placeholder** (DD 4.49:996) |
| `DURATION` | 3 min | `src/shared/WeatherConfig.luau:7` | **placeholder** (DD 4.49:996) |
| Pick | 5 events, equal chance (1 in 5) | `src/shared/WeatherConfig.luau:9` | **placeholder** (DD 4.49:996-997) |
| Tick | 1 s | `src/server/WeatherService.luau:117` | **proposed** |

## Events

`src/shared/WeatherConfig.luau:11-74`. Multipliers are **placeholders** (DD 4.49:997-998). Names and icons are
**proposed** (icons are text glyphs until image icons exist, `src/shared/WeatherConfig.luau:10`).

| Id | Name | Luck | Money | NPC speed | Lines |
|---|---|---|---|---|---|
| `clear` | CLEAR | x1 | x1 | x1 | `:13` |
| `rain` | RAIN | x2 | x1 | x1 | `:14-28` |
| `night` | NIGHT RACE | x1 | x2 | x1.25 | `:29-43` |
| `gold` | GOLD RUSH | x1 | x3 | x1 | `:44-58` |
| `aurora` | AURORA | x1.5 | x1.5 | x1 | `:59-73` |

## Effects

- `WeatherService.Multipliers()` gives `{ Luck, Money, NpcSpeed }` of the current weather, all 1 with none
  (`src/server/WeatherService.luau:46-49`). The server reads them; clients only display.
- Luck: multiplies `GachaService.Luck`, so every roll in the server uses it (`src/server/GachaService.luau:996-1007`).
  Luck from weather is free.
- Money: multiplies `GachaService.MoneyMulti` (`src/server/GachaService.luau:988-994`), which scales track pad pay
  (`src/server/MoneyService.luau:303`, `:315`).
- NPC speed: at each race start the enemy's speed is multiplied by `NpcSpeed`
  (`src/server/RaceService.luau:480-483`). After the multiplier the speed is capped at `MAX_CRUISE - 1` = 799
  studs/s (**proposed**, DD 4.49:999-1001), so weather never lifts an enemy to `MAX_CRUISE`
  (`src/server/RaceService.luau:484`).
- A weather change applies to the next roll, the next payout and the next race start.

## Sky

- Each weather but Clear sets `Lighting.ClockTime`, `Brightness`, `OutdoorAmbient` (the event colour lerped 0.6 to
  white), `Atmosphere` (Color, Density, Haze), `Terrain.Clouds` (Cover, Density, Color) and `Sky.StarCount` from its
  `Sky` entry (`src/server/WeatherService.luau:25-39`). No uploaded skybox textures.
- Clear and "none" restore the exact baseline that `WeatherService.Start` saved (`src/server/WeatherService.luau:87-113`).
  The lighting baseline is applied before the snapshot (`src/server/Main.server.luau:190`, `:205`).
- Clients mix the weather into the biome look at `WEATHER_MIX` 0.5 (**placeholder**,
  `src/shared/BiomeEnvironment.luau:24`), never underground and never in the boss arena
  (`src/client/BiomeEnvironment.client.luau:245-246`; `docs/BIOME_ENVIRONMENT_SPEC.md`).

| Id | ClockTime | Brightness | Look (`Sky`) |
|---|---|---|---|
| `rain` | 14 | 1 | grey-blue, dense, hazy; heavy dark cover; no stars |
| `night` | 0 | 1 | dark violet, thin; light cover; 5,000 stars |
| `gold` | 17.6 | 3 | deep gold haze; broad thin golden clouds; no stars |
| `aurora` | 19.3 | 1 | teal-green glow at dusk; violet clouds; 3,000 stars |

All sky values are **proposed** (`src/shared/WeatherConfig.luau:20-27`, `:35-42`, `:50-57`, `:65-72`).

## Event-only characters

- Three event-only characters (DD 3, line 45): Giyo (`ds_water`, `Event = "rain"`), Toje (`jk_night`,
  `Event = "night"`), Rojer (`sea_gold`, `Event = "gold"`) (`src/shared/Characters/ds_water.luau:14`,
  `src/shared/Characters/jk_night.luau:14`, `src/shared/Characters/sea_gold.luau:14`).
- Not rollable, in any weather: a character with an `Event` is left out of the roll list; since DD 4.55 (owner
  2026-12-16) they drop instead, see "Event drops". The roll list leaves them out
  (`src/shared/CharacterCatalog.luau:118-120`). Pinned by `weather_event_character_eligibility_*`
  (`src/server/ServerTest/Phase2Tests.luau:355-357`).
- Listed in the Index as undiscovered tiles (they are in `CharacterCatalog.All`), and kept in saves that own them
  (`catalog_saved_ownership_*`, `src/server/ServerTest/Phase2Tests.luau:475`).

## Event drops

Rule: DD 4.55 (owner 2026-12-16, picked "Weather-event drop (Recommended)"), which amends DD 3's "not rollable for now".

- The three event-only characters stay out of every roll (the roll list leaves out any character with an `Event`,
  `src/shared/CharacterCatalog.luau`; unchanged). They come only from drops.
- When the player WINS an NPC track (`Server/RaceService` `finishRace`, a win: not a loss, not a frozen finish, never a
  duel or boss event, which finish no NPC race) while a weather runs (`WeatherService.Current()`), the server rolls once
  for each event-only character whose `Event` is that weather: `rain` Giyo (`ds_water`), `night` Toje (`jk_night`),
  `gold` Rojer (`sea_gold`). Clear, Aurora and no weather drop nothing.
- Worlds (**proposed**, open for the owner): drops happen in both worlds, as DD 4.55 names no world. The three
  characters are World 1 characters. DD 4.47 says each world's Index lists its own world's characters (so World 2's
  Index shows no tile and no "Drops in" text for them), while ownership and Copies are shared across worlds; in World 2
  a World 1 character runs at x0.1 cruise (DD 4.47). The alternative is World 1 only.
- Chance: 1 in `WeatherConfig.EVENT_DROP_CHANCE` = 400 per won track (**proposed**, DD 4.55). Luck never changes it:
  no weather Luck, potion, pass, stat point, relic or Ascension multiplier (**proposed**, DD 4.55). The roll uses
  `Server/EventDropService`'s random source (`Random.new()`; tests inject their own with `SetRandom`).
- Free, never bought: DD 6's paid random rules do not apply (DD 4.55).
- A drop goes through the normal ownership path, `GachaService.Grant`: a first copy discovers the character (Index,
  stat points), a later one adds 1 to `Copies` (DD 4.53 stars follow). Like the other grants that are not rolls
  (daily, starter, code) it moves no Discoveries quest and does not fill a Team slot (**proposed**; the kept-roll team
  fill rule covers rolls only).
- Full bag: a drop is a grant that is not a roll, so it ignores the cap and is never auto sold
  (`docs/BAG_AND_AUTOSELL_SPEC.md` "Full bag", which lists the non-roll grants; drop added there, **proposed** reading).
- Shown with the big roll popup (DD 4.40): the server sends the player's `RollResult` with emphasized = true (turbo 1,
  nothing sold), and the server-wide announcement (`GachaService.Announce`). Always the big popup: 4.40's rarity bar for
  rolls does not apply to a drop (**proposed**, DD 4.55 asks for the big popup). It moves no `Rolls`, Turbo or roll
  quest (**proposed**: a drop is not a roll).
- Wording (lead ruling 2026-12-16, text **proposed**): a drop never says "rolled" and never shows the catalog odds. The
  popup's name line reads "<Name> dropped in <weather> weather!" (`WeatherConfig.DropLine`, e.g. "Giyo dropped in Rain
  weather!") and its odds line "1 in 400" (`WeatherConfig.DropOdds`, from `EVENT_DROP_CHANCE`). The chat line reads
  "<player>: <Name> dropped in <weather> weather! (1 in 400)". The server tells both: `RollResult`'s 9th value and
  `RollAnnounce`'s 5th value carry the weather id of a drop (nil for a roll).
- Index: an undiscovered event-only character's tile reads "Drops in <weather> weather" in place of its rarity, the
  weather's name in title case: "Drops in Rain weather", "Drops in Night Race weather", "Drops in Gold Rush weather"
  (text **proposed**, `WeatherConfig.DropText`). Discovered tiles are unchanged.
- Code: `src/server/EventDropService.luau` (`OnTrackWon(player, trackNumber)`, called once from RaceService on a win),
  `WeatherConfig.EVENT_DROP_CHANCE`, `WeatherConfig.DropText`, `GachaService.ShowDrop`.

| Number | Value | Where | Status |
|---|---|---|---|
| `EVENT_DROP_CHANCE` | 1 in 400 per won track | `src/shared/WeatherConfig.luau` | **proposed** (DD 4.55) |
| Luck on the drop | none | `src/server/EventDropService.luau` | **proposed** (DD 4.55) |
| Index text | "Drops in <weather> weather" | `src/shared/WeatherConfig.luau` | **proposed** (DD 4.55) |
| Popup and chat text | "<Name> dropped in <weather> weather!", "1 in 400" | `src/shared/WeatherConfig.luau` | **proposed** (lead 2026-12-16) |

Tests: `event_drops` (`src/server/ServerTest/EventDropTests.luau`, a seeded random source): drop only in the matching
weather, only on a won track, never rollable, the chance passed as 1 in 400 whatever the luck, first copy discovers,
owned -> Copies + 1, full bag still kept and never sold, the Index text; the drop wording (no "rolled", 1 in 400) and the
weather id told to the popup and chat; a Travelling finish gives no drop; with auto sell on a drop pays no Money; a drop
leaves the Team and the Discoveries quest unchanged.

## Displayed odds

- `RollResult` carries the roll's luck (without the turbo multi) as its 6th value
  (`src/server/GachaService.luau:485-499`), for compatibility.
- The roll toasts, the roll announcement and the Index show the catalog odds, `HudFormat.Odds(Chance)`: a roll
  during Rain keeps its catalog rarity (`src/client/RollToast/init.client.luau:962`,
  `src/client/RollAnnounce.client.luau:51`; contract `src/client/UiTest/UiSpec.luau:3032-3035`).
- `HudFormat.Odds(chance, luck)` divides by a luck above 1 and never shows below "1 in 1"; a missing or invalid luck
  counts as 1 (`src/shared/HudFormat.luau:81-92`).
- That is for a roll. An event drop shows `WeatherConfig.DropOdds` ("1 in 400") instead, see "Event drops".

## Weather icon

`Client/ProgressionUi` (`RacerProgression/WeatherIcon`), display only. It replaced the old `WeatherBanner`
(`src/client/UiTest/UiSpec.luau:2754`).

- A 44 x 44 icon button at the bottom right, 8 px from the right and bottom edges; on phones (viewport height <= 500)
  its right edge is 140 px in. The potion status row sits left of it (`src/client/ProgressionUi.client.luau:86-90`,
  `:139-145`).
- Its text is the weather's icon; with no weather it shows the Clear entry (`src/client/ProgressionUi.client.luau:339-344`).
- A card (200 x 74, above the icon) shows Title (the name, in the event colour), Stats (`WeatherConfig.Describe`:
  every multiplier that is not 1 as "LUCK x2", "MONEY x2", "NPC SPEED x1.25", joined by " • ", else "NO BONUS") and
  Time ("<n>s left", empty with no weather) (`src/client/ProgressionUi.client.luau:91-103`, `:345-348`;
  `src/shared/WeatherConfig.luau:106-116`).
- Hover shows the card; a tap or click pins or unpins it (`src/client/ProgressionUi.client.luau:104-121`).
- Refreshed every 0.25 s from the replicated attributes (`src/client/ProgressionUi.client.luau:333-348`).

| Number | Value | Status |
|---|---|---|
| Icon size | 44 x 44 px | **proposed** |
| Edge gap | 8 px | **proposed** |
| Phone right inset | 140 px (viewport height <= 500) | **proposed** |
| Card | 200 x 74 px, 6 px above the icon | **proposed** |
| Refresh | 0.25 s | **proposed** |

## Admin

`/weather <clear|rain|night|gold|aurora|off>` sets the server weather; `off` ends it
(`src/server/AdminService.luau:451-470`; `docs/ADMIN_COMMANDS_SPEC.md`).

## Tests

- `weather` scenario (`src/server/ServerTest/Phase2Tests.luau:77`): API, exact multipliers per event, Luck and Money
  reaching gacha and pads, NPC speed at race start, expiry, refused bad input, rolls in every weather, event-only
  eligibility, schedule numbers (`:478-488`), sky (`:628`).
- UI: `ui_weather`, the `weather_card_*` clicks, `weather_rain_roll` (`src/client/UiTest/UiProgression.luau:543`,
  `:717-722`; `src/client/UiTest/UiSpec.luau:2753`).
- Named by the 2026-11-30 rulings: `npc_speed_under_cap_in_every_weather_<id>`, `weather_night_npc_under_max_cruise`
  (`src/server/ServerTest/GemTests.luau:408-411`).

## Open

- Fixed (commit c4bc1f5c): CORE-02 / ECON-02. After the weather multiplier the enemy's speed is capped at
  `RaceConfig.MAX_CRUISE - 1` (799, **proposed**, DD 4.49:999-1001) (`src/server/RaceService.luau:483-484`); tests
  `npc_speed_under_cap_in_every_weather_<id>`, `weather_night_npc_under_max_cruise`
  (`src/server/ServerTest/GemTests.luau:408-411`).
- Stale comments, not behaviour: `src/shared/Characters/ds_water.luau:3`, `jk_night.luau:3` and `sea_gold.luau:3`
  say "rolled only while the ... weather event runs", and `docs/CHARACTER_GACHA_SPEC.md:24` says "rollable only during
  that weather event". DD 3, line 45: "not rollable for now". The code does not roll them
  (`src/shared/CharacterCatalog.luau:118`). Still open.
