# Character gacha: design spec

Relies on `docs/GAME_DESIGN_REQUIREMENTS.md` sections 3, 4.1, 4.5, 4.8, 5 and 6. Numbers are placeholders unless stated.

## Catalog

- One file per character in `src/shared/Characters/`, auto-loaded by `Shared/CharacterCatalog`.
- `Id` is a permanent save key: never rename or reuse one.
- Fields:

| Field | Meaning |
|---|---|
| `Id` | permanent key (`"kaze_ninja"`) |
| `Name` | display name, tweaked from the source character (design doc section 5) |
| `Rarity` | Common, Uncommon, Rare, Epic, Legendary, Mythic, Secret, Eternal (World 2, owner 2026-11-24) |
| `Chance` | 1 in N; every rollable character has a number (owner 2026-11-03); the catch-all Common is 1 |
| `SpeedMulti` | no cruise effect (design doc 4.13); `CruiseStatMulti` is retired (CORE-09) (owner 2026-11-30, approved as recommended) |
| `Stamina` | optional override of the rarity base, seconds (`TEAM_AND_STAMINA_SPEC.md`) |
| `Category` | `Sprinter`, `Balanced` or `Marathoner` (design doc 4.5) |
| `Series` | id of the character's series in `Shared/SeriesCatalog` (design doc 4.8) |
| `Archetype` | ninja, swordsman, mage, brawler, idol, mecha pilot, beast-kin, gunslinger, monk, spirit |
| `Model` | name under `ReplicatedStorage.CharacterModels`; nil shows the "?" placeholder |
| `RunStyle` | optional animation set: a name in `Shared/RunStyles` (`NinjaRun`, design doc 4.23, or a series style, "Series run styles" below); it wins over the series' `RunStyle`; neither = the universal run (design doc 4.34) |
| `Event` | optional: `rain`, `night` or `gold`; the character is never rolled; it drops on NPC tracks won during that weather (design doc 4.55, `docs/WEATHER_EVENTS_SPEC.md` "Event drops") |

- `starter` is built in: not rollable, not in the Index, `Balanced`, no Series. Kept for old saves.
- Starter choice (design doc 4.21): built-in `starter_sea` (Ruffy, model `sea_captain`), `starter_leaf` (Karate Kid,
  model `leaf_hero`), `starter_db` (Sayan, model `db_hero`): same rules as `starter`, owned as a `GachaData` entry
  once picked. Player attribute `NeedsStarter` opens the popup; remote `PickStarter` (RemoteFunction, id) is accepted
  once, only from that list.

## Rolls

- Same as IVS: free auto-roll every 3 s; rarest-first check `min(1, luck / Chance)`; else the catch-all Common.
- Turbo luck every 10th roll x30 (owner 2026-11-20, was x10; `UpgradeConfig.BASE_TURBO`); upgrade tiers raise both.
- Bands (1 in N):

| Rarity | Chance band | SpeedMulti band | Launch count (before Bleech) |
|---|---|---|---|
| Common | 1 (catch-all) | 1.1 | 1 |
| Uncommon | 10 - 200 | 1.25 - 2.2 | 6 |
| Rare | 500 - 13,000 | 2 - 5.25 | 6 |
| Epic | 50,000 - 2.5M | 6 - 16.5 | 6 |
| Legendary | 1e7 - 7.8e8 | 25 - 100 | 5 |
| Mythic | 5e9 - 1e15 | 150 - 425 | 4 |
| Secret | 1.6e16 - 5e18 | 1,000 - 2,800 | 2 |

- Duplicates add `Copies` to the owned entry; no Money.
- Index: discovering a character = owning it; every 3 unique discoveries grant 1 stat point.

## Series and preset teams

`Shared/SeriesCatalog`: one entry per series, `{ Id, Name, Preset = { Name, Members = { id, id, id } } }`. Ids are
permanent save-safe keys like character ids and never contain a real name. Every series has 5 characters spread
over the rarities so a Series bonus is reachable early; each has one preset trio, its anime's famous team.

### Series run styles (design doc 4.56, owner 2026-12-16; every style below **proposed**)

Each series except `leaf` has a `RunStyle` in `Shared/SeriesCatalog` (the Leaf characters keep `NinjaRun` in their own
files, 4.23). Data and resolution: `Shared/RunStyles`; drawing: `Client/RunnerVisual` (pose, stride) and
`Client/RunStyleFx` (accent), the same way as `NinjaRun`: only part positions on the blocky rig move.

- Resolution: the character's own `RunStyle` (when it names a style in `RunStyles.STYLES`), else its series'
  `RunStyle`, else the universal run (4.34). Starter picks and the exclusive have no `Series`, so a starter keeps its
  own `RunStyle` (Karate Kid: `NinjaRun`) or the universal run, whatever model it wears.
- Pose: lean (torso forward about the hips), arms back, arm splay, arm sway, head up, leg swing, in degrees. Every lean
  is at least 28 degrees (the run-visual tilt check, `PhysicsTargets.lap.MinUpYStrict` 0.9, needs more than 25.8).
- Stride: a multiplier on the stride length (`RunnerVisual.STRIDE`): above 1 a slower, longer step; the cadence cap
  (`RunnerVisual.MAX_CADENCE`) still holds. Kept within 0.9-1.3.
- Accent: one light client-side particle emitter on the player's drawn runner while moving, on top of the streaks and
  dust every run has (4.23, 4.34); at most 8 particles a second (far under the 400 a runner budget). REDUCED EFFECTS
  turns it off (with the dust). NPCs wearing the character get the pose only (4.56): the universal run's stride and
  cadence (`RunStyles.StrideFor(name, true)`), no streaks, dust or accent.
  The 3 hub display runners (`Client/PlazaSkyLoop`, the runner lane) are neither players nor NPC rivals: they keep
  their series' stride (`RunnerVisual.StrideOf`, `src/client/PlazaSkyLoop.client.luau:180`) (**proposed**, approved as
  built by the owner 2026-12-24, "go ahead with your rulings to the questions").
- Display only: no stamina, cruise, Luck or Money effect.

| Series | Style | Lean | Arms back | Splay | Sway | Head up | Leg swing | Stride | Accent (colour, texture) |
|---|---|---|---|---|---|---|---|---|---|
| `db` | `PowerSurge` | 30 | 5 | 14 | 45 | 24 | 70 | 1.1 | gold sparks (`Spark`) |
| `sea` | `StretchStride` | 28 | 0 | 8 | 70 | 20 | 70 | 1.25 | sea-spray blue motes (`Dot`) |
| `ds` | `BreathDash` | 40 | 30 | 10 | 10 | 32 | 60 | 1.05 | water-blue swirls (`Ring`) |
| `jk` | `HexSprint` | 36 | 15 | 8 | 40 | 28 | 62 | 1.0 | violet wisps (`VoidWisp`) |
| `mha` | `HeroCharge` | 32 | 10 | 6 | 55 | 26 | 66 | 1.0 | green sparks (`Bolt`) |
| `soul` | `BladeStep` | 42 | 28 | 6 | 6 | 34 | 58 | 1.3 | black-and-white afterglow (`CoreStreak`) |
| `saw` | `ChainRush` | 38 | 5 | 20 | 35 | 26 | 64 | 1.0 | orange sparks (`Spark`) |
| `solo` | `ShadowGlide` | 40 | 32 | 14 | 8 | 30 | 56 | 1.2 | violet shadow (`Nebula`) |
| `punch` | `PlainJog` | 28 | 8 | 4 | 40 | 20 | 50 | 0.9 | small white puffs (`Nebula`) |
| `dan` | `TurboScramble` | 44 | 20 | 16 | 60 | 34 | 68 | 0.9 | cyan flecks (`Glint`) |
| `kaiju` | `TitanStride` | 30 | 6 | 18 | 30 | 22 | 54 | 1.15 | green-gold glow (`Plasma`) |
| `fr` | `MageDrift` | 28 | 4 | 10 | 15 | 22 | 48 | 1.1 | soft gold motes (`Glint`) |

Accent RGB values and rates (3-6 particles a second) are in `Shared/RunStyles`, **proposed**. The boss event's line run
and prep run move a whole team on one stride phase, so their rigs draw each style's pose at stride 1 (proposed; a
per-rig phase would be a later change). Studio `ui_run_visual` covers the universal run and `NinjaRun` with every aura
and trail, and draws each series style at least once.

Studio screenshots for the owner (the lead takes them): each style from the side and the front while running, with
and without REDUCED EFFECTS, and one NPC wearing a series character (pose only).

## Launch cast (owner-approved 2026-10-28, 30 characters in 6 series)

Tweaked names of real anime characters (design doc section 5). Ids never contain the real name. The "Based on" column
is the internal source list; it never ships in the game. Category: S = Sprinter, B = Balanced, M = Marathoner.

| Series (based on) | Character | Based on | Rarity | Cat. | Id |
|---|---|---|---|---|---|
| Narito Shippudon (Naruto) | Sakara | Sakura | Uncommon | B | `leaf_medic` |
| | Kakashe | Kakashi | Rare | B | `leaf_copycat` |
| | Saske | Sasuke | Epic | S | `leaf_avenger` |
| | Narito | Naruto | Legendary | M | `leaf_hero` |
| | Itachy | Itachi | Mythic | S | `leaf_crow` |
| Dragon Bawl Z (Dragon Ball) | Pikolo | Piccolo | Uncommon | M | `db_green` |
| | Gohon | Gohan | Rare | B | `db_scholar` |
| | Freezo | Frieza | Epic | S | `db_tyrant` |
| | Vegata | Vegeta | Legendary | S | `db_prince` |
| | Gokku | Goku | Secret | B | `db_hero` |
| One Peace (One Piece) | Nammi | Nami | Common | B | `sea_navigator` |
| | Sanjy | Sanji | Uncommon | S | `sea_cook` |
| | Zoru | Zoro | Rare | M | `sea_swords` |
| | Aice | Ace | Epic | S | `sea_flame` |
| | Lufy | Luffy | Legendary | M | `sea_captain` |
| Demon Slicer (Demon Slayer) | Inosuki | Inosuke | Uncommon | M | `ds_boar` |
| | Zenitsa | Zenitsu | Rare | S | `ds_thunder` |
| | Nezuka | Nezuko | Epic | B | `ds_sister` |
| | Tanjiru | Tanjiro | Legendary | B | `ds_hero` |
| | Rengoko | Rengoku | Mythic | S | `ds_flame` |
| Jujitsu Kaisan (Jujutsu Kaisen) | Nobora | Nobara | Uncommon | B | `jk_nails` |
| | Megumo | Megumi | Rare | M | `jk_shadows` |
| | Yuuji | Yuji | Epic | S | `jk_vessel` |
| | Sukana | Sukuna | Mythic | S | `jk_king` |
| | Gojio | Gojo | Secret | B | `jk_strongest` |
| My Hero Akademia (My Hero Academia) | Ochaku | Ochaco | Uncommon | M | `mha_float` |
| | Todoroky | Todoroki | Rare | B | `mha_icefire` |
| | Bakugoo | Bakugo | Epic | S | `mha_blast` |
| | Deko | Deku | Legendary | B | `mha_hero` |
| | All Mighty | All Might | Mythic | M | `mha_symbol` |

Track enemies are part of this parody list; their names and sources are in `docs/NPC_RIVAL_SPEC.md` (design doc section 5, 4.26).

Bleech series (owner 2026-11-04, design doc 4.30; `Chance`, `SpeedMulti`, Cat. are proposed):

| Series (based on) | Character | Based on | Rarity | Cat. | Id | Chance | SpeedMulti | Model |
|---|---|---|---|---|---|---|---|---|
| Bleech (Bleach) | Orihima | Orihime Inoue | Uncommon | B | `soul_healer` | 150 | 2.1 | new |
| | Rukiya | Rukia Kuchiki | Rare | M | `soul_ice` | 3,000 | 3.5 | new |
| | Renjy | Renji Abarai | Epic | S | `soul_fang` | 1,000,000 | 13 | new |
| | Ichigu | Ichigo Kurosaki | Legendary | B | `soul_substitute` | 2e8 | 70 | new |
| | Ulquiorro | Ulquiorra Cifer | Mythic | S | `soul_hollow` | 3e10 | 200 | `foe_soul` |
| | Aizon | Sosuke Aizen | Mythic | M | `soul_lord` | 3e14 | 400 | new |

Preset trio: "Substitute Squad" (proposed name): `soul_substitute`, `soul_ice`, `soul_fang`.

Villains (owner 2026-11-04, design doc 4.32; `Chance`, `SpeedMulti`, Cat. are proposed; each shares its enemy's model):

| Series | Character | Based on | Rarity | Cat. | Id | Chance | SpeedMulti | Model |
|---|---|---|---|---|---|---|---|---|
| Narito Shippudon | Paine | Pain | Legendary | B | `leaf_rings` | 3e7 | 35 | `foe_leaf` |
| Dragon Bawl Z | Selle | Cell | Mythic | B | `db_perfect` | 1e10 | 170 | `foe_db` |
| One Peace | Arlon | Arlong | Epic | M | `sea_shark` | 900,000 | 11 | `foe_sea` |
| One Peace | Enelu | Enel | Mythic | S | `sea_thunder` | 3e12 | 300 | `foe_sea2` |
| Demon Slicer | Akazo | Akaza | Mythic | S | `ds_upper` | 1e14 | 380 | `foe_ds` |
| Jujitsu Kaisan | Jogoh | Jogo | Epic | M | `jk_volcano` | 1,200,000 | 13.5 | `foe_jk` |
| Jujitsu Kaisan | Mahitoh | Mahito | Legendary | B | `jk_patch` | 5e8 | 90 | `foe_jk2` |
| My Hero Akademia | Shigaraky | Tomura Shigaraki | Legendary | S | `mha_decay` | 1.5e8 | 65 | `foe_mha` |

Robux-exclusive runner (owner 2026-11-04, design doc 4.35; never rolled, not in the Index, no Series, not counted in the rows below):

| Character | Based on | Rarity | Cat. | Id | Base cruise | Model |
|---|---|---|---|---|---|---|
| Saitamo | Saitama (One-Punch Man) | Mythic (proposed) | B | `punch_hero` | 350 | `punch_hero` |

Saitamo's stamina is its own 6 s (`Stamina`, proposed; owner 2026-11-20, was the Mythic 27 s).

Counts per rarity: Common 1, Uncommon 7, Rare 7, Epic 9, Legendary 9, Mythic 9, Secret 2.

Placeholder `Chance` (1 in N) and `SpeedMulti` per id (within the bands above; tunable):

| Id | Chance | SpeedMulti | Id | Chance | SpeedMulti |
|---|---|---|---|---|---|
| `sea_navigator` | 1 (catch-all) | 1.1 | `db_tyrant` | 50,000 | 6 |
| `leaf_medic` | 10 | 1.25 | `sea_flame` | 120,000 | 8 |
| `db_green` | 20 | 1.4 | `ds_sister` | 300,000 | 10 |
| `sea_cook` | 40 | 1.6 | `jk_vessel` | 700,000 | 12 |
| `ds_boar` | 70 | 1.8 | `mha_blast` | 1,500,000 | 14.5 |
| `jk_nails` | 120 | 2 | `leaf_avenger` | 2,500,000 | 16.5 |
| `mha_float` | 200 | 2.2 | `leaf_hero` | 1e7 | 25 |
| `leaf_copycat` | 500 | 2 | `db_prince` | 5e7 | 45 |
| `db_scholar` | 600 (was 1,000, 2026-11-20) | 2.6 | `sea_captain` | 1e8 | 60 |
| `sea_swords` | 2,000 | 3.2 | `ds_hero` | 3e8 | 80 |
| `ds_thunder` | 700 (was 4,000, 2026-11-20) | 3.9 | `mha_hero` | 7.8e8 | 100 |
| `jk_shadows` | 8,000 | 4.6 | `leaf_crow` | 5e9 | 150 |
| `mha_icefire` | 1,500 (was 13,000, 2026-11-20) | 5.25 | `ds_flame` | 1e11 | 250 |
| | | | `jk_king` | 1e13 | 350 |
| | | | `mha_symbol` | 1e15 | 425 |
| | | | `db_hero` | 1.6e16 | 1,000 |
| | | | `jk_strongest` | 5e18 | 2,800 |

Event-only characters (owner 2026-11-03: not rollable, undiscovered Index tiles; owner 2026-12-16: dropped during their weather, design doc 4.55; owner 2026-10-28: in scope; names owner-approved 2026-10-28; odds and multis copied from
the IVS event cars). They belong to a series and count toward its Series bonus. Discovery and equipping persist after
the event. Each event-only character wears its own model, never another character's (owner 2026-12-21; Studio test
`weather_variant_own_model_*`).

| Id | Character | Based on | Series | Rarity | Cat. | Event | Chance | SpeedMulti |
|---|---|---|---|---|---|---|---|---|
| `ds_water` | Giyo | Giyu Tomioka | Demon Slicer | Epic | M | `rain` | 160,000 | 6 |
| `jk_night` | Toje | Toji | Jujitsu Kaisan | Legendary | S | `night` | 4.3e7 | 8 |
| `sea_gold` | Rojer | Gol D. Roger | One Peace | Legendary | B | `gold` | 6.2e8 | 10 |

Catalog total: 44 regular (30 launch cast + 6 Bleech + 8 villains, owner 2026-11-04) + 3 event-only = 47 characters, plus the starter.

Preset trios (the anime's famous team):

| Series | Preset | Members |
|---|---|---|
| Narito Shippudon | Team Seven | Narito, Saske, Sakara |
| Dragon Bawl Z | Sayan Pride | Gokku, Vegata, Gohon |
| One Peace | Straw Crew | Lufy, Zoru, Sanjy |
| Demon Slicer | Kamada Squad | Tanjiru, Zenitsa, Inosuki |
| Jujitsu Kaisan | First Years | Yuuji, Megumo, Nobora |
| My Hero Akademia | Class 1-A | Deko, Bakugoo, Todoroky |

- Art follows design doc section 5 safeguards: in-house models only, no ripped assets, no official logos or audio.

World 2 cast (owner 2026-11-24 asked for it in game; rules, `Chance`, `SpeedMulti`, Cat., series and preset names **proposed**; every file has
`World = 2`; Chance and Cat. per id: `docs/WORLD2_SPEC.md` "Cast in game"). Rarity `Eternal`: Chance band 6e18 - 9e18, SpeedMulti 4,000 -
6,000. World 2 rolls only these. Villain rarities keep World 1's counts (2 Epic, 3 Legendary, 4 Mythic); villains wear their own model.

| Id | Name | Based on | Rarity | SpeedMulti |
|---|---|---|---|---|
| `punch_rider` | Mumon Rider | Mumen Rider | Common | 1.1 |
| `dan_hex` | Jijo | Jiji | Uncommon | 1.31 |
| `kaiju_ice` | Rino | Reno | Uncommon | 1.54 |
| `fr_axe` | Stork | Stark | Uncommon | 1.76 |
| `solo_vice` | Jinhu | Yoo Jinho | Uncommon | 2.1 |
| `saw_nervous` | Kobene | Kobeni | Uncommon | 2.15 |
| `punch_cyborg` | Genus | Genos | Rare | 2.1 |
| `dan_idol` | Airah | Aira | Rare | 2.26 |
| `kaiju_axe` | Kikuru | Kikoru | Rare | 3.16 |
| `fr_staff` | Ferne | Fern | Rare | 3.61 |
| `solo_mage` | Jongen | Choi Jong-In | Rare | 4.1 |
| `saw_fox` | Akki | Aki | Rare | 4.3 |
| `punch_speed` | Speedo Sonik | Speed-o'-Sound Sonic | Epic | 6.49 |
| `dan_medium` | Seika | Seiko | Epic | 8.76 |
| `kaiju_blade` | Hoshena | Hoshina | Epic | 11.2 |
| `fr_hero` | Himmal | Himmel | Epic | 12.7 |
| `saw_blood` | Powah | Power | Epic | 12.5 |
| `saw_katana` | Katanah Man | Katana Man, hybrid form | Epic | 14.3 |
| `dan_granny` | Turbo Grammy | Turbo Granny | Epic | 14.9 |
| `solo_blade` | Sha Hain | Cha Hae-In | Epic | 15 |
| `punch_psychic` | Tatsumako | Tatsumaki | Legendary | 28.1 |
| `dan_psychic` | Momu | Momo | Legendary | 46.6 |
| `kaiju_captain` | Mena Ashiru | Mina Ashiro | Legendary | 55.8 |
| `fr_cut` | Ubbel | Übel | Legendary | 67.8 |
| `fr_scales` | Ora | Aura the Guillotine | Legendary | 74.8 |
| `kaiju_nine` | Kaijo No. 9 | Kaiju No. 9 | Legendary | 80.4 |
| `saw_bomb` | Rezi | Reze | Legendary | 85 |
| `solo_beast` | Yunho | Baek Yoonho | Legendary | 95 |
| `solo_flame` | Barran | Baran, Demon King | Legendary | 98.1 |
| `punch_fist` | Bange | Bang | Mythic | 154 |
| `dan_turbo` | Okaron | Okarun, transformed | Mythic | 181 |
| `kaiju_hero` | Kafko | Kafka, kaiju form | Mythic | 212 |
| `fr_mage` | Frierin | Frieren | Mythic | 233 |
| `solo_ant` | Berru | Beru, Ant King | Mythic | 285 |
| `punch_serpent` | Orochy | Orochi | Mythic | 316 |
| `fr_gold` | Makto | Macht of El Dorado | Mythic | 337 |
| `saw_hero` | Denjy | Denji | Mythic | 370 |
| `punch_monster` | Garoo | Garou, half-monster | Mythic | 389 |
| `solo_goliath` | Golioth | Thomas Andre | Mythic | 415 |
| `solo_monarch` | Jinwu | Sung Jinwoo | Eternal | 4000 |
| `saw_control` | Makina | Makima | Eternal | 5000 |
| `fr_great` | Serye | Serie | Eternal | 5420 |
| `punch_void` | Void Saitamo | Saitama, One-Punch Man | Eternal | 6000 |

| Series (based on) | Preset | Members |
|---|---|---|
| Saw Man (Chainsaw Man) | Division Four | Denjy, Powah, Akki |
| Solo Levelup (Solo Leveling) | Ajin Guild | Jinwu, Sha Hain, Jinhu |
| One Punch (One-Punch Man) | S-Class | Tatsumako, Bange, Genus |
| Dandadun (Dandadan) | Occult Club | Okaron, Momu, Airah |
| Kaijo No. 8 (Kaiju No. 8) | Third Division | Kafko, Rino, Kikuru |
| Frierin (Frieren) | Frierin Party | Frierin, Ferne, Stork |

Named in text but not in the cast (design doc section 5, one list): Mahoraka (Mahoraga, Jujutsu Kaisen), Track 5's card definition only (`TRACKS_AND_BIOMES_SPEC`).
World 2 enemies (design doc 4.47; models later): the 10 tweaked names and their sources are listed in `docs/WORLD2_SPEC.md` "Tracks", part of this one list.

Sidekicks and boss (design doc section 5, one list): Pochito (Pochita, Chainsaw Man), Hawke (Hawk, The Seven Deadly Sins), Kasugay (Kasugai crows, Demon Slayer), Gyokan (Divine Dogs, Jujutsu Kaisen), Choppa (Chopper, One Piece), Beroo (Beru, Solo Leveling), Ryuuk (Ryuk, Death Note), Purple Platina (Star Platinum, JoJo's Bizarre Adventure), Igriz (Igris, Solo Leveling), Kaizel (Kaisel, Solo Leveling), Rikka (Rika, Jujutsu Kaisen), Kurami (Kurama, Naruto), Big Raga (Mahoraga, Jujutsu Kaisen), The Elf Mage (Frieren, Frieren: Beyond Journey's End; ids `boss_mage`, `boss_golem`). Relics: Nobora's Nail (Nobara's nails), Sukana's Finger (Sukuna's fingers), Gojio's Sixfold Eyes (Gojo's Six Eyes), Raga's Wheel (Mahoraga's wheel), all Jujutsu Kaisen.

## Art

- R15-compatible rig, Roblox avatar proportions and lighting (owner 2026-11-03, design doc 5): blocky body, big mesh hair;
  each character distinctly recognisable as its source. "Target look" below replaces the flat face.
- Each rarity adds detail: Common plain; Epic+ gets an aura particle; Mythic+ a trail and unique run style.

### Avatar pipeline (owner 2026-11-03)

- `tools/blender/avatar_base.py` + `build_avatar.py`, run headless:
  `Blender -b --factory-startup --python tools/blender/build_avatar.py -- [<id>...|--sheet]`.
- Body: R15 block proportions (legs 2, torso 2, head 1.3 units; proposed). Same 15 part names.
- Per-character look comes from `tools/blender/avatar_chars/<series>.json`, keyed by `Id`: part colours, eye and mouth
  presets, individually placed hair locks, flat clothing panels, marks, props.
- Budget: at most 12,000 triangles per character (proposed).
- Output: `assets/characters_avatar/<id>/review/{front,side,back,three_quarter}.png` and `contact_sheet.png`; the
  `<id>.blend` files are rebuilt on demand and not committed.
- In game: `export_avatar.py` merges the parts into the 6 `RunnerFactory` parts on one palette texture
  (`build/avatar_glb/<id>.glb`); `upload_avatar.py` uploads them as Model assets under the owner's account (ids in
  `tools/blender/avatar_assets.json`, generated `Shared/CharacterModelAssets`). `Server/CharacterModelService` loads
  them into `ReplicatedStorage.CharacterModels/<id>/<part>` at start; `RunnerFactory` clones those, and falls back to
  the placeholder block rig for anything without a model (`starter`, event-only characters).
- Late loads retry (2026-12-21, docs/BUGS.md late-model-no-retry): a character or Sidekick model that loads on demand
  (another world's, design doc 4.47 "Models") and fails is tried again after **proposed** 30, 60 and 120 seconds
  (`CharacterModelService.LATE_RETRY_AFTER`); each try is one `fetch` (up to 3 requests). After the last it stays on the
  placeholder until a new server. `Loaded_<model>` still turns true after the first try, so the loading screen never waits on
  a retry; rigs wearing it are re-skinned when a retry works. Models loaded at start are not retried (unchanged).
- Baked copies (owner 2026-11-06): `LoadAsset` refuses collaborators in Studio because the assets are under the owner's
  account, so each model is also saved in the place at `ServerStorage.BakedModels/<asset id>`. The game clones that copy
  first and calls `LoadAsset` only when there is none. A newly uploaded model must be baked by the owner, or collaborators
  see the placeholder.

### Target look (owner 2026-11-03; design doc 5)

- `tools/blender/paint/style3.py`: `big_head(k)` and `finish()` (no ink shell, hard facets) on the `style2.py` kit. Plain block hands.
- A mesh parented to a leg must stay at z <= 2: `avatar_merge.py` mirrors a part's top about its centre for its bounds triangles, so anything higher lands below z 0.
- In game every rig is scaled by `RunnerFactory.SCALE` (0.8, proposed); `PARTS`, `HIP_HEIGHT` and `CharacterModelService` follow it.
- Evidence and validation: `docs/CHARACTER_EVIDENCE_PILOTS.md`.

### Painted textures (owner 2026-11-03)

- `tools/blender/paint/char_<id>.py` draws each body face in stud/100 units; `python3 tools/blender/paint/atlas.py <id>`
  writes `assets/characters_avatar/<id>/atlas.{svg,png}` (1024 px, rasterised by headless Chrome).
- A character with an atlas builds as 6 plain UV-mapped blocks plus the script's `HAIR`, `PROPS`, `MARKS` and optional
  `model(parts, kit)` bespoke meshes (`tools/blender/avatar_paint.py`). Locks in a `HAIR_COLOURS` colour take painted
  strands from the atlas's Hair strip; other props use cel swatches in its bottom strip.

### Digital art portrait (owner 2026-11-04)
Required for every character added to the game, as part of its art pipeline, not a later pass.
- Every character with a model has a drawn head-and-upper-torso portrait: bright cel-shaded fills from its own atlas, a bold ink outline, a thin die-cut edge and a straight cut under the chest. Blocky proportions stay, per design doc 5.
- Files: `assets/characters_avatar/<id>/portrait.png` (512 px, transparent) and `head.png`, next to its `atlas.png`, `<id>.blend` and `review/`. `tools/blender/build_avatar.py` draws it with the model and previews, through `tools/blender/portrait/render_portrait.py`; a new character's folder is not complete without it. Upload: `tools/blender/portrait/upload_portraits.py`, which writes `src/shared/CharacterPortraits.luau` and `src/shared/CharacterHeads.luau`. A character is not done until its portrait and head are uploaded and in those registries.
- The portrait is how a character or enemy appears everywhere it is previewed in the UI: the roll animation, the Index and its Enemies page, the Backpack, the starter choice and the enemy showdown banner (owner 2026-11-04). The Team minibar uses `head.png`, the same art with only the head and its hair, breaking out of the top of the circle as design doc 4.3 says (owner, same day). An enemy uses the portrait of the character wearing its model. The 3D model stays in the world (runners, plaza, enemies racing) and where a preview must show a live effect (Market aura and trail detail).
- Sources are our own model and atlas only: no outside art.

## Tests

- `gacha`: rarest-first odds, turbo roll, duplicate adds `Copies`, Index points.
- `catalog`: no real name in any id; the test keeps only hashes of the real names, never the names (owner 2026-10-28).
- `catalog` (cont.): every id unique and never removed (compare to a committed id list), every field valid, every Series id
  exists, every preset has 3 distinct members of its own series.
