# Anime Run — Game Design Requirements

This document is the top rule for the game. Feature specs (`docs/*_SPEC.md`) must never contradict it. Values marked
**placeholder**, **proposed** or **open question** are tunable; everything else is fixed. Only the owner changes a
rule, and every change is recorded here with its date.

Created 2026-10-28 by the owner (Alex Nguyen), derived from Idle Vehicle Simulator (IVS). Research notes:
`docs/RESEARCH.md`.

Owner update 2026-11-14: Sidekick summoning will use the approved Japanese blossom-shrine hybrid: a generated pavilion/landscape backdrop, real 3D stage and posed character models, background-only petals, and restrained camera movement. This replaces the galaxy environment approved on 2026-11-12. Individually styled character auras, Igriz as featured Mythic, costs, tier odds, pity, unlocks and server-authoritative outcomes remain unchanged. Presentation details and activation status are in SIDEKICK_SPEC.md.


## 1. Concept

An idle running simulator on Roblox. The player spins (gacha) for **anime characters based on real anime, with tweaked names** (section 5), puts up to
**3 of them on a team**, and the team auto-runs a chain of tracks against an NPC rival on every track. Each character
has **stamina** that drains while it runs; when it is empty the next character on the team takes over. The run ends
when all 3 are empty, or when the player loses a track to the NPC.

## 2. Core loop

1. Auto-spin characters (free, every `ROLL_INTERVAL` seconds) and discover them in the Index.
2. Build a team of up to 3 characters (order matters).
3. Start a run on the start pad: the team auto-runs Track 1, 2, 3 ... against each track's NPC rival.
4. Each track won pays its pad value straight into Money as the team crosses that track's finish (checkpoint), with a short "Cashed out +$X" notice (owner 2026-11-10, replaces the run bank / UNBANKED).
5. The run ends:
   - **Team exhausted** (all 3 at 0 stamina): the per-distance share of the current track (below) is paid into Money; the player returns to the spawn. With Auto on, the next run then starts by itself (owner 2026-11-20, 4.3).
   - **Player stops** (Stop button, death, leave): nothing more is paid; every track already won was paid at its finish.
   - **Loss** (NPC reaches a track's finish first): loser screen; back to the start track. Money already paid at earlier checkpoints stays (owner 2026-11-10: there is no bank to empty).
6. Each character runs at a fixed cruise speed (rarity x category, times the speed multi; 4.13). There is no Speed stat.
7. Money buys upgrades; rebirth needs and resets Money for luck, speed and a stat point (4.14). There is no player level or XP.

## 3. Rules carried over from IVS unchanged (rename only: car -> character)

| Rule | IVS source |
|---|---|
| Numbered, point-to-point track chain; each track starts on the previous finish; after the last track the run loops back to its checkpoint track (4.15; replaces "loops back to Track 1", CORE-10) (owner 2026-11-30, approved as recommended) | `TrackBuilder`, `TrackValidator` |
| Wide checkpoint area and WinPad at each finish; pad `Cash = PayoutCurve.Cash(n)` ($100 on Track 1, then x10 / x7.5 alternating) | `PayoutCurve` |
| One NPC rival per track, client-side only, left lane; player wins if they reach the finish before the NPC's known time | `NpcRacer`, `NpcConfig` |
| Each won track pays into Money at its finish with a cash-out notice (owner 2026-11-10; no run bank) | `RaceService` |
| The runner holds exact cruise speed everywhere (no acceleration, no corner slowing) | `RaceService` rail |
| Auto-roll every 3 s (placeholder), turbo luck every 10th roll x30 (placeholder; x10 until 2026-11-20), rarest-first roll check `min(1, luck / Chance)` | `GachaConfig` |
| Index: discovering = owning; stat points from unique discoveries; allocations saved, points derived | `GachaService` |
| Duplicates add `Copies` and pay no Money, unless sold (owner 2026-11-04, 4.36) | IVS 2026-10-22 |
| Weather events (Rain, Night Race, Gold Rush, Clear, Aurora); 3 event-only characters, not rollable for now, listed in the Index as undiscovered tiles, kept in saves that own them (owner 2026-11-03); numbers and the Night Race cap: 4.49 (owner 2026-11-30, approved as recommended) | IVS `docs/WEATHER_EVENTS_SPEC.md` (to be written here from the code for review, 4.49) |
| Rebirth resets Money (4.14) | `RebirthService` |
| Session-locked saves through `UpdateAsync` | `PlayerData` |
| Server decides every number that matters; the client only displays | IVS "Technical and data requirements" |

## 4. What changes

### 4.1 Characters replace cars
- A character is a catalog entry with a permanent `Id`, `Name`, `Rarity`, `Chance` (1 in N), `SpeedMulti` (no cruise
  effect, 4.13), `Stamina`, `Category` (4.5), `Series` (4.8) and an archetype. Spec: `docs/CHARACTER_GACHA_SPEC.md`.
- The player runs on foot as the active character (a rigged, animated model on the race rail). There is no vehicle.
- IVS cars and car-only features are not part of Anime Run (owner 2026-10-28): the 111 IVS car entries, car models
  (the car body included), gamepass cars, the Ember Wyvern dragon and the Singularity orb are removed. Characters run
  as a placeholder anime runner rig on the race rail (4.10).

### 4.2 Team of 3
- The player equips a **team**: 3 ordered slots. The same character may not be in two slots. A team needs at least
  1 character. Spec: `docs/TEAM_AND_STAMINA_SPEC.md`.
- Slot 1 starts every run; slot 2, then slot 3, take over when the one before is empty.
- A kept roll (not auto sold) fills an empty slot, never a filled one (owner 2026-11-20). A run's team is fixed, so a roll
  kept while running joins when the player is next on foot. Server side (`GachaService.FillTeam`).
- The player fills and swaps the 3 slots on foot (owner 2026-11-02): pick a character in the Backpack, then tap slot
  1, 2 or 3 to put it there (a character already on another slot swaps places; tapping its own slot takes it off).
  The single equip (Index, roll toast) puts a character on slot 1.

### 4.3 Stamina
- Every character has a stamina bar (0-100%). It drains only while that character is running.
- The drain rate depends on rarity (owner 2026-11-02): Commons tire at about 12-15 s and Secrets at 30 s. Seconds of
  running (in-between values proposed): Common 13.5, Uncommon 17, Rare 21, Epic 21, Legendary 24, Mythic 27, Secret 30
  (owner 2026-11-20: Uncommon 17 and Rare 21, were 15.5 and 18).
- Speed matters more than stamina (owner 2026-10-30): the rarity spread in stamina is small. A team clears a few
  tracks per run and progresses track by track through checkpoints (4.15), not the whole chain in one run.
- While a runner runs, a vertical blue stamina bar is fixed to the right of its visible character (owner 2026-11-02),
  showing the active slot's stamina. Client display of the server's `Stamina<n>` / `RunSlot`.
- At 0 stamina the next non-empty slot takes over at once, at its own cruise speed. The NPC race timer keeps running.
- Stamina refills to 100% for every character at the start of every run (owner 2026-10-28). It never carries over.
- A Stamina power-up (4.44, owner 2026-11-16) holds the running character's stamina still for 2 s: no drain, no
  overfill (replaces the 2026-11-11 overfill past 100%).
- Stamina bar look (owner 2026-11-03): the bar drains smoothly, a lighter trail shows the stamina just lost, the fill
  turns from blue to amber to red as it runs low (thresholds placeholder: 50% / 25%) and pulses when low, and it
  refills with a flash when the next runner tags in. Display only.
- Team row (owner 2026-11-03): each portrait is only the character's avatar head; rarity is not shown on the row. The
  current runner gets a clear animated indicator (enlarged, glowing ring, a bobbing marker); every portrait shows its
  stamina on a thick arc, with its stamina seconds left as a number (orchestrator default); tired runners grey out with
  an animation; the tag-in plays a short pop. The team bonus (4.8), if any, shows as a small badge on the row.
- When the last character reaches 0 the run ends as a **soft end** (owner 2026-10-28).
  With Auto on, the player returns to the spawn as usual and the next run starts by itself after a short wait (3 s,
  **proposed**), unless the player, a duel or an event changed the state first (owner 2026-11-20). Nothing fakes input,
  so Roblox's idle kick still applies.
  Exhaustion pays per distance (owner 2026-11-01): the track being run when the team tires adds
  `PayoutCurve.Cash(n) x distance covered / track length` straight into Money, with the cash-out notice (share placeholder 1.0; no bank since 2026-11-10).
  Track lengths are unchanged; Track 1 is not shortened (owner 2026-11-01). Track 1 balance is fine as is: no retune of
  Common speed, stamina or Track 1 length (owner 2026-11-03).

### 4.4 Losing stays a speed comparison
- The NPC's track time is fixed when the track starts; if the player's team reaches the finish later, the player loses.
  A swap to a slower character mid-track can turn a win into a loss: team order is part of the strategy.
- Track power-ups (owner 2026-11-11, 4.44) change the team's speed and stamina on the way, so they count too.

### 4.5 Runner categories (owner 2026-10-28)
- Every character has one category that trades speed against stamina (multipliers placeholder):
  - **Sprinter**: cruise x1.25, stamina x0.9 (proposed).
  - **Balanced**: x1, x1.
  - **Marathoner**: cruise x0.8 (owner 2026-10-30), stamina x1.1 (proposed).
- Rarity sets the base speed and base stamina; the category scales them. Category speed multiplies the
  cruise directly, so Marathoner x0.8 is a real 20% slower (owner 2026-10-30); the result counts inside `MAX_CRUISE` (800), the only cruise cap: there is no damping step (`CruiseStatMulti` is retired) and no `MAX_CRUISE_TOTAL_MULTI` (CORE-09) (owner 2026-11-30, approved as recommended).
- Shown to the player (owner 2026-11-03): hovering a team row portrait (tap on touch) opens an info card with the
  character's name, its category with the category's speed and stamina effect, its cruise (studs/s) and its stamina
  (seconds). The card does not show rarity.

### 4.6 Stamina stat point (owner 2026-10-28)
- Index stat points can be put into a stat **Stamina**: each point adds +5% stamina to every character (placeholder),
  additive with other points.
- Upgrade tree **Stamina** branch (owner 2026-11-03): each owned tier adds +% stamina to every character, added to the
  Stamina stat points' part: `1 + 0.05 x Alloc_Stamina + tree bonus` (placeholder +10% per tier, 5 tiers, +50% max).
  Priced like the Speed branch (weight 1, placeholder). It sits on the free hex direction off Start.

### 4.7 Stamina potions (owner 2026-10-28)
- A potion category **Stamina** (IVS `BoostConfig` pattern): a timed boost of stamina for every run started
  while it is active, in the tiers below. Sold in the Shop as potion packs (Robux developer products) and given
  by daily login and codes, like the IVS potions. Not a random item. Never pays Money.
- Potion tiers (ECON-04; the shipped tiers replace "x1.5 stamina, 15 minutes" and the Speed "x1.25") (owner 2026-11-30, approved as recommended): every potion category (Luck, Money, Speed, Stamina) has tiers I, II and III at x1.25, x1.5 and x2, each lasting
  60 s (placeholders; `BoostConfig`). The Robux packs sell tier III.
- Potion sources besides Shop packs, daily login and codes (owner 2026-11-30, approved as recommended):
  - every track won adds one tier I potion to the bag, the category turning with the track number (Luck, Money,
    Speed, Stamina from Track 1; `BoostConfig.WinReward`) (ECON-03);
  - the Market sells every potion for Money: tier I $5,000, tier II $10,000, tier III $20,000 (prices **proposed**;
    `BoostConfig`) (ECON-05). Money potions are not paid random items.

### 4.8 Series and preset team bonus (owner 2026-10-28)
- Every character belongs to one **Series** (a tweaked-name take on a real anime, section 5).
- **Series bonus**: all 3 team slots from the same Series -> +20% stamina for the whole team (placeholder).
- **Preset teams**: named trios defined in the catalog (e.g. a series' main squad). A team with exactly those 3
  characters, in any order, gets the preset bonus instead of the Series bonus: +40% stamina and x1.1 cruise
  (placeholders). The cruise part counts inside `MAX_CRUISE`; there is no `MAX_CRUISE_TOTAL_MULTI` (CORE-09) (owner 2026-11-30, approved as recommended).
- Only full 3-character teams get a bonus. The best one applies; bonuses never stack with each other.

### 4.9 Map redesign: longer tracks and anime biomes (owner 2026-10-28)
- Track n is `984 x F x 1.25^(n-1)` studs, F = 3 (owner 2026-10-30; Track 1 about 2,950, Track 10 about 22,000).
  Track 1 gets a new, longer layout. NPC speeds are unchanged.
- Every track has an anime-inspired biome: one per series (Tracks 1-6, in series order) plus 4 classic anime worlds
  (Tracks 7-10). Biomes follow section 5 (evoke, never copy logos or symbols). Spec: `docs/TRACKS_AND_BIOMES_SPEC.md`.
- Biomes are researched (owner 2026-10-30): before building a track layout or biome, research public information on
  its anime (locations, layout, architecture, palette, landmarks) and match it closely in layout, assets and world
  building. Section 5 safeguards still hold: no logos, symbols, real names, show kanji, ripped assets or exact copies
  of an iconic design.
- Full biome worlds (owner 2026-10-30): each track is a full world, not props along a road. The layers are
  code-generated Terrain + water, in-house uploaded meshes, per-zone client atmosphere (sky, lighting, fog, grade,
  particles) and ambient audio. Biome sky and light changes are client-local only; the server's `Lighting` stays
  untouched. Heavy layers follow the REDUCED EFFECTS setting. Spec: `docs/BIOME_ENVIRONMENT_SPEC.md`.

### 4.11 Speed stat scale (owner 2026-10-30) - RETIRED 2026-11-01 with the Speed stat (4.13)
- Only this remains: the save store is `PlayerStats_v2`; pre-scale test saves were wiped, older stores stay untouched.

### 4.10 World redesign (owner 2026-10-28)
- Anime town plaza hub at the centre, the track chain spiralling out from the hub's
  start gate through the 10 biomes. Spec: `docs/WORLD_REDESIGN_SPEC.md`.
- Owner 2026-11-11: the plots and the Dojo squad are removed (4.43).

### 4.12 Track camera (owner 2026-10-31)
- While the local player's runner is racing, the camera yaw follows the runner's direction of travel along the track,
  like shift-lock. The player still pitches and zooms; turns are smoothed, never snapped.
- A Settings toggle, TRACK CAMERA, switches it. Off = the regular camera. Default ON (placeholder). Join camera (owner 2026-11-30, "On join only"): on joining either world the camera starts behind the player facing Race Start; respawns keep the regular camera. Values **proposed** in `docs/CAMERA_SPEC.md` "Join".
- Client-only display; no server number changes. Spec: `docs/CAMERA_SPEC.md`.

### 4.13 Fixed character speed, no Speed stat (owner 2026-11-01)
- There is no Speed stat and no speed gain. Each character has a fixed cruise speed (studs/s) set only by its rarity
  and its category (4.5). New players run slow. The character's `SpeedMulti` never enters cruise.
- Base cruise by rarity, Balanced (proposed; NPC formula, placeholder, `48 x 1.363^(n-1)`; owner 2026-11-20: Tracks 2-8
  use set placeholders instead, 56 / 66 / 88 / 130 / 190 / 280 / 410 studs/s, `NpcConfig.Tracks[n].Speed`): Common 24, Uncommon 33,
  Rare 48, Epic 90, Legendary 200, Mythic 450, Secret 700. Category multiplies it: Sprinter x1.25, Balanced x1,
  Marathoner x0.8 (4.5).
- Enemy speed (owner 2026-11-05): a starter or other Common with no multis never outruns the Track 1 enemy. A Rare is
  about level with it. Later enemies scale up from there, staying below `MAX_CRUISE`.
- Speed multi = everything that scales that fixed cruise, multiplied together, capped by `MAX_CRUISE` (800 studs/s):
  - Index stat points in Speed: +% cruise per point (placeholder +2% per point, additive with the other stat points).
  - Speed potions: timed x cruise, tiers x1.25 / x1.5 / x2 for 60 s (placeholders; 4.7, ECON-04) (owner 2026-11-30, approved as recommended).
  - Upgrade tree **Speed** branch: each owned tier adds +% cruise to the character, additive with the Speed stat points
    (placeholder +10% per tier, 5 tiers, +50% max).
  - Preset team bonus x1.1 (4.8).
  - Upgrade tree **Money** branch (owner 2026-11-03): +10% Money per tier, 5 tiers.
  - Auras and trails: one aura and one trail equippable per team slot; each slot's aura and trail scale only that
    slot's character (damped, as `RaceConfig.ItemCruiseMulti`). A player may own up to 3 copies of each aura and each
    trail, each copy at the item's full price (owner 2026-11-04); one copy is worn on one team slot.
  - Rebirth: +5% cruise per rebirth level (owner 2026-11-03, placeholder; 4.14), additive with the Speed stat points
    and the upgrade tree Speed branch; its +1 stat point can also go into Speed.
  - A character's Sidekick (4.36) and Relic (4.38), when they give speed (owner 2026-11-04).
- Removed: `leaderstats.Speed`, Speed gain while running, Speed rewards and codes, the Speed leaderboard, gate signs
  showing a Speed requirement. Saved `Speed` is ignored (kept in old saves, never read).
- Saitamo's base cruise is 350 (owner 2026-11-04, 4.35), the one exception to rarity x category. The speed multi applies as usual.
- Admin test runner Kami: admin command `/kami [player]` gives and equips Kami for the session only (never saved, never
  rolled, not in the index). Kami cruises at 800 studs/s, equal to `MAX_CRUISE`. Kami has infinite stamina and
  wears Narito's (`leaf_hero`) model and runs his NinjaRun (owner 2026-11-09). The admin commands `/kami` and `/equip`
  keep working during a run (admin test tools); only the player's own single equip (Index, roll toast) is refused
  mid-run (owner 2026-11-30, approved as recommended).
- Admin test commands (owner 2026-11-04): `/narito [player]` adds Narito (`leaf_hero`) to the index. `/newplayer` erases
  the sender's own save and kicks them, so the next join is a brand new player (starter popup, 4.21; arrival flow, 4.24).
  It takes no target. Only pending gifts and their receipts stay, so a paid gift is not lost or paid twice. A receipt always reaches the recipient chosen when that purchase was prepared: a buyer has at most one unresolved gift per product; a new gift of the same product to a different recipient is refused with "Finish your pending gift first" until the earlier one resolves or expires after `RECEIPT_DAYS` (90) (owner 2026-11-29, accepted from the full audit, D-05). `/wipe` stays
  as it is: a live reset of progress with no starter popup.
- HUD: the speedometer and the cruise read-out (`RacerHud/Speed`) are removed. The profile's CRUISE row and the
  character cards still show cruise.

### 4.14 Rebirth (owner 2026-11-01)
- Each rebirth level gives: luck multi, +5% cruise (owner 2026-11-03; placeholder, `RebirthConfig.SPEED_PER_REBIRTH`,
  +100% at rebirth 20, capped by `MAX_CRUISE`) and +1 stat point (the "stat boost"). The Rebirth panel shows all three
  rewards, with the speed icon on the speed tile. Luck and speed show the total after the next rebirth; the stat point
  tile shows the points that rebirth gives.
- Stat points are spent in the Rebirth panel's STATS tab (owner 2026-11-05; 4.40).
- Money stat point: each Index stat point in Money adds +10% to race payouts, additive with the other stat points
  (placeholder; `GachaConfig.PER_POINT.Money`) (owner 2026-11-30, approved as recommended).
- Rebirth resets Money.
- Player levels and XP are removed. Rebirth n+1 needs Money >= `BASE_MONEY` x `MONEY_GROWTH`^n: $100K for rebirth 1,
  x10 each up to rebirth 7, then x4 each (placeholder; owner 2026-11-20, was x10 throughout: `1e5 x 10^min(n,6) x
  4^max(0,n-6)`; `RebirthConfig`). Old saves keep `Level` / `XP` unread. The rebirth XP multi is gone; the
  luck totals table is unchanged.

### 4.15 Sensei checkpoints (owner 2026-11-02)
- The plaza sensei opens the Tracks panel, one scrolling list of long horizontal cards, one per track (owner
  2026-11-04, replaces the card grid and detail pane). A card shows only: the track number, a screenshot of that
  track's road (no 3D render), the biome's in-game name, one brief definition of the place in its anime's story,
  the recommended speed and the enemy's name. Length, payout and times are not shown. Definitions: `TRACKS_AND_BIOMES_SPEC`
  "Track card definitions" (proposed copy, tweaked names only, section 5).
- Clicking an open card picks it as the player's **checkpoint**, the track their runs start on
  (`Remotes.SetCheckpoint`, server-validated). The current checkpoint's card is marked. A locked card stays dimmed
  with its lock, and clicking it picks nothing.
- Recommended speed is the lowest whole speed above the enemy's cruise speed (proposed; `NpcConfig.RecommendedSpeed`).
- Track 1 is always open. Track n opens once Track n-1 is beaten (`BestTrack >= n - 1`): the player can pick up to
  the track they are stuck on; every later track stays locked until they pass it.
- The pick is saved (`Checkpoint`) and clamped to what is open. A run starts on the checkpoint track; a loss sends the
  runner back to the start of the checkpoint track; after the last track the run loops back to it.
- **Checkpoint bonus**: in one run, each track won after the checkpoint track pays its pad cash x
  `min(BONUS_CAP, 1 + BONUS_PER_TRACK x k)`, k = tracks past the checkpoint track (placeholders +10% per track, cap
  x3, owner 2026-11-20, was x2; `CheckpointConfig`). The checkpoint track itself pays x1. k restarts when the runner goes back to the
  checkpoint (loss, loop) or the run ends (stop, team exhausted).
- A won track that paid the bonus shows a popup "CHECKPOINT BONUS x1.2 · $paid" (placeholder art and timing:
  0.25 s in, 1.5 s hold, 0.5 s out; client-only display).

### 4.16 Leaderboards removed (owner 2026-11-01)
- All leaderboards are removed from the plaza for now. Board data stores are left untouched. (Replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 2, owner: the boards return as new models; the logic and stores stay.)
- The Best Roll pedestal stays and keeps showing the server's best roll.
- Speed Doubler game passes are removed for now; nothing else in the shop changes.

### 4.17 Biome welcome popup (owner 2026-11-01)
- When the local player's runner enters a new biome, a small popup fades in with the biome's display name (e.g.
  "Shibuyo Underground") and fades out (placeholder: 0.4 s in, 2 s hold, 0.6 s out). Client-only display.

### 4.18 Loading at high speed (owner 2026-11-01)
- Biome meshes and textures must be loaded before a fast runner reaches them; sky and lighting must switch quickly at
  a biome boundary at any speed. Use the cheapest approach that keeps up at `MAX_CRUISE`. Client display only.
  A Speed power-up (4.44) may run 1.2 x `MAX_CRUISE` for 1 s (owner 2026-11-16): the budget stays at `MAX_CRUISE`, the per-track `RunHold`
  (4.25) still catches a boosted runner, and a late biome switch during that 1 s is accepted (**proposed**, taken on the
  owner's standing word 2026-11-11; see OWNER_QUESTIONS).
- Biome while racing: the server publishes `RunTrack` (the track whose finish pad is still ahead) on the runner rig; the
  client takes the biome from it and switches at once at the finish pad. The nearest centre line (`ZoneAt`) is used only
  while walking. There is no speed look-ahead.

### 4.19 Workshop stat boost (owner 2026-11-03) - RETIRED 2026-11-11 with the Dojos (4.43)
- Only this remains: the Money paid for workshop levels is refunded once at the first load after the change (4.43).

### 4.20 UI animations across the board (owner 2026-11-03)
- Every player-facing UI animates. Display only; every animation goes through `Client/UiMotion`, so Roblox Reduced
  Motion and the in-game REDUCED EFFECTS land it at once. Timings below are proposed placeholders.
  - Panels (every PanelSwitch panel): open = scale 0.9 -> 1 with Back easing + fade in, ~0.2 s; close = scale to 0.95
    + fade out, ~0.12 s. List / grid items stagger in on open (~0.03 s apart, at most ~0.3 s total).
  - Buttons (HUD, panels, tabs): hover grows, press shrinks, release pops back (sizes stay the HUD layout rule's
    1.035 / 0.97, orchestrator default); disabled buttons do not move.
  - Tabs and selections: the active marker slides / tweens to the new tab; selected tiles pop.
  - Numbers: HUD counters (Money, Gems) count up / down over ~0.3 s; panel numbers update at once so no number
    is ever shown wrong (orchestrator default).
  - Toasts, popups and banners: slide + fade in, hold, fade out; badges pulse while something is claimable.
  - Gameplay feedback stays readable: no animation hides a number or blocks input for more than ~0.2 s.
- Low-end default (owner 2026-11-20): while the player has not chosen REDUCED EFFECTS this session (the toggle is not
  saved), it starts on when Roblox's graphics level is 1-3 or the device is touch-only with a small screen (shorter
  side 500 px or less, **proposed**). The toggle still flips it. Boss effects follow it as in 4.37.

### 4.21 Starter choice (owner 2026-11-03)
- A new player gets a popup and chooses one of 3 starter characters: Ruffy, Karate Kid, Sayan. The pick is their first
  Team member; they roll the next two to fill the Team. Saves that already have rolls or characters get no popup.
- Starters are not rollable and not in the Index, like the old `starter`. Stats are **proposed**: Common, cruise as the
  old starter, Balanced, no Series. Look: same model as Lufy, Narito, Gokku (mapping **proposed**: Ruffy = Lufy,
  Karate Kid = Narito, Sayan = Gokku).
- Auto-roll is off for a new player until a spotlight tutorial has them turn it on (owner 2026-11-04). After the pick's
  reveal (about 4 s, proposed) the screen dims except for one spotlit control and a short line of text: first the compact
  roll card, which opens the roll view, then its AUTO button. Nothing else takes clicks until AUTO is on, and the
  tutorial cannot be skipped. A save with 0 rolls starts with auto-roll off and gets the tutorial on each join; any save
  with a roll keeps the default of on. No new saved field.
  Look (owner 2026-11-04; sizes and timings proposed): the dim closes in on a rounded spotlight that glides from step to
  step, with a pulsing gold ring, a ripple and a bobbing arrow. A caption card shows the picked starter's drawn head,
  "STEP 1 OF 2" and the instruction. Turning AUTO on plays a gold burst and "AUTO ON!", then the dim fades away. Reduced
  Motion keeps the spotlight, ring and card and drops the movement.
- The roster in play is these 30 models plus the 3 starters that reuse them.

### 4.22 Collection cards: Index and Backpack Characters (owner 2026-11-03)
- Layout ideas from the owner's reference screenshot, no copied art. Index tiles and Backpack Characters tiles share one
  card (`Components.CardFace`): rarity-tinted background, rarity inner border (Secret rainbow), the character's upper
  body filling the card, cruise in gold above a bold name, category badge top right. Outer border: green = on the Team,
  white = picked (Backpack), dark otherwise. Sizes, colours and cell counts are **proposed** placeholders.
- Index: undiscovered cards stay a black silhouette with "?", rarity and public odds; discovered cards add name, cruise,
  category and Equip. Catalog order is unchanged.
- Backpack Characters: a Sort button (Rarity, Speed, Stamina; **proposed**) and a name search in the header. The default
  stays Rarity, least rare first (owner 2026-10-20). Top left of a card: `TEAM <slot>` on the Team, otherwise the copies badge when
  more than 1 is owned. The badge counts total owned (spares + 1, so 2 owned reads "x2") and redraws as copies land
  (U15) (owner 2026-11-30, approved as recommended). Display only: the server still decides every number and every Team change.

### 4.23 Ninja run for the Leaf series (owner 2026-11-03)
- A character's optional `RunStyle` replaces the universal run (4.34) (`docs/CHARACTER_GACHA_SPEC.md`). All 5 Leaf characters and
  Karate Kid, who wears Narito's model, use `NinjaRun`: torso leaning forward, both arms straight back, head looking ahead. Angles
  are **proposed** placeholders. The blocky body stays unchanged: only part positions move.
- `NinjaRun` adds a short client-side effect on the player's runner while moving: air streaks and foot dust. It is free,
  display only and has no gameplay effect. It stays short so it never competes with Market trails and auras. REDUCED
  EFFECTS removes the dust. NPCs wearing the character get the pose, not the effect.
- Characters without a `RunStyle`: 4.34.

### 4.24 First impression: arrival, plaza and Dojo look (owner 2026-11-03)
Display only; no gameplay number changes. Sizes, timings and positions are **proposed** placeholders unless stated.
Spec: `docs/WORLD_REDESIGN_SPEC.md` section 7. The plaza is drafted in Blender first and shown to the owner
before any Studio work.
- **Loading screen**: the game's logo (`assets/logo/AnimeRunLogo.png`, owner's art) and a loading bar showing real
  progress. It does not finish until the assets a player sees first have loaded on their client (the plaza and Track 1
  world ready; plaza, sky and HUD assets and the characters on screen preloaded; content queue empty, at most 4 s
  of grace, proposed), and it stays up at least 8 seconds. Keep the load short; far biomes and other characters load
  behind the game. Safety limit 90 s (proposed): a stuck asset never traps a player. Shown on every join (proposed).
  Backdrop (owner 2026-11-11, replaces the hybrid dusk scene of 2026-11-10): intro draft B3 "Distant crowd"
  (`assets/ui/loading/SakuraGateBackdrop.png`, source `tools/intro_screen/`): the dusk sky and mountains, a red torii with
  sakura branches, lanterns and falling petals, and a small crowd of roster characters beyond the gate in shadow and mist,
  tinted into the scene with no cut-out outlines; it fills the screen behind the logo and the real loading bar; the bar is cyan
  with a pink outline as in the draft. Sizes **proposed**.
- **Reveal**: on a player's first join, a skippable camera sweep of about 5 s over the plaza, through the torii (the pagoda gate from 2026-11-30, 4.43 "Sakura Dojo Hub" item 1) and down
  to the spawn. Reduced Motion replaces it with a cut.
- **Starter pick**: stays a popup (4.21) with a lighter dim so the plaza shows behind it. The pick plays an in-world
  reveal: a petal burst and the chosen character's hero pose. The first auto-roll waits about 5 s (proposed) so its result card does not cover it.
- **First goal**: a petal trail leads a new player from the spawn to the gate. The Daily panel does not open by itself until their
  first run ends (its button still works). The gate plays a burst when they first cross it.
- **Sky loop**: 2-3 client-only runners with trails lap the plaza at high speed. Client display only; these are not players or NPC rivals. (Replaced 2026-11-30 by the outline track of 4.43 "Hub layout H1": the runners lap the floor's outline on the ground; the raised circular loop and its posts are gone, owner 2026-11-30.) (Outline replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 10.)
  The 2 Legend pedestals are removed (owner 2026-11-10; the exclusive pedestal takes their place).
- **Exclusive pedestal** (owner 2026-11-04, 4.35; moved 2026-11-10; moved again 2026-11-11 to the terrace's middle step, 4.43): one pedestal advertises Saitamo: its model on
  the pedestal, a floating header with its rarity and hero name, and a prompt that opens the 999 Robux pass and shows 350 studs/s. Client-only.
  Its place is slot 1 of the L5 balcony prow (owner 2026-11-29, 4.43 "Balcony prow"); it stays hidden (owner 2026-11-29, "stays hidden": `PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE` stays false), so slot 1 shows the sealed lotus bud like the other slots (slot replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 3: pedestal 1 of three, plain plinth and aura, no bud, facing the spawn; still hidden).
- **Plaza atmosphere**: falling petals and quiet forest ambience reusing Track 1's reviewed sounds. The sakura's trunk is solid.
- **Plaza lighting**: the plaza (Zone 0) gets its own golden-hour sky and lighting, client-local like every biome. The
  server's `Lighting` stays untouched.
- **Wayfinding**: the Market and the Race Start area are clearly marked, in bold, and placed so a player can always
  tell where they are and where to go. Each has a large bold sign on the landmark itself (Race Start: a banner on the
  torii, on the pagoda gate since 2026-11-30, 4.43 "Sakura Dojo Hub" item 1; Market: a large flat sign on the Market itself, owner 2026-11-04, replacing the entrance arch). Race Start also has a floating bold label high above it, seen across the plaza; the Market's floating header follows the economy wing (Service headers, owner 2026-11-04; Two wings 2026-11-10).
  Labels show only on foot and hide up close (proposed for Race Start: within 20 studs, out to 260 studs).
- **Service headers** (owner 2026-11-04; Potions removed with its stall, owner 2026-11-30, 4.43 "Hub layout H1"): Index, Shop, Potions (removed 2026-11-30 with its stall, owner, 4.43 "Hub layout H1"), Market, Sidekicks (the summon altar, 2026-11-10), Sensei and Race Start (Items and Quests added 2026-11-30 by 4.43 "Sakura Dojo Hub" item 6) each float a bold white italic label with a dark outline over a coloured emblem behind the word. Display only. Sizes, colours, heights and distances are proposed. Market's header matches Index and the rest of the economy wing: just over its roof, same size and distances (owner 2026-11-04). Race Start keeps its label high above the landmark (Wayfinding); its distances stay as there. The flat signs stay.
- **Two wings** (owner 2026-11-10, Layout C, `assets/plaza_draft/Layout_C.png`; replaces Clear plaza's service row, Best Roll gap, Legend placement and Dojo sight rule; **positions replaced 2026-11-11 by the Spawn showpiece ring, 4.43; the Potions stall and the sky loop removed 2026-11-30, 4.43 "Hub layout H1"; positions replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 1**): the spawn and the RACE START gate stay where they are. Facing the gate from the spawn, the economy wing is one straight row on the right, parallel to the spawn-gate path and facing it: Shop, Potions, Market, Index, from the spawn end toward the gate (replaced by 4.43; since 2026-11-30, owner, 4.43 "Hub layout H1": Potions removed, Shop and Index grouped by the Market). The summon wing on the left faces the path too: the Sidekick summon altar (4.36) in the middle, Best Roll on the spawn side, the Saitamo exclusive pedestal on the gate side (owner 2026-11-10; was the 2 Legends). The Sensei stands beside the gate. Positions are in `docs/WORLD_REDESIGN_SPEC.md` section 4 and are **proposed** (tunable within this arrangement). The rest of Clear plaza still holds: no Rebirth shrine, one in-house Market stall, plain path, one Great Sakura, the sky loop (replaced 2026-11-30 by the outline track, owner, 4.43 "Hub layout H1").
- **Clear plaza** (owner 2026-11-04; placement parts replaced by Two wings 2026-11-10; tree, path and lantern rules replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 7): the Rebirth shrine is removed (Rebirth opens from its HUD tile). The Market is one in-house stall with no empty structures and no art from the fork. Repeated decoration is removed: the path is plain, with the RACE START torii and 4 stone lanterns framing its gate end (no banners); one Great Sakura is the only plaza tree. The sky loop stays (replaced 2026-11-30 by the outline track, 4.43 "Hub layout H1").
- **Fresh-save checks** (dev tool, Studio only; orchestrator default): the attribute `TestSaveKey` plays a Studio session on a separate save and skips leaderboards, so first-join checks never touch a real save. It has no effect on a live server.
- **Harness saves** (dev tool, Studio only; owner 2026-11-24 asked for the fix, wording is the orchestrator's default): a test harness never writes a real save. The first harness trigger of a Studio session (server tests, a UI fixture, a UI run, click or scenario) moves that session's saves to an in-memory copy of the save, read once and never written back; gift routes go to memory and leaderboards are skipped. There is no way back in the same session. The client UI harness refuses to run until the server reports the session isolated. It has no effect on a live server.
- **Dojo with cyber accents** (owner 2026-11-10, after rejecting the full cyber and the hybrid Studio builds; replaces the "Enclosed cyber dojo" of the same day; torii, Great Sakura and wall screens replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" items 1 and 7, the trim and drones kept toned to fit; the "no wall" reading for scenery replaced by item 9's mountain ring): no enclosed area, no wall and no blast door. The plaza keeps its look (golden-hour lighting, the Great Sakura, stone lanterns, petals and forest ambience, the wood torii, the stalls as built, the building positions (the showpiece ring since 4.43), wayfinding, service headers and sky loop (the sky loop replaced 2026-11-30 by the outline track, 4.43 "Hub layout H1")). Hybrid cyber elements are added on top: neon trim on the torii and stall roofs, small wall screens on the stalls, a holo scanning ring at the RACE START gate (replaced by the portal pick `gyro`, owner 2026-11-29, 4.48), and a few warm-lit drones. Owner approved the accents from Studio screenshots 2026-11-10 (https://claude.ai/artifact/R2rirais8VST2kr1PcKjwG); sizes, colours and amounts stay **proposed**.
- **Spawn showpiece** (owner 2026-11-11): the Dojos are gone; the freed ring's new use is in 4.43.

### 4.27 Phone and tablet HUD (owner 2026-11-03)
- Phone and tablet HUDs shrink; desktop never does (owner 2026-10-28, confirmed for Anime Run 2026-11-03). The Auto / Upgrade pair (4.40) may shrink on 4:3 tablets.
- At viewport height 400 or less (`StackMaxHeight`) the Auto / Upgrade pair stacks, and it hides while a panel is open. Desktop keeps it drawn.
- Backpack tabs may shrink on phones to fit the rail, as Market's do (minimum scale 0.1).
- Test rule: a roll that plays behind the loading screen still counts, but its animation timing is not judged, because no player sees it.

### 4.25 Track loading (owner 2026-11-03)
- The server builds Tracks 1-5 before a player can load in. Tracks 6-10 then build behind the game, nearest the players first. A run must never reach a track that is not built yet.
- Build after join (owner 2026-11-10): players can join once Tracks 1-5 are built; Tracks 6-10 then build one track at a time ("one per frame" meant one track at a time, each build yielding inside: at least once per 200 props and no stretch over 0.1 s without a yield, an approved performance budget (owner 2026-11-30, approved as recommended)), nearest the players first (a track a player is on or headed to jumps the queue). A run that would start on, or a runner who would cross into, a track not built yet holds at the spawn gate or that finish line, with a "Loading next track" label, until it is built; nothing is paid or lost while holding. Label text and timings are **proposed**.
  A track whose build fails is retried once; if it fails again, every run held for it ends as a normal finish at the last built track (rewards as earned), the error is logged, and no run ever moves onto an unbuilt track; Auto switches off after such a finish, so the player restarts by hand (owner 2026-11-29, full audit LC-05).

### 4.26 Track enemies (owner 2026-11-03; replaces the 2026-10-28 rival list)
- Every track's NPC is an enemy (a villain) from the anime of that track's biome, with a tweaked name (section 5). Cast
  and sources: `docs/NPC_RIVAL_SPEC.md`. Race rules and NPC speeds are unchanged.
- The player sees one enemy at a time: the one they are racing now.
- A large indicator (the enemy's name over a down arrow) sits above the enemy's head and follows it. It has no distance
  limit and draws over the world, so it stays visible wherever the enemy is. It is fixed to the enemy while the enemy's head
  is on screen. Pixel size is a placeholder.
- When the enemy's head is off screen or behind the camera, a pointer at the screen edge shows the enemy's name and an
  arrow aimed at it (owner 2026-11-04, replaces "not clamped"). Pointer size and edge margins are placeholders.
- Delivery (owner, same day): names and indicator land first on the placeholder rig; new enemy models follow in one pass.

### 4.28 Enemy showdown moment (owner 2026-11-04)
- When a track race starts, a short banner names the enemy: "VS", its name and its portrait, with the track's name. When the
  player wins that track, a short banner says the enemy is defeated, with the same portrait. Display only: the race does not
  pause and no input is blocked. Timing and layout are placeholders; both go through `Client/UiMotion` (4.20).

### 4.29 Defeated Enemies page (owner 2026-11-04)
- The Index has a Defeated Enemies page with one tile per track enemy, in track order. A beaten enemy (`BestTrack >= n`) shows
  its portrait, name and the player's best time on that track. An unbeaten one is locked and hides its portrait and name.
  No new saved data: it reads `BestTrack` and the race best times, published read-only as player attributes `RaceBest<track>`,
  which other players can read (owner, same day). No reward (rewards are a separate owner decision).

### 4.30 Bleech series (owner 2026-11-04)
- A seventh Series, Bleech (based on Bleach; id `soul`), adds 6 rollable characters: Orihima, Rukiya, Renjy, Ichigu, Ulquiorro,
  Aizon. Preset trio: Ichigu, Rukiya, Renjy. Ulquiorro is also Track 9's enemy and shares its model. Cast and rarity are the
  owner's; `Chance`, `SpeedMulti` and `Category` are placeholders inside the existing bands. Spec: `CHARACTER_GACHA_SPEC.md`.
- Art direction, marks and likeness follow section 5. Evidence per character: `docs/char_evidence/`.
- No plaza Legend for this Series (owner 2026-11-04, relayed by `animerun-b3`). The Legend pedestals were removed 2026-11-10 (4.24).

### 4.32 Villains are rollable (owner 2026-11-04)
- The track enemies are also rollable characters in their anime's Series, under section 5's rules and look, redesigned with the
  character design skill and reviewed by the owner before upload. New: Paine, Selle, Arlon, Akazo, Jogoh, Shigaraky, Mahitoh, Enelu.
  Freezo and Ulquiorro were already rollable. Rarity is the owner's: Epic Arlon, Jogoh; Legendary Paine, Shigaraky, Mahitoh; Mythic
  Selle, Akazo, Enelu. `Chance`, `SpeedMulti`, `Category` are placeholders inside the bands. Each shares its enemy's model.

### 4.31 Roll animation (owner 2026-11-04)
- Every roll clearly shows the character actually rolled: its own portrait or model, with the same framing and light from the cycle through the landing. Detail and placeholder timings: `docs/ROLL_ANIMATION_SPEC.md`.
- Characters cycle in one fixed centre spot and slow down, instead of sliding through a reel. A normal roll plays as a larger bare figure at top centre; an emphasized roll (rule: 4.40) plays large in the screen centre with gradient odds, an outlined name and a rarity crystal, and no visible card.
- Rolls show the character from the head to the upper torso, not the whole body (owner, same day), as its drawn portrait.
- Every character gets a drawn digital portrait as part of being added to the game, stored with its assets and used for its roll, Index and Enemies page, Backpack, starter card and the enemy showdown banner, with a head-only cut for the Team minibar, whose head still breaks out of the circle per 4.3 (owner, same day; CHARACTER_GACHA_SPEC Digital art portrait).
- Auto race is a toggle labelled "Auto"; the top-centre Auto Race button is gone (owner, same day). Its place and look are now in 4.40 (owner 2026-11-05), which replaces the top-right pill.
- The normal roll plays at the very top centre of the screen. Quests moves from the top-right row to an icon button directly above Shop (owner, same day).
- The animation fits the player's roll interval at every Roll Speed tier, so roll rate and upgrades do not change for non-emphasized Common to Epic. No new dependency; motion stays in `Client/UiMotion`.

### 4.33 UI feedback: impact, motion and sound (owner 2026-11-04)
- UI moments pair motion with sound and feel lively, with extra impact on big moments (roll landing, enemy defeated, Rebirth, claims, purchases). Detail and placeholder timings: `docs/UI_FEEDBACK_SPEC.md`.
- 5 short impact sounds live in a Folder `ServerStorage/ImpactSounds`, the one place to swap one. The server copies the folder to ReplicatedStorage at start, because clients cannot read ServerStorage. Up to 4 more free Creator Store sounds: reward chime, whoosh, coin, denied. Each id and its creator is logged in the UI sound ledger (section 5 audio rules hold).
- 4.20 still holds: motion goes through `Client/UiMotion`, display only, no animation hides a number or blocks input for more than ~0.2 s, disabled buttons do not move, panel numbers update at once. 4.28 and the roll spec's limits still hold. Reduced motion cuts the motion, not the sound; the SOUND toggle silences every cue.
- Audit fixes from the owner's UI improvement request, owner to review: panels close on outside click (Duel excluded), Upgrades has no EXIT and hides the HUD buttons while open, Quests has a claimable badge.

### 4.34 Universal run (owner 2026-11-04)
- Every character without a `RunStyle` uses one designed run, the deep speed lean, in place of the old upright swing: torso
  leaning forward, arms pumping low and opposite the legs, long leg swing, head tilted up so the eyes look ahead. Angles are
  **proposed** placeholders (`docs/WORLD_REDESIGN_SPEC.md` section 2). The blocky body stays unchanged: only part positions move.
- Standing is still upright. New characters get this run by having no `RunStyle`.
- It has the same client-side effect as `NinjaRun` (4.23): air streaks and foot dust while moving, free, display only, no gameplay
  effect. REDUCED EFFECTS removes the dust. NPCs get the pose, not the effect.

### 4.35 Gems (owner 2026-11-04)
- Gems are a currency that buys Sidekick summons (4.36). They come from exactly five sources: winning a track (the runner beats the
  NPC to the finish), daily and weekly tasks (`QuestConfig`), Robux gem packs, selling a Sidekick and defeating Fully Adapted Raga (4.37; 1,000 Gems, paid spawns included, owner 2026-11-06). Duels, exhaustion, a losing
  finish and daily login pay none.
- Gem packs are the only monetization on the Sidekick side (owner 2026-11-04). Because Gems can be bought, summons are paid random
  items under section 6. Rebirth keeps Gems. Amounts are in `docs/SIDEKICK_SPEC.md`, **placeholder**.

### 4.36 Sidekicks (owner 2026-11-04)
- A Sidekick is a small companion rolled from a gacha at the plaza's Sidekick summon altar (owner 2026-11-10; replaces the Sidekicks stall) for Gems. It is equipped per character, follows
  that character, deals its damage in boss events (4.37) and gives that character a speed or stamina gain while racing. Speed gain
  counts as an entry in the 4.13 speed multi, inside `MAX_CRUISE`.
- HUD entries (owner 2026-11-20): below rebirth 1 the Summon button, the Bosses button, the plaza SIDEKICKS sign and
  the Bag's Sidekicks and Relics tabs are hidden; from rebirth 1 they show (the summon page still shows its rebirth 2 lock).
- The vendor unlocks at rebirth 2. A tutorial then gives one free summon (4.21 style spotlight), so a player at rebirth 2 can join events. The free summon's Sidekick is never auto-sold (**proposed**), and the tutorial's last step points the player to equip it in the Bag, since only an equipped Sidekick unlocks events. The tutorial may show during a normal track run; it waits only for a duel, a boss event, a showdown and a short transition (owner 2026-11-05).
- First three Sidekicks, for testing: based on Pochita (Chainsaw Man), Igris and Kaisel (Solo Leveling). Tweaked names follow section 5,
  **proposed**: Pochito, Igriz, Kaizel. Each model is 30-40% of a character's size and made with the character design skill.
- Luck never affects summons (owner 2026-11-04). Luck, luck potions and every luck source apply only to the character auto-roll, which is
  fully separate from Sidekicks. Summons have no luck potions or shiny pass. VIP pays 10% fewer Gems per summon, decided by the server (owner 2026-11-05, relayed by the monetization session).
- The summon page (owner's reference, layout ideas only, no copied art; redesign owner 2026-11-05): the Gem balance, rotation timer, Mythic Pity and Legendary Pity at the top; a poster with the Mythic in the centre, the Legendaries and Rares beside it, and each one's rate under its name; the cost; Auto-Sell, Summon 1x and Summon 10x; and a More Gems column of gem bundles with calculated bonus badges. Commons and the Secret appear only in Details. Results play a summon reveal (`docs/SIDEKICK_SPEC.md`). Tapping the poster or its button labelled "Details" shows the odds (section 6). This gacha look is on this page only: moving it to any other HUD or panel needs the owner's approval.
- The Bag has its own Sidekicks category, holding 50 Sidekicks (owner 2026-11-04). Each summon is its own bag entry. A summon needs room for
  everything it would add, after auto-sell (orchestrator default).
- Selling a Sidekick pays a small Gem refund, always well under a summon's cost (owner 2026-11-04). The summon page has an auto-sell filter
  by rarity. An equipped Sidekick is never sold.
- Ground Sidekicks walk beside their character. Flying Sidekicks hover around the character's shoulder and have a flapping animation (owner 2026-11-04). Kaizel flies; Pochito and Igriz walk. Every future flying Sidekick follows this rule.
- Summon pool rotation (owner 2026-11-05): the pool rotates every 30 minutes, identical on all servers. Each rotation holds 1 Mythic, 2 Legendaries, 2 Rares and all Commons, plus 1 Secret, shown in Details as a black silhouette (owner 2026-11-05; its id reaches clients, and rolls stay on the server). A Sidekick's odds do not change with the rotation. Exact numbers: `docs/SIDEKICK_SPEC.md`. The rotation's Mythic is always the world's featured Mythic (`SidekickConfig.FeaturedMythics`: Igriz in World 1, Belleon in World 2), in every slot; Mythic pity pays it, and the other Mythics stay listed in the Index but are not summonable while this holds (SIDE-01, shipped behaviour) (owner 2026-11-30, approved as recommended).
- Summon pity (owner 2026-11-05): summon 300 without a Mythic gives the rotation's Mythic; summon 100 without a Legendary gives one of the rotation's Legendaries. A Mythic resets only the Mythic count; if both land on one summon the Mythic wins. Secrets have no pity and reset nothing. Counts carry across rotations and are saved per player. Details shows the updated odds when the next summon is guaranteed (section 6). While a pity tier is due, the summon page's rates show the same boosted odds the player rolls at, matching Details (owner 2026-11-30).
- Sidekick index (owner 2026-11-05): a Sidekicks page in the existing Index panel.
- Click menu (owner 2026-11-05): clicking a Sidekick or Relic, in the Bag or in the Index, opens a small menu with Equip and Sell. Equip opens a picker of the player's own characters; one item per character still holds, so choosing a character that already wears one replaces it, and the old item returns to the bag. Sell asks "Are you sure?" first. This replaces the Bag's character stepper and second-press sale.
- Art in UI (owner 2026-11-05): the summon page and its results show the Sidekicks' actual 3D models. Drawn portraits are used only in the Sidekick index, for Sidekick equip in the Bag and on the summon page's Featured Banner rows (owner 2026-11-22; the summon result and the Details rows keep the 3D models / no art). This is an exception to the UI's portrait art rule.
- Odds, cost, buffs, sell values: `docs/SIDEKICK_SPEC.md`, **placeholder**. Sidekicks cannot be traded.
- Summon altar (owner 2026-11-10): the Sidekicks stall becomes a summon altar in the plaza, built in-house with an original look (no copied art). The altar's top shows the current rotation's Mythic as its actual 3D model, turning slowly, and swaps when the pool rotates. Walking up opens the same summon page (its prompt replaces the stall's); results still play in the UI reveal, and Details still shows the odds before any summon (section 6). Size, height and effects are **proposed**: three stone tiers about 32 studs across with a glowing ring and a halo around the model. It stands in the middle of the summon wing (4.24 Two wings) (replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 5: a much wider court behind the spawn). Before rebirth 2 the altar shows a locked look with "Rebirth 2" (**proposed**) (locked look scrapped 2026-11-30 by 4.43 "Sakura Dojo Hub" item 5: the altar always shows its open look and its prompt denies a player below rebirth 2).
- Art rulings (owner 2026-11-04; override section 5's target look for these models): Pochito is polished and closer to its source, with smooth rounded surfaces rather than hard facets. Kaizel is a thin wyvern, not a bulky dragon, with neon blue parts. Igriz keeps its red version; Kaizel stays black and cyan. Models are still made in-house, with no ripped art.
- Boss Sidekicks (owner 2026-11-11): every boss drops a downsized Sidekick of itself from its own chest only (rule and odds in 4.37, 4.38). Rows `side_raga`, `side_mage`, `side_king` in `docs/SIDEKICK_SPEC.md`.

### 4.37 Boss events (owner 2026-11-04)
- Boss gate and guide (owner 2026-11-25; WORLD_REDESIGN_SPEC 4.2): a boss gate stands next to the plaza's Summon altar (replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 8: on the ahead-left terrace), closed
  while no boss event is active and open while one is; its prompt opens the same Bosses popup as the Bosses button and changes
  no boss rule, timing or reward. `jk_strongest` (Gojio) stands at it; a player who walks up presses E to start a conversation
  that gives information about the boss gate; text only, nothing granted. He does not talk to a player below rebirth 1 (owner
  2026-11-25). He is in the game in World 2 only, beside the gate there (owner 2026-11-26, "Approve 1-4", item 4: Gojio on at
  the World 2 boss gate); World 1 has neither the gate nor him (the gate replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 8: in both worlds, rebirth 2; Gojio stays World 2 only). The lines and popup layout B are approved (owner 2026-11-25); sizes and the prompt range stay **proposed**
  (`docs/BOSS_GUIDE_SPEC.md`; off in the game until the gate is turned on). The gate is on in World 2 (owner 2026-11-26, change log),
  off in World 1 (replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 8: on in both worlds; below rebirth 2 its prompt shows a locked message).
- Every 30 minutes (per server), an invite popup (Teleport or Decline) shows for 3 seconds; teleporting then stays open for 3 minutes from the Bosses button (and the Boss Gate; was "the World 2 gate", replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 8), as the 2026-11-05 change log says (BOSS-06) (owner 2026-11-30, approved as recommended). A player with no Sidekick is locked
  out. The event lasts 8 minutes in total (owner 2026-11-05), and Phase 2's start adds its 6 second scream plus 2 fresh minutes of fighting (owner 2026-11-06; the 6 s made explicit, BOSS-04, owner 2026-11-30, approved as recommended):
  - 0:00-1:00, preparation: arrivals stand on the track with a team HUD of 3 slots. Only characters with a Sidekick can be slotted, and the HUD says so. A player with 1 or 2 such characters has a team of 1 or 2. The HUD opens on the team from the player's last event, when it is still valid, and shows the team's average stamina as a number (owner 2026-11-05). Its X closes it only with at least 1 character chosen; otherwise red text, gone in a moment, says to select a character. After closing, the team runs on the track as display only, each with its Sidekick, and an Edit Team button above the minibar reopens the HUD until the spawn (owner 2026-11-05).
  - 1:00, Big Raga rises from under the track to full height in 1.5 seconds (owner 2026-11-05, replaces 2-3 seconds), with the HP bar filling alongside (owner 2026-11-05). No team edits from here. Everyone's characters jump, turn to face Big Raga and show red exclamation marks, then the whole team starts running in a line (**proposed** 2026-11-06, replaces all but the first vanishing in smoke): the fight starts 1.5 seconds after the rise, at 3 seconds (owner 2026-11-05). It runs to 8:00. Phase 1's defeat starts Phase 2 (below).
  - 1:00-3:00, late joining: players can still teleport in; their team is their last event's, or else chosen for them, with no edits, and they start at once (owner 2026-11-05). Teleporting closes at 3:00, or at Phase 1's defeat if that comes first (**proposed** 2026-11-06).
  - Everyone returns to the spawn at the end. A player can also leave the battle at any time with a leave option (owner 2026-11-05); a death or avatar reset in the arena counts as that leave (BOSS-03, shipped behaviour, owner 2026-11-30, approved as recommended); there is no other early exit. Exhaustion never removes a player: the team exhausted wait applies, then the team resumes.
  - A player in a duel can teleport in (owner 2026-11-05).
- When Big Raga spawns, and for each player who joins after that, a big red warning ("Big Raga has emerged, take him down!!!") flashes in and out, with no border and no background, on the screen of players in the event only (owner 2026-11-05). At the spawn, a bright red Roblox chat message ("BIG RAGA HAS SPAWNED, TAKE HIM DOWN FOR REWARDS") goes to everyone in the server (owner 2026-11-05).
- Any player with a Sidekick can pay 149 Robux to start the same event at once for their server, from the Bosses popup. It cannot be bought while an event is active.
- Bosses button (owner 2026-11-05): the button at the top left of the screen reads "Bosses" and holds no details. A press opens a popup. The popup shows one card per boss (owner 2026-11-11): the boss of a running event is highlighted, with a Go option; every other boss is dimmed, and with no event the next boss's card shows the time until the next event. Spawn boss and the event's details stay. Card layout and texts are **proposed** until the owner picks a draft (`docs/BOSS_EVENT_SPEC.md` "Bosses cards"). Only the tweaked name appears (section 5).
- Event roster (owner 2026-11-05): the event team and the main Team are separate. In an event the Team minibar shows the event team; the main Team is never changed and shows again afterward. A team bonus depends on the team alone, so in an event it comes from the event team (owner 2026-11-06).
- Gear in an event (S-03) (owner 2026-11-30, approved as recommended): once a player's event team is locked (the spawn at 1:00, or at once for a late joiner) until they leave the event, their Sidekick and Relic equips are refused, so every hit uses the gear worn when the team locked.
- The first boss is Big Raga, based on Mahoraga (Jujutsu Kaisen). It stands huge in the middle of a separate circular sky arena: clouds,
  heaven and Olympus style. Inspired by Pokemon GO raid battles, it scales with the arena: far larger than any Legend or pedestal figure.
  It cycles idle moves. Each attack (Raga's Slice) that hits a player costs every character in that player's line 15% of a full bar in Phase 1 and 30% in Phase 2 (owner 2026-11-06); each shout that hits a player lowers that player's damage, and each wheel turn that hits a player makes the boss take 10% less damage from that player, for 15 seconds in Phase 1 and 20 seconds in Phase 2 (owner 2026-11-06). All undodged hits stack (owner 2026-11-06). An undodged hit also makes the player Vulnerable: their next Slice costs 50% more stamina (owner 2026-11-06). These show as status effects under its HP bar, and they differ from player to player (owner 2026-11-05). A later boss may use an enclosed underground arena.
- Big Raga's sky arena, B "Last light" (owner 2026-11-30, approval page https://claude.ai/artifact/3JUuve3xGXFtDnnPMHsphK, "raga B, pylons, sunset profile yes, budget yes, rail 1.2 yes, CastShadow off yes"): the pass-3 Blender remodel B (`docs/ARENA_REDO_RAGA_DRAFT.md`, `tools/blender/arena/build_raga_arena_v4b.py`, renders `assets/arena_draft/redo_raga/RagaArenaV4B_*.jpg`) is the approved look and replaces the present primitive sky arena. It keeps the concept above (clouds, heaven and Olympus, white marble and gold, the boss huge on the dais, a cloud sea below), the ring, the dais, the boss's size, rise and camera, and Phase 2's tone (darkish, no red tint, owner 2026-11-06). Nothing crosses the lanes: beacon pylons on the terrace replace the arches over the lanes (owner 2026-11-30, "pylons"). His arena zone gets a sunset lighting profile in place of today's daylight one (owner 2026-11-30, "sunset profile yes"); values **proposed** in the spec. It ships as meshes, his per-boss late data (section 7 "Join size"), never loaded at join; budget (owner 2026-11-30, "budget yes", fixed): at most 100,000 mesh triangles, 200 placed mesh pieces, 580 cloud puffs and 12 real point lights, in place of today's part count; the merged cloud meshes have their own cap of 60,000 triangles outside that 100,000 budget (owner 2026-11-30, "everything asked is approved"). The outer rail is lowered from 5 to 1.2 studs so the outer lanes see their own team (owner 2026-11-30, "rail 1.2 yes"). Landmarks, pylons and far islands cast no shadow (`CastShadow` off) so no hard shape crosses the lanes (owner 2026-11-30, "CastShadow off yes"). Values: `docs/BOSS_EVENT_SPEC.md` "Arena".
- Second boss (owner 2026-11-11): The Elf Mage, based on Frieren (Frieren: Beyond Journey's End). Only the title "The Elf Mage" appears in game (section 5). Each 30-minute event picks one boss at random (owner 2026-11-11). Players teleport into an enclosed stone colosseum, a separate small arena with the same 7 lanes; she hovers in the middle, moving up and down, at 8 times a character's size (owner 2026-11-11, from the size renders; first ruled 4 times). Phase 1 has 3 moves; Phase 2 is not designed yet.
  - Her colosseum, C "Amber dusk with meadow" (owner 2026-11-30, approval page https://claude.ai/artifact/SpVv6hreJqLNKkUXWPcsDH, "mage C, budget yes, landmarks yes; glow dims with strike: yes; arena glow follows REDUCED EFFECTS: yes"): the pass-2 Blender remodel C (`docs/ARENA_REDO_MAGE_DRAFT.md` pass 2, `tools/blender/arena/build_mage_arena_v3c.py`, renders `assets/arena_draft/redo_mage/MageArenaV3C_*.jpg`) is the approved look: rendition A's light, stone and lanterns with B's flower beds and blooms on the stands and blossom on the tree; no crystals, no glowing inlays, no flowers inside the ring. It keeps the approved concept (enclosed round colosseum, ochre stone with an inlaid motif, 8 relief pillars, great doors, a broken dome she is lowered through), the 7 lanes, her size and hover, and the event camera. It ships as meshes, her per-boss late data (section 7 "Join size"), never loaded at join; budget (owner 2026-11-30, "budget yes", fixed): at most 90,000 mesh triangles, 220 placed mesh pieces and 12 lights, in place of the part cap of her primitive build. New pieces approved (owner 2026-11-30, "landmarks yes"): eight landmarks, one every 45 degrees (two statue alcoves with our own hooded figures, a breach with a tree outside, the great iron doors, three lancet windows, a violet tapestry of the motif, a seal door with a bronze disc and chains, a bronze star dial), the blind arcade in the recess band, the dwarf balustrade, votive lanterns and vines from the pale ring. The ornament in her banner and motif images (`Image_banner`, `Image_motif`: the pale onion-head ornament round an eye, from the owner's references of the show's fight room; no logo, kanji or text) is approved background art, not a show symbol under section 5 (owner 2026-11-30, "Use them as they are"). Under REDUCED EFFECTS (the `ReduceEffects` toggle) her arena's glow is off, and so are its real lights (owner 2026-11-30): the 8 torches and the pool spot (her key, rim and staff light are hers, not the arena's); they go off at once when the toggle goes on and come back when it goes off, live, with no rejoin; with REDUCED EFFECTS off they behave as before, dimming with her strike. During her strike dim the arena's unlit glow and its baked light pools dim with the room (owner 2026-11-30, "glow dims with strike: yes"). The arena's own glow follows REDUCED EFFECTS (owner 2026-11-30, "arena glow follows REDUCED EFFECTS: yes"). Values: `docs/BOSS_EVENT_SPEC.md` "The Elf Mage".
  - Purple lightning: lightning erupts at random spots around the whole room, striking constantly for 2 seconds (owner 2026-11-11). It is heavy visual spam that sparks the entire arena: every strike is 7 to 10 bolts at once, a strike every 0.15 seconds across the 2 seconds (owner 2026-11-11). A hit costs every character in the player's line 20% of a full bar, once per move. Dodged with one Dodge bar before the strikes.
  - Stone Golem miniboss (owner 2026-11-11, replaces the golem slam move): at the golem's place in her move cycle she raises a large stone golem beside her. It is a separate miniboss with its own HP bar of 1,000 per player in the arena (owner 2026-11-12, replaces flat 1,000), drawn smaller under her bar. While it stands she idles and takes no damage, and all player damage goes to the golem. It stays until its HP reaches 0, then crumbles and her cycle resumes. It has two attacks, a slam and a sideways sweep, in turn (time between attacks **proposed**). Each attack gives a 3 second rhythm dodge (owner 2026-11-12, slower; was 2 seconds): circles appear at random places on the screen, each with a ring closing onto it, clicked as the ring meets the circle. Clicking all of them on time dodges the attack; otherwise it costs 15% of a full bar and the player deals 20% less damage (duration **proposed**: Phase 1's status time). The rhythm game is easier than first built (owner 2026-11-11): 3 circles with wider timing and larger circles, then slower again (owner 2026-11-12): circles 0.9 seconds apart, each ring closing over 1.5 seconds (values in `docs/BOSS_EVENT_SPEC.md`).
  - Barrage: white and blue magic circles of different sizes open around her and fire beams at random across the arena, constantly for 2 seconds (owner 2026-11-11), with the same visual spam as the lightning: 7 to 10 beams per strike, a strike every 0.15 seconds, across the whole arena (owner 2026-11-11). A hit costs 30% of a full bar, once per move. Dodged with one Dodge bar before the beams fire.
  - Her Dodge bar carries digital art of her staff in place of the wheel.
  - Run speed cap (owner 2026-11-11): in her colosseum a team travels at its cruise, at most 100 studs/s (**proposed** value), so the room does not spin around her on the small ring. Only the travel speed is capped: the damage speed scale and the shown cruise stay the character's real cruise. Big Raga's arena has no cap.
  - Until the owner rules otherwise she follows Big Raga's rules (owner 2026-11-11, all **proposed**): HP per player, 8 minutes, late join, Vulnerable, Phase 1 Money. Her defeat pays her own chest with her 6 Relics (4.38, owner 2026-11-11). **Proposed**: the chest's name "Elf Mage's Treasure"; it holds the separate roll of her own Sidekick `side_mage` under the rule for every boss below (owner 2026-11-11; replaces "no Sidekick roll in it while her Sidekick does not exist"); she pays Raga's Treasure until her Relic art is approved and built. Warning text "The Elf Mage has awakened, take her down!!!"; chat text "THE ELF MAGE HAS AWAKENED, TAKE HER DOWN FOR REWARDS" (**proposed**). Her defeat does not start a Phase 2.
  - Upload (owner 2026-11-11): no license found for the source; the owner accepts the takedown risk, as for Saitamo (4.35).
- Third boss (owner 2026-11-11): The Golden King, based on Gilgamesh (Fate/stay night, Archer form). Only the title "The Golden King" appears in game (section 5); ids `boss_king` (model) and `side_king` (Sidekick) never carry the real name. He is one of the bosses the 30-minute event picks at random. Players teleport into the Elf Mage's colosseum shell re-dressed as a treasure vault (replaced 2026-11-12, see "The Golden King's own arena" below) (look approved by the owner 2026-11-11, vault pass 2, his reference look: grey-brown stone brick, round arches on short columns, iron-bracket wall torches, gold-on-brown banners with a gold diamond emblem, gold vault doors, open chests with coins and red and blue gems in the arch bays, a gold layer over the stands, urns, gold mounds inside the ring, and a round stepped stone dais with a gold heap at the centre where he stands; counts **proposed**: 22 bays, 12 torches, 10 banners, 6 mounds; the dressing adds about 535 parts to the 1,030-part colosseum shell against a cap of about 1,150, so the vault build drops the shell's motif, crack and rubble parts and may draw the arches as a wall texture, **proposed**), with the same 7 lanes and the same cap (100 studs/s, **proposed** value as hers). He stands on the gold heap of the central dais with his arms folded, at 8 times a character's size (**proposed**); he does not hover (replaced 2026-11-12: he hovers, see "The Golden King's own arena" below). Phase 1 has 3 moves; Phase 2 is not designed yet.
  - Gates of Babylon: golden ripple portals open in the air around him (12 to 20, **proposed**), then for 2 seconds weapons fire from them as straight projectiles across the whole arena and some portals fire gold beams: a volley every 0.15 seconds, 7 to 10 projectiles or beams per volley, over all lanes (the same visual spam as the Elf Mage's barrage; horizontal shots across the room, not rain). Dodged with one Dodge bar before the volleys. A hit costs every character in the player's line 20% of a full bar (**proposed**), once per move.
  - Enuma Elish: he draws Ea and raises it to the sky; a 3 second red charge (the sky tints red, wind particles, the blade's cylinders spin) is the Dodge bar window; then a 2 second red-black beam and cyclone sweeps the whole arena. A hit costs 40% of a full bar (**proposed**), once per move. Hit text "Enuma Elish tore through you".
  - Shield Gates: portals open and 5 to 7 (**proposed**) shields of different looks hover in a ring around him. No Dodge bar and no stamina cost. It puts a status on the boss, not on a player: `Fortified`, he takes 40% less damage from everyone until his next move starts, when the shields shatter. Every player in the event sees the notice "The Golden King has fortified his defenses" (red header style, **proposed**) and a chat line.
  - His Dodge bar carries digital art of his key (the Key of Babylon) in place of the wheel.
  - Until the owner rules otherwise he follows Big Raga's rules (owner 2026-11-11, all **proposed**): HP per player, 8 minutes, late join, Vulnerable on Gates of Babylon and Enuma Elish, Phase 1 Money, no miniboss, uniform random pick. His defeat pays his own chest, "Golden King's Treasure" (name **proposed**), with his 6 Relics and the separate roll of his Sidekick `side_king` (4.38). Warning text "The Golden King has arrived, take him down!!!"; chat text "THE GOLDEN KING HAS ARRIVED, TAKE HIM DOWN FOR REWARDS" (**proposed**). His defeat does not start a Phase 2.
  - Key frames: every move gets 3 to 5 labelled slice frames, approved by the owner before in-betweens (this section's last rule, count made explicit). Models and arena renders are shown as screenshots on one review page and approved before any key frame is drawn (owner 2026-11-11). Owner exception for this boss only (owner 2026-11-11, "finish end to end"): his key frames and both Sidekick attacks are pre-approved; the 3 to 5 slices per move are still rendered and shown, but in-betweens may start without a second approval. The general key-frame gate is unchanged. (2026-11-12: 10 per move under "Animation rework" below; his old pre-approval does not cover the new keys.)
  - Approved (owner 2026-11-11, review page): models `boss_king` (2,872 tris; Ea rebuilt as a massive three-drum pillar, blade 1.33 x his height, drums 0.65 x his torso width, spinnable drums, red glow grooves; angular armor plates; the owner's notes "Ea should be massive" and "increase the angles of his armor" applied), `side_king` (2,422 tris), `side_mage` (3,148 tris); vault pass 2; digital art (key Dodge icon, `Fortified` status icon, portraits and heads, 5 Relics and the chest, Bosses card); the key frames of every move and of both Sidekick attacks (`side_king`, `side_mage`) and the UI art sheet approved as shown on the page (owner 2026-11-11, relayed).
  - Upload (owner 2026-11-11): no license found for the source; the owner accepts the takedown risk, as for Saitamo (4.35) and The Elf Mage; upload allowed for the `boss_king`, `side_king` and `side_mage` models and all the Golden King art.
- Dodge bar (owner 2026-11-05): 1 to 2 seconds before each attack, shout and wheel turn, a big bar shows at the bottom of the screen, above the roster minibar, with digital art of the boss's wheel attached to its left end and on top of it. The bar pops up and disappears with a 0.3 second animation (owner 2026-11-06). A vertical slider moves fast from left to right; a white, yellow and gold spot sits at a random place on the bar, clear of the start. White subtitles flash lightly above the bar and say how to play. The player presses Space when the slider is on the spot.
  - Dodged: the bar pops, "Nice Dodge!" pops out at the player in animated gold text with a star particle effect, the runner really moves left or right into the next lane with a side dash animation, and the move does not affect the player (owner 2026-11-06, replaces white text). The dash's 3 key frames are approved by the owner before in-betweens.
  - Otherwise the player is hit: a red header flashing at the player replaces the bar (owner 2026-11-06), "You were hit by Raga's Slice", "Raga yelled, you are intimidated" or "Raga has adapted to you", and the move's effect applies.
- Teams auto-run around the ring with real cruise and stamina, in lanes for up to 7 players, seeing each other's characters and Sidekicks.
  In the event, runners' Market auras and trails draw a little lighter than on the tracks: fewer aura particles and fainter trails (owner 2026-11-09). (Toned down further 2026-11-12; the amounts are now set by "Animation rework" in the spec.)
  The full team runs in a line instead of chaining, and every character in it drains at once (owner 2026-11-06). A character out of stamina vanishes with a smoke animation and is not revived until the team timer ends. When the whole team is gone, the team exhausted timer of 8.5 seconds starts, then the full team respawns and continues (owner 2026-11-06). During the wait the whole minibar is greyed out and its stamina bars refill from bottom to top, reaching full at the wait's end (owner 2026-11-05). During the wait the camera hovers above and behind the player's runner, looking over the track at the boss (owner 2026-11-05), zoomed in a lot (owner 2026-11-06), the screen dims slightly, and a centred countdown with a loading sign says the team is exhausted, completing at the wait's end (owner 2026-11-05). This overrides 4.3's run end inside the arena.
- Characters act individually (owner 2026-11-06, replaces one team damage): each character in the line fires its own projectile, its Sidekick's themed attack (flame breath, slash, and so on), at the boss on its own timer, for its own damage, and shows its own damage number, coloured by the character's rarity. A gentle speed scale from its own cruise adds at most +100% (owner 2026-11-05). The HUD shows the team's total. The server decides every hit and its damage; clients only draw it.
- Boss HP grows with the players in the arena until teleporting closes, then locks (owner 2026-11-05). A timer for the time left in the event shows at the top left above the HP bar (owner 2026-11-05).
- Damage numbers pop out animated, coloured by the character's rarity (owner 2026-11-06, replaces red and yellow).
- The arena's clouds fill with small white floating particles (owner 2026-11-06).
- The player's FOV is locked for the whole event, at the wide view of the owner's 2026-11-06 screenshot (owner 2026-11-06).
- Big Raga never shows a duplicate of itself when it attacks (owner 2026-11-06).
- Auto-roll pauses only for players in the event (owner 2026-11-05) and returns to the player's own state afterward. A big boss HP bar replaces the top middle of the
  screen, popping in on spawn and filling left to right.
- Runners' auras and trails are toned down during boss events so the boss's effects lead (owner 2026-11-12; replaces "more visible in the event", owner 2026-11-06, and goes further than "a little lighter", owner 2026-11-09). Amounts: `docs/BOSS_EVENT_SPEC.md` "Animation rework", **proposed**.
- Phase 2 (owner 2026-11-06): when Big Raga first reaches 0 HP, Phase 1's rewards are processed at once. It then does a bigger scream for 6 seconds straight (owner 2026-11-06, replaces 3 seconds), visibly growing 25% larger progressively as it screams, in a cutscene with the camera zoomed in on it and the screen dimmed, and stays that size for the phase (owner 2026-11-06). For the rest of the phase the atmosphere is darkish, with no red tint (owner 2026-11-06, replaces blood red), and the "Fully Adapted Raga" title is bold red (owner 2026-11-06). A fully exhausted team skips exhaustion, watches the cutscene and revives when it ends, whatever its timer read (owner 2026-11-06); its HP bar fully revives at Phase 1's maximum plus 50,000, and its title becomes "Fully Adapted Raga". As the phase starts its wheel spins visibly very fast, then stops very abruptly, the stop emphasized to the player (owner 2026-11-06); it then spins for the rest of the phase, 2 fresh minutes are added to the event's timer after the 6 s scream (BOSS-04, owner 2026-11-30, approved as recommended), and the Dodge bar sweeps faster on every move. When the bar has filled back up, the new drop rates spill into the drop list one by one, from top to bottom.
- Only a defeat pays, and only a player with at least 5% of that phase's HP in damage (owner 2026-11-06, of each phase's own HP **proposed**). Phase 1's defeat pays a Raga's Treasure chest (Phase 1 rates) and 100,000 Money. Phase 2's defeat pays an Adapted Raga's Treasure chest (higher rates, 4.38) and 1,000 Gems. A timeout in Phase 1 pays nothing; a timeout in Phase 2 leaves Phase 1's rewards only. A player who leaves after Phase 1's defeat keeps Phase 1's rewards and gets no Phase 2 rewards.
- Rewards popup (owner 2026-11-06): when the event ends with a defeat, players return to the spawn and a popup headed "Raga Defeated!" gives their total damage and a small section showing their rewards.
- Every boss's chest holds 1 random Relic at its rates and a separate roll of that boss's own Sidekick (owner 2026-11-11, a rule for all bosses; replaces "The Elf Mage's chest holds no Sidekick chance"): 0.001% in a Phase 1 chest (Raga's Treasure, owner 2026-11-05; Elf Mage's Treasure; Golden King's Treasure) and 0.01% in an Adapted chest (Adapted Raga's Treasure, owner 2026-11-06). The Sidekick is a downsized version of its boss with its own drawn portrait: `side_raga`, `side_mage`, `side_king`. It is never in the Gem summon pool, and its odds are shown with the Relic odds. This drop may overflow the Sidekick bag, for example 51/50 (owner 2026-11-05); nothing else may.
- Detail, sizes and timings not stated here: `docs/BOSS_EVENT_SPEC.md`, **placeholder**.
- Every boss move, and every Sidekick attack, is reviewed by the owner as key frames before in-betweens are made. Every boss move gets 10 labelled key frames, a move's strike window counted inside its 10 (owner 2026-11-12, for all future bosses too).
- The approved Blender key-frame renders are the final look (owner 2026-11-12, for the Elf Mage and the Golden King and everything going forward): every in-game boss move and attack effect is captured at the same move times and a similar camera as its approved slices, compared side by side (lighting, colour, size, count, placement, timing), and reworked until it matches before it is shown for approval; the owner is shown the pairs.
- The Golden King's own arena (owner 2026-11-12; replaces the treasure vault and "he does not hover" above): the vault re-dress of the Elf Mage's colosseum is retired and he gets an arena built from scratch, so the three bosses have three separate arena assets (Big Raga's sky arena, the Elf Mage's colosseum, the Golden King's arena). Look, from the owner's concept image of 2026-11-12 (`../AnimeRun-orch/art-backup/anime_refs/boss_king/arena_concept_2026-11-12.png`, look-only): an open-air sandstone stadium under a sunset sky with sun rays, tiered stands, a top arcade of round arches, a great blue and gold glazed gate flanked by two winged lion statues with crowned human heads, red banners with a gold winged emblem (our own drawing), blue and gold bands on columns and on the paved floor, broken arches and columns with gold heaps, chests, crowns, goblets, shields and gems, and a stepped treasure mound of stone blocks and gold in the centre. The stadium may be larger than the colosseum (ring and wall sizes **proposed** in the spec); his size stays 8 times a character's. So that he stays easy to see in the larger room he hovers above the treasure mound with a slow bob (heights **proposed**), and his effects are made stronger. The 7 lanes and the lane speed cap stay (**proposed**; `docs/OWNER_QUESTIONS.md` 2026-11-12 item 12). The owner approves the arena from draft renders before it is built in game (approved 2026-11-29: A3, next line).
- The Golden King's arena, A3 "Golden hour" (owner 2026-11-29, approval page https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss, "arena A3; ... budgets yes"): the pass-3 Blender remodel A3 (`docs/ARENA_REDO_DRAFT.md` pass 3, `tools/blender/arena/build_king_arena_v4a3.py`, renders `assets/arena_draft/redo/KingArenaV4A3_*.jpg`) is the approved look and replaces the 2026-11-12 draft as the arena to build. It keeps the concept list above, the 7 lanes, his size and hover, and the locked event camera. It ships as meshes, the Golden King's per-boss late data (section 7 "Join size"), never loaded at join (owner 2026-11-29). Budget (owner 2026-11-29, fixed): at most 160,000 mesh triangles and 300 placed mesh pieces for his arena; this replaces the 1,250-part cap for his arena only; flames, lamp glows, glints and other effect stand-ins are particles and lights in game and counted apart. Approved new pieces inside the concept (owner 2026-11-29): a seated crowd on the stands as static cards (no animation, no faces), eight landmark towers taller than the wall (a royal tower pair, a side tower over each champions' door, four stepped corner towers), the empty royal box with its stepped crest and red canopy, and low-contrast inlays on the lane band (the start band and lane medallions at 30% of their drawn colour, matt). A gold halo behind him has an idle state and a faded state for his portal and beam moves (sizes and strengths **proposed** in the spec); it is a boss effect, so it follows REDUCED EFFECTS and Reduced Motion (off under either, as every boss effect, next line) (owner 2026-11-29). Values: `docs/BOSS_EVENT_SPEC.md` "The Golden King's arena".
- Boss effects have no reduced version (owner 2026-11-12: "everything, there is an option for no vfx to completely wipe it away"; replaces every "REDUCED EFFECTS keeps / drops ..." rule for boss effects in 4.37 and BOSS_EVENT_SPEC): with effects on, every boss effect shows in full for everyone; the in-game Effects setting (the `ReduceEffects` toggle) and Roblox Reduced Motion turn boss visual effects off completely (no particles, beams, circles, trails, flashes, light pulses or camera shake; this also keeps photosensitive players safe). Gameplay telegraphs stay in both modes: strike marks, the Dodge bar, the rhythm circles, the HP bars and status icons. The full-flash cap of 3 per second stays.
- Zoltraak pre-approved (owner 2026-11-12: "preapprove Zoltraak and continue on the Golden King's moveset while I'm gone"): the re-rendered barrage sheet (circles on a sphere, f2ff7af) and the game matched to it are approved without a further gate; the Blender-vs-game pairs are still made and shown.
- Zoltraak circles around her (owner 2026-11-12, after the sheets: "does not need magic circles to be at her wand; can spawn all around her like a sphere, spawning in one by one quickly"; replaces the cluster in front of the staff): the barrage's magic circles open one by one, quickly, on a sphere all around her, each facing outward, all open before the beams fire at 2.0 s; each beam leaves a circle and flies outward to its strike spot. Values **proposed** in the spec; the Blender barrage sheet is re-rendered to match and stays the target.
- Elf Mage target sheets (owner 2026-11-12, review page: "approved all"): the re-rendered Blender `lightning` and `barrage` sheets (commit 3531c2e) are the target; the barrage circle cluster is pulled in to about 1 to 1.5 staff lengths in front of the staff so it stays between her and the lanes (the orchestrator's recommendation, taken with "approved all"); the white-out hiding the circles at the 2.0 s flash is fine. One change before the lightning is final: much more dark purple haze in the lightning, a dark purple storm with big strikes, as in the owner's lightning clip (`docs/char_evidence/boss_mage.md` clip 2: thick white-violet lightning filling the frame, the caster a dark braced silhouette).
- Elf Mage lighting for the strikes (owner 2026-11-12, before approving, with two reference images `../AnimeRun-orch/art-backup/anime_refs/boss_mage/lightning_dim_ref_{1,2}_2026-11-12.png`, look-only): during her lightning and barrage the room dims hard, to a dark blue-violet night, so the effects pop; the lightning reads as white-hot branching bolts with a deeper, darker violet glow (not pink or magenta), lighting the floor where they land; the in-game look must match the key-frame drafts. Values **proposed** in the spec.
- Beams follow their source (owner 2026-11-12: "beams from Zoltraak barrage, Babylon gates and Ea should follow visually the way the portals and sword are pointing"): every beam or shot leaves along the axis of what fires it: a Zoltraak beam along its circle's facing, a Gates weapon along its portal's facing, the Enuma Elish beam along Ea's blade axis, so they always look parallel to their source; the logged strike spots are drawing only and no longer bend a beam away from its source. The Enuma Elish beam is much wider and bigger with a bigger impact and a red-and-black energy-blast look, as in the owner's Ea clip (`docs/char_evidence/boss_king.md` clip 2). Values **proposed** in the spec; the Blender sheets are updated to match and stay the target.
- Golden King effects stronger (owner 2026-11-12, after playing: "yes I want that for Gilgamesh too ... the projectiles and weapons spawn before the portals: have portals spawn first before swords appear and projectiles"): the Gates of Babylon order is portal first, then weapon, then shot: each portal is fully open before its weapon tip shows, and no weapon or projectile appears without an open portal behind it (none from his chest); his hits get the same stronger treatment as the Elf Mage's (big gold impact bursts, sparks and dust where weapons land, thicker gold streaks; a brighter Enuma Elish beam with a red-black cyclone and a strong hit). Values **proposed** in the spec.
- Elf Mage effects stronger (owner 2026-11-12, after playing: "not much visible difference of the individual purple lightning strikes ... impact of purple lightning and Zoltraak barrage is lackluster"): every lightning strike hits hard with lots of white and purple (a bright white core, purple glow, a white flash and purple shock at each hit spot); the Zoltraak barrage adds white and black (white-hot beams with dark edges and black smoke), and its magic circles are much more numerous and much bigger, still opening one by one before the beams fire at 2.0 s. Reference: the owner's mage clips (`docs/char_evidence/boss_mage.md` "Owner reference clips"). Values **proposed** in the spec.
- Rework approvals (owner 2026-11-12, on the review page https://claude.ai/artifact/5ZJxJCKo8XGcDMzXdqbJ7Z: "everything looks good"): approved the jointed Golden King model, his 10 Enuma Elish key frames, the swirling Ea wind (4 ribbons, one turn per 0.8 s early, 6 ribbons, one turn per 0.35 s late), the arena draft (sky, mound, statues, stands as textured wedges) and its proposed lane camera (eye 19.5, pitch 13, FOV 60; replaced after playing, see "Golden King camera" below). The FOV is an exception for the Golden King's arena only: the FOV is still locked for the whole event, at his own value there (80 after the 2026-11-12 change) and 100 in the other arenas. Laps stay longer at the same lane cap. The Gates of Babylon portal is design C, the sun wheel (a three-arm ripple spiral, a notched rim, slanted rays). A move's 2 s strike window counts inside that move's 10 key frames.
- Golden King camera (owner 2026-11-12, after playing): at FOV 60 the runners left the frame; the camera becomes a middle ground: FOV about 80 (still locked for the whole event, in his arena only), eye and pitch lowered so the player's runners and the king are both fully in frame on every lane (values **proposed** in the spec, tuned in Studio). Replaces FOV 60, eye 19.5, pitch 13.
- Rework approvals, morning (owner 2026-11-12, morning, on the review page: "approved all but one"): approved the Elf Mage's jointed model and her and the Stone Golem's 10-key sets (idle, watch, lightning, barrage, golem, golem_idle, golem_slam with its re-posed 3.0 s key, golem_sweep, golem_fall), the Golden King's idle, gates, shields and fortified_idle keys, the uploads of the jointed king and mage meshes and of portal C, the mage at 4,148 triangles, the Enuma Elish beam turning with his hips, the hover as built and the arena as built in game. The one change: the Zoltraak barrage's magic circles spawn one by one, slower, and all of them are open before the beams begin firing at 2.0 s; the circles are a bit bigger (values **proposed** in the spec).
- Animation rework (owner 2026-11-12): the Elf Mage, the Stone Golem and the Golden King get every move re-animated, because the owner finds the moves stiff, weak on impact and plain in VFX and wants the feel of popular Roblox anime games. The Elf Mage and the Golden King get new models with elbows and knees (split upper and lower limbs, as Big Raga has); the block body is not slimmed or tapered (section 5). Every move is re-keyed with 10 labelled key frames (owner 2026-11-12; replaces 3 to 5 for these moves) and goes through the key-frame gate above again, one move at a time, before any in-between is filled; the Golden King's 2026-11-11 pre-approval covered his old keys only. Because it is a boss fight the effects are stronger (owner 2026-11-12): on every boss hit the whole arena flashes or shakes, not only the spot that is struck. How that is built is **proposed** in the spec: an impact layer on each hit (camera kick, an arena-wide flash, a trail on the staff and on Ea), and each move's effects starting from the boss's pose (staff tip, pointing arm, Ea's tip and turn) instead of a fixed point. The event's FOV lock above is not changed: no field-of-view effect. Move lengths, hit times, Dodge and rhythm windows, strike counts, costs and cycles do not change. Every new effect obeys REDUCED EFFECTS. The first move built end to end is one pilot move, shown to the owner live before the others (**proposed**: Enuma Elish). Big Raga is not part of this rework. Detail: `docs/BOSS_EVENT_SPEC.md` "Animation rework", **proposed** values.
- Boss effects after playing (owner 2026-11-13, after playing the look-match build; approval page https://claude.ai/artifact/6LT1q5EMEAPvXo63p3QQP7; replaces the short flying Zoltraak rays, the arch-only Gates portal placement of "Golden King game matched to his sheets" and the hip-only Enuma sweep that owner question 19 accepted): (1) Zoltraak barrage beams are lasers, not projectiles: each beam runs the full length from its circle to where its facing meets the floor or wall, white-hot and not pure white, with a near-black edge and dark speckled mist round the outside of the beam (owner reference frame: a white beam with black mist round it), for more impact. (2) Gates of Babylon portals stand all round him as well, a 360 degree wall that fires over the whole arena; the arch behind him and the portal look stay as they are. (3) Enuma Elish points and sweeps the whole track once all the way round, 360 degrees, with the beam landing on the track all round; the approved key frames stay and his whole body turns on top of them. Values **proposed** in the spec. Visual only: costs, hit times and windows do not change. Owner additions 2026-11-13, approving the page: (4) each Zoltraak laser's impact leaves a small low mound of smoke on the ground (not big). (5) The Gates wall reads the same all round: the arch stays and the ring round him is made as dense as the arch (owner pick "Arch + denser ring"). (6) The Enuma Elish beam is enlarged even more and gets an energy-beam look on top of what is built, as in the owner's reference frame (a yellow-white hot core that fills the beam, billowing orange fire inside it, glowing red edges with thin bright red rim lines, rubble and dust thrown up where it meets the ground). Owner 2026-11-13, later, on the first Studio captures ("big fixes, not approved"; replaces (2) and (5)): the Gates of Babylon portals are not placed at random: they stand in an ordered dome round him, placed outward from him on the dome's surface, many sizes, and the dome does not cover its top (open sky over him), as in the owner's reference frame `../AnimeRun-orch/art-backup/anime_refs/boss_king/gates_dome_ref_2026-11-13.png` (look-only). The Enuma Elish beam stays exactly parallel to the direction Ea's blade points, every frame (no clamp or tilt that bends it away from the blade); the 360 degree sweep stays. The energy look does not copy the reference exactly: it keeps hard hints of black and red (the red-black cyclone and dark strands stay strong) with the hot core and fire inside. The Zoltraak, Gates and Enuma sheets are re-rendered in Blender first and the owner approves the renders before the game is changed to match (answers owner question 21). Zoltraak approved (owner 2026-11-13, on the review page https://claude.ai/artifact/6LT1q5EMEAPvXo63p3QQP7: "zoltrack approved"): the re-rendered Blender barrage sheet (full-length lasers, soft speckled black haze, small impact smoke mounds; branch orch/boss-vfx-360/b1-mage 5b7e13f) is the target the game is matched to. Gates approved and the rest pre-approved (owner 2026-11-13, on the review page: "gates approved, go ahead and pre approve everything from here on. end to end implementation and merge"): the Blender Gates dome sheet (50 portals in 4 fixed tiers, 8 deg x 16 at 28 studs, 22 x 14 at 22, 38 x 12 at 18, 55 x 8 at 14, open top, facing outward and down onto the lanes) is the target; the Enuma Elish sheet, the game work matched to the three sheets, the tests, the merge into main and the play build are pre-approved without a further gate. Enuma approved (owner 2026-11-13, review page: "enuma fully approved"): the Blender Enuma sheet (beam along Ea, Ea held down in keys 7 to 9, 370 degree sweep, energy beam with hard black and red) is the target. Dome size (owner 2026-11-13, after seeing the overlapped dome sheet: "bigger dome, no overlap"): the dome is made bigger so no portal overlaps another; tiers, counts and sizes stay (radius **proposed** in the spec). Gates in game approved (owner 2026-11-13, on the Studio captures at radius 85: "approved"): the dome at 85 studs is the look. Gates firing order (owner 2026-11-13, after the frame-by-frame captures): once all the portals are fully open, any portal may fire, in random order, no set sequence (still portal, then weapon, then shot; the same order on every client).

### 4.38 Relics (owner 2026-11-04)
- A Relic is a boss drop equipped on a character, one per character. Stats: damage, attack speed, luck, money gain, speed gain, stamina gain.
- A Relic can be sold for Money by rarity, never for Gems (owner 2026-11-05; prices **proposed** in `docs/RELIC_SPEC.md`). An equipped Relic is not sold. The Index has a Relics page, and Relics use the click menu in 4.36 (owner 2026-11-05).
- Each boss drops 6 Relics, one per rarity: Common, Rare, Epic, Legendary, Mythic, Secret. Each Relic ties to its boss's anime. Common has 1 stat,
  Rare has 1 higher stat, Epic 2, Legendary 3, Mythic 4, Secret all. Future bosses bring their own 6, with a different stat priority. The Elf Mage brings her own 6 (owner 2026-11-11): items of an adventuring party, such as an elf staff, a hero's bracelet and a dwarf's helmet, prioritising attack speed and luck (**proposed**). Names, bonuses and odds are **proposed** in `docs/RELIC_SPEC.md` and wait for the owner's approval of the art. The Golden King brings his own 6 (owner 2026-11-11): treasures of his vault, such as a gold coin, a royal goblet and a golden armor, prioritising damage and money gain (**proposed**); his Mythic is the Key of Babylon, drawn with his Dodge bar's key art, like Raga's Wheel. Names, bonuses and odds **proposed** in `docs/RELIC_SPEC.md`.
- The Secret is one universal Relic shared by every boss.
- Big Raga prioritises stamina and damage on its Epic to Mythic Relics, with lower everything else. Named Relics follow section 5: **proposed** in
  `docs/RELIC_SPEC.md`, with bonuses and odds **placeholder**. Relics cannot be traded.
- Big Raga's Epic is Raga's Wheel, replacing the Sealing Cube, drawn with the Dodge bar's wheel art (owner 2026-11-05).
- Every Relic has in-house digital art, no 3D model (owner 2026-11-06).
- Chests (owner 2026-11-06): Raga's Treasure and Adapted Raga's Treasure are drawn art only and sit in the Relics inventory for now. Opening one rolls its contents and shows them with the 1x summon animation; the chest image does not shake. Phase 2's table raises every rarity above Common, with World Core at 0.5% (`docs/RELIC_SPEC.md`). Both tables show as percentages summing to exactly 100% (section 6). The Elf Mage's chest (owner 2026-11-11, name **proposed**: Elf Mage's Treasure) follows the same rules, with its own table shown the same way. The Golden King's chest (owner 2026-11-11, name **proposed**: Golden King's Treasure) follows the same rules. Every chest also rolls its own boss's Sidekick separately (4.37, owner 2026-11-11), shown as its own odds row.
### 4.39 Gamepasses (owner 2026-11-04)
- Passes are permanent and account-bound; nothing here is random. Prices are placeholders except Saitamo's. Effects, numbers and code paths: `docs/MONETIZATION_SPEC.md`.
- VIP: a VIP title (hidden while the player runs, owner 2026-11-09), +10% Money, +10% Luck. -10% Sidekick summon cost (owner confirmed 2026-11-05, replacing "no VIP discount"), built with the summons (`SidekickService.CostFor`).
- 2x Auto-Roll: halves the roll interval, so the 2 s floor of Roll Speed tiers (`MIN_ROLL_INTERVAL`) becomes 1 s for its owners.
- Extra Roll I and II: +1 roll each per roll tick (3 in total).
- 2x Money: doubles race payouts.
- Lucky and ULTRA Lucky: +1 and +2 Luck, added to the additive Luck part (+3 with both, **proposed**).
- Dojo Master: removed 2026-11-11 with the Dojos (4.43), off sale; it had replaced the Gold, Diamond and Void Workshop passes, also gone.
- Deep Stamina: +25% stamina, added to the additive stamina part (4.6).
- + Inventory: +100 bag spaces (4.36).
- Saitamo (999 Robux): an exclusive runner, only from this pass, never rolled, based on a real character under section 5. No license exists. The owner knows it is a close likeness sold directly through its own pass and advertised at the spawn, and accepts the takedown risk, which can remove the whole game (owner 2026-11-05). Base cruise 350, Balanced, Mythic look (**proposed**), stamina 6 s (**proposed**; owner 2026-11-20, was the Mythic 27 s: it wins Tracks 1-2 at once and later tracks need progress), no Series, not in the Index (**proposed**).
- Server Luck stays unsold until it is built. Auto Restart and Bank Insurance were offered and declined.

### 4.40 HUD entries and rarer big roll popup (owner 2026-11-05)
- Stats has no HUD tile. It is a category of the Rebirth panel: the header has REBIRTH and STATS tabs. The Rebirth tile opens on REBIRTH. The free stat point badge shows on the Rebirth tile and on the STATS tab.
- Items (Backpack) takes the Stats tile in the left grid: Index, Items, Rebirth.
- A new Auto button takes the bottom slot Items left, beside Upgrade. Its icon is the owner's green play triangle inside two circling arrows, label "Auto". The top-right row is Daily, Market, Settings.
- Auto state (owner 2026-11-05, replaces the grey icon and pulsing ring): the icon is green in both states; while auto race is on, its arrows spin around the still triangle. No spin during the 1 s press lock. It only asks: the server decides (`Remotes.SetAutoRace`).
- A roll gets the big popup (emphasized view and server announcement, `GachaConfig.IsEmphasized`) only when the character is undiscovered and at least 100 times rarer (`EMPHASIS_MULTI`) than the player's 3rd-rarest discovered character (`EMPHASIS_RANK`). With fewer than 3 discovered, the bar is 100 times the starter, which counts as 1 in 1: 1 in 100. The first 3 discoveries no longer pop up automatically. This replaces the earlier rule of "rarer than the 5th-rarest; any new character below 5 discovered".
- Icon style (owner 2026-11-10, third pick of the day; replaces the Gold badge): "Tab tilt", rendition 4 of https://claude.ai/artifact/5QMx5w44ZWhRhMXkNxqJty: each HUD icon is today's object standing on a slanted cyan art tab, the same shape as the Index's tabs and header strip, keeping each object's colour. No tile frame and no badge. Covers Index, Items, Rebirth, Quests, Shop, Auto, Upgrade, Daily, Market, Settings, Stats, Gem and Boss (the Boss icon is the purple horned mask). The label sits under the icon (white, dark outline).
- Turbo bar and Team minibar (owner 2026-11-10, replaces the gold Turbo and minibar look of the same day; owner 2026-11-22: the Turbo bar takes the 4.46 HUD option A look, a wooden frame with a vermilion fill, size, position and behaviour unchanged; the minibar keeps its circles and arc and only takes the lacquer and gold look; owner 2026-11-23: HUD option A is reverted, both keep the look below; owner 2026-11-24: both go back to their look from before option A, the generated Turbo bar and the dark team circles, 4.46 "HUD look"): both keep their look from before that change, except the minibar stamina arc, which stays a smooth curved band with both ends cut on a slant, a curved parallelogram (owner 2026-11-10; slant about 30 degrees off the radial, **proposed**). Sizes, positions and behaviour unchanged.
- HUD layout (owner 2026-11-10, "split L/R"; replaces the gold frame tiles and the L2 block of the same day): one column on the left edge holds Index, Items and Rebirth, top to bottom; one column on the right edge holds Quests, Shop and Market. Daily and Settings stay as the top-right pills, Auto and Upgrade stay as the bottom pair beside the LEVEL / TURBO LUCK bars, all with the Tab tilt icons. The red count badge stays at the icon's top-left. Panels (4.42) centre between the two columns, 8 px clear of each. Phones shrink both columns (4.27). Keybind letters stay (owner 2026-11-10): each column button shows its key letter at its top-right (white heavy text, dark outline), and on keyboard that key opens the panel, the same as a click, only while the button could be clicked: Index X, Items B, Rebirth R, Quests Q, Shop P, Market M (not S and I: S walks backward, I zooms). Letters show only when a keyboard is in use. No NEW tag. Sizes and gaps are **proposed**. Owner approved the Tab tilt icons and this layout from Studio screenshots 2026-11-10 (https://claude.ai/artifact/R2rirais8VST2kr1PcKjwG). During a boss event (the local player in the event) both columns hide; the Daily and Settings pills, Auto and Upgrade and the event UI stay (owner 2026-11-10).
- Market pill and Bosses button (owner 2026-11-10, after approving split L/R): Market leaves the right column and becomes a top-right pill styled exactly like the Daily pill (small icon and text, no Tab tilt icon), so the top-right row is Daily, Market, Settings; the right column holds Quests and Shop. Its key letter M stays. The Bosses button (top-left) takes the proposed Boss icon (the Tab tilt purple horned mask, `HudIcons.Boss`) in the same Tab tilt style as the column buttons, with its label under it; its behaviour is unchanged. Sizes **proposed**. Owner approved from Studio screenshots 2026-11-10 (https://claude.ai/artifact/BXmkHjXQaPcXy4xod9fPKD). The Bosses button uses the column buttons' exact cell, icon and label sizes, phone scale included (owner 2026-11-11). At that size it no longer fits in Roblox's top bar, so it sits just below the top bar (gap 6 px, **proposed**), left-aligned with the left column when it fits above the column with room for its pulse. Where it would reach the left column (phones, short desktop windows) it starts right of Roblox's buttons instead (TopbarInset.Min.X plus the gap, never over the column) (owner 2026-11-11). It stays clear of the left column, the Money / Gems readout and the roll at the top centre. Owner 2026-11-12, from a screenshot (replaces the 2026-11-11 placement below the top bar and the same day's top-bar idea): the Bosses button moves into a second column directly right of the left column, placed half a row down, level with the gap between Index and Items. Below it in that second column, level with the gap between Items and Rebirth, sits a new Team button (same cell, icon and label sizes; icon and key letter **proposed**). Team opens the team selection and formation panel, which leaves Items. Owner 2026-11-12, from the drafts (https://claude.ai/artifact/HxUStQrgaVe1zAWfSmqcsp): icon 1 "Trio" (three runners, the lead in front) in more neutral colours (variant N3, sand lead with a grey pair, picked and uploaded on the owner's word 2026-11-12: `assets/ui/hud_tabtilt/Team_N3.png`), and panel A "Line-up" (`assets/ui/team_draft/A_desktop.png`, `A_phone.png`): three big slot cards across the top in run order (runs first, tags in 2nd, tags in last) with each member's portrait, category, cruise and stamina, the team bonus box at their right, and below them the owned roster grid with Sort and Search; tap a character, then a slot; members swap places; tapping a member's own slot removes it. Owner 2026-11-12, after seeing the first build: the panel matches draft A closely: each slot card carries its number badge (1, 2, 3) and its own coloured border and tint (gold, purple, green as drawn), a stamina bar under the member, arrows between the slots; roster cards at the draft's size (two rows of eight on desktop); the green TEAM n badge sits clear of the category dot. The rules of choosing a team do not change (`docs/TEAM_AND_STAMINA_SPEC.md` Team: `SetTeam`, at least 1 member, locked during a run). (Owner 2026-11-17: panel A's layout is replaced by Team Setup, 4.45; the Best team button becomes Quick Setup there.) (Owner 2026-11-20: Team Setup is a full-screen page that covers the Team button; the page's own Close or Back closes it, not the Team button.) Not ruled by the owner, so left out or **proposed**: the Best team button (left out: needs a rule), the summed team stamina figure (**proposed**, display only), key letter T (**proposed**), the per-slot aura and trail buttons (stay in Items). Offsets and the phone layout are **proposed**. Picked-slot lighting (only the slot holding the picked character lightens; draft A's caption lights every slot) and the "+" glyph on an empty slot are **proposed** (orchestrator 2026-11-12, owner to confirm from the Studio capture).
- Money and Gems counters (owner 2026-11-10): no dark box or border behind Money or Gems (owner 2026-11-20: replaced
  by HUD option A's lacquer counter plates, 4.46; owner 2026-11-23: option A reverted, no box again; owner 2026-11-24: the plates are gone and this no-box rule stands again, 4.46 "HUD look"); the Gems counter sits directly under the Money counter (bottom-left); the UNBANKED line is removed. Each checkpoint payout shows a short "Cashed out +$X" notice by the Money counter as the Money counts up. Sizes and timing **proposed**.

### 4.41 Character bag and auto sell (owner 2026-11-04)
- The bag holds 80 characters. + Inventory adds 100. A new upgrade tree Inventory branch adds 50 per tier (5 tiers; owner 2026-11-04, fixed, as `BAG_AND_AUTOSELL_SPEC` says: ECON-10, owner 2026-11-30, approved as recommended). Every copy takes 1 space.
- A full bag stops rolling until there is space. Only rolling is blocked: passes, daily rewards, codes and gifts still land. A save already over the cap keeps everything and cannot roll until it is below the cap.
- Full bag warning (owner 2026-11-05, replaces the fixed banner): auto roll is never turned off by a full bag and keeps trying at its normal pace. Each blocked try shows red "BAG FULL" text on the screen, with no background, gone within 1 second.
- Bag full tip (owner 2026-11-20): the first BAG FULL of a session also points a 4.21 style spotlight at the Items button with "Sell spares in your Bag, or turn on Auto Sell in Settings". Nothing is dimmed or blocked; it closes after 6 s (**proposed**) or when the Bag opens. Nothing is saved for it.
- Auto sell: the player fills in N in "1 in N", in Settings only (owner 2026-11-09, replaces the auto-roll view and under-roll buttons of 2026-11-06). A sold roll shows no sale text or badge: the roll animation plays as usual and only Money moves (owner 2026-11-09). A roll whose `Chance` is at most N is sold for Money by rarity (prices **proposed**) and takes no space, a new discovery too (owner 2026-11-06, replaces duplicates only): it stays undiscovered. Default off; a brand new save starts with it on at N = 1, which sells Commons (owner 2026-11-20). A save already written keeps its own setting, a missing one being off.
- With auto sell on, a full bag keeps rolling and selling what is at or under N, and still shows the BAG FULL text. A roll rarer than N needs a space, so at a full bag it does not happen, with Rolls and Turbo unmoved (owner 2026-11-06).
- Selling never takes a copy a player already holds down to none: the last copy stays. Auto sell only ever sells the roll itself.
- Sell spares (orchestrator proposal, owner approved the plan 2026-11-04): a Backpack card sells spare copies of that character, never the last one, so a full bag can always be emptied. The player chooses how many and confirms in a dialog (owner 2026-11-05).
  Huge balances (owner 2026-11-30): a sale never pays $0 below the cap. The cap is the double 1e30 the game has always used (1000000000000000019884624838656), so no save or value changes (owner 2026-11-30). At the cap a spare-copy sale (single, mass or Relic) goes through and pays whatever fits under the cap, possibly $0, so a full bag can always be emptied; auto sell at the cap sells the roll for $0 and the balance stays at the cap (owner 2026-11-30). Count only what's paid (owner 2026-11-30): roll results, the MONEY EARNED board and the Backpack's sale dialog and mass-sell bar show the real payout, $0 at the cap. With exact Money off (the rollback), a sale at a balance too large to add its price exactly still goes through and pays the nearest storable amount, never $0, so the bag can always be emptied (owner 2026-11-30). The MONEY EARNED board stores scores above 9e18 log-scaled (order stays correct; about 13 significant digits shown). Exact big Money and Gems (owner 2026-11-30, approved format `docs/BIG_MONEY_DESIGN.md`): Money and Gems are exact whole numbers up to the cap; the save keeps `MoneyExact` and `GemsExact` (decimal text) beside `Money` and `Gems` (their nearest doubles), additive, no VERSION bump, and the text is used only while its nearest double equals the stored number, so an older build's write wins; the client sees the nearest double, and a multiplier on a balance is read to 6 decimals and the product rounds down to whole dollars. With exact Money on, every sale below the cap pays exactly (owner 2026-11-30).
- Mass sell (owner 2026-11-05): the Backpack's Characters tab has a select mode to sell all spares of several characters at once, after one confirmation. The last copy of each stays.
- Sale prices are not scaled by Money multis. Spec: `docs/BAG_AND_AUTOSELL_SPEC.md`.

### 4.42 Anime panel look: Index and Quests (owner 2026-11-09)
- The Index panel wears a collaborator's anime skin (Issac, made in Studio, synced 2026-11-09): a framed body image, a raised banner with the panel's HUD icon as a big logo and a heavy italic title, slanted art tabs, an art close button, angular rarity-tinted cards and a footer line. Code: `Client/IndexAnimeStyle` (art ids and text treatment), `IndexAnimeController` (`IndexHudAppearance` removed 2026-11-10: every HUD button takes the same tile, 4.40).
- Quests uses the same look with the same art and text treatment (owner 2026-11-09): the Quests logo and title in the banner, DAILY and WEEKLY as art tabs, quests as slanted plates tinted by state (ready, in progress, claimed), the detail on an angular card, and a footer counting ready and claimed quests. Same footprint and proportions as the Index. Code: `Client/QuestAnimeStyle`. The Daily rewards view of the same panel keeps its current look.
- Display only: the server still decides every quest number and claim.
- Overlap and dim (owner 2026-11-12, "have any panels and GUI overlap, also dim backgrounds on any open panels and GUI, not too dimmed"): an open panel or popup may overlap the HUD buttons of the second left column (Bosses, Team) and draws above them (only those two buttons go under panels: the boss event's Invite, HP bars and the rest of the event UI stay above panels as before); the band no longer has to stay clear of that column. Every open panel and popup dims the world behind it, lightly: the existing world dim (owner 2026-10-20, `Client/HudChrome` `PanelDim`: under the HUD, so the HUD stays bright and its buttons stay pressable) now shows for every panel and popup without exception, at 35% black (**proposed**; lighter than before). Boss event HUD parts that are not panels (HP bars, Dodge bar, rhythm circles) do not dim.
- Game-wide (owner 2026-11-10, after approving Quests): every panel and popup takes the same look, boss event UI included. Shared parts in `Client/AnimeSkin`: the framed body art, the slanted header strip with the panel's HUD icon as an overhanging logo and the heavy italic white title with a dark outline, the art close button, art tabs, Index-style action buttons and angular cards tinted by rarity or state. This replaces the PanelFrame gradient headers and the single red close of the UI audit. Index and Quests keep their own exact layouts.
- Spacing standard (owner 2026-11-10, approved from `docs/UI_SPACING_AUDIT.md` section 3; replaces "layout stays as it is"). Desktop px on a 4 px grid; phones scale the same tokens (`Client/AnimeSkin` Space and Size):
  - One frame for every panel and popup: the Index's exact frame (owner 2026-11-10, second review, replaces the full-width strip header): 920 x 620 design units fitted in the band, the chrome art, the 188 x 186 logo overhanging the top-left, the slanted ALL CAPS title, the art close at the top-right, art tabs in the row at y 98, content 56 in from the sides from y 164 to 82 above the bottom, the count line on the footer plate. `Client/AnimeSkin.IndexFrame`; the approved Quests and Stats are the model. Text in the same units (Title 72, Section 40, Item 34, Body 28, Caption 22, Tab 22, Footer 20), one family: heavy italic with the dark outline for Title, Section, Item, Tab and Footer; upright bold with no outline for Body and Caption. The Upgrades tree keeps its first-pass look with no header (owner 2026-11-10). Shop gamepass art fills its card between the name and the buttons.
  - Panel size (owner 2026-11-10, "increase overall HUD size"): the band a panel fills reaches 24 px above the hidden Race anchor and 4 px above the TURBO bar (`Client/PanelBand` REACH_UP / REACH_DOWN, placeholders), still 8 px clear of the icon grid and the Shop column; the Index frame's aspect sets the width from that height.
  - Wider panels (owner 2026-11-10, "extend all HUDs in length", option A; replaces the 920 x 620 aspect above): every panel and popup frame is 1200 x 620 design units, the same height and 1.3 x wider, one fixed aspect. The chrome art stretches by 9-slice or is redrawn at the new aspect. Card grids gain columns (Index and Backpack go from 5 to 7, **proposed**). It stays 8 px clear of the icon grid and the Shop column. Where it cannot, the height shrinks to keep the aspect. Index and Quests keep their layouts, only wider.
  - Index cards: no category letter circle (owner 2026-11-10); the odds and the speed multi read at 14 px in the card's heavy font. Stats rows: name on one line, the rule and the multi on the next in the Item font, the accent bar under them, 12 of padding, 24 clear of the plate's slanted ends.
  - Header 64 tall; logo 90 overhanging up-left; title ALL CAPS, 38 px, heavy italic, after the logo; close 52 px, 6 px from top and right.
  - Tabs, sort, search and counters sit in one 40 px toolbar row under the header, never in the strip. Art tabs of one height; text 14 px or more.
  - Insets: 16 left and right, 12 header to toolbar, 12 toolbar to content, 16 bottom (24 where a control sits at the bottom-left, clear of the stripe art).
  - 12 between cards and rows, 8 inside a card, 12 card padding. Buttons 40 tall (32 small), 4 px corners, no pills.
  - Five text sizes: 38 title, 26 section heading, 20 item name, 16 body, 13 caption. Section headings gold; names and body white; captions soft white. Nothing under 13 px; no outline under 16 px.
  - List panels put their count line in Index's footer bar, not floating text.
  - A scroll list never cuts a card at the frame: it ends on a whole row or fades over 16 px; scrollbar 8 px inside the frame.

### 4.43 Dojos removed; Spawn showpiece (owner 2026-11-11)
- The Dojos are removed entirely: the 7 player plots, the Dojo squad (the Showcase of 3 characters), workshop levels and the workshop stat boost, the WORKSHOP panel and its plot prompt, `WorkshopService`, the YOUR DOJO marker and the Dojo Master pass. This replaces the plots of 4.10, all of 4.19 and the Dojo parts of 4.24.
- Refund (fixed, not a placeholder): at the first load after the change, a save with `WorkshopLevel` above 1 gets Money += the sum of `PayoutCurve.Cost(500, level - 1)` for levels 2 to `WorkshopLevel` (level 5 = 10,336,500), once. The save goes from VERSION 18 to 19; `WorkshopLevel`, `WorkshopStat` and `Showcase` are dropped at the next save.
- Dojo Master is removed and taken off sale in the Creator Dashboard by hand. Its id 2071362782 stays as a comment in `MonetizationConfig` and `tools/monetization/create_products.py` and is never reused.
- Max Players stays 7: the boss arena lanes need it (4.37).
- **Spawn showpiece** (owner picked draft C "Terrace, wide court" 2026-11-11 from 3 Blender drafts, per 4.24; built the same day): the freed ring round the spawn becomes a raised landmark at (0, 0). A 3-step stone terrace of radius 26, 20 and 14 (each step 0.8 tall, top at y 3.4) carries the SpawnLocation and the walk spawn on its top step, the spawn disc with a neon rim, a petal moat (radius 10 to 13.4) with 8 bloom jets and 8 small lanterns, and the Saitamo exclusive pedestal (4.35) on the middle step at (11.6, 12.5), facing the spawn. The six service buildings stand on a ring of radius 84, one slot every 45 degrees counted from the gate's angle, the slot on the gate axis and the one before it empty (owner 2026-11-17: the one before it now holds the Team altar at (-3.1, 83.9), 4.45), every front facing the spawn: Shop (-83.9, -3.1), Potions (-57.2, -61.6), Market (3.1, -83.9), Index (61.6, -57.2), Best Roll (83.9, 3.1), Sidekick altar (57.2, 61.6) (Shop, Potions and Index replaced 2026-11-30 by 4.43 "Hub layout H1": Potions removed, Shop and Index grouped by the Market; the sky loop replaced by the outline track). Unchanged: the gate pad (-84, 78), the torii and its 4 lanterns, the Sensei (-80.0, 57.9), the Great Sakura (80, 118), the sky loop, the floor (188 x 220). The path's stones start past the terrace (27 studs out); the spawn mosaic is retired (the terrace's disc replaces it). Sizes are **proposed**; the arrangement is fixed. The pedestal's place, the path's start and the terrace's gate side are replaced by the L5 balcony prow below (owner 2026-11-29). (The ring of 84 positions and the "Unchanged" torii, 4 lanterns, Great Sakura and floor replaced 2026-11-30 by "Sakura Dojo Hub" items 1, 5, 6, 7 and 9.)
  - The other drafts were A "Fountain spawn, wings kept" and B "Ring court" (ring radius 60). The draft had C's ring at 88, where the Shop and Best Roll backs touched the floor edge (x +-94), so the build pulled it in to 84. The draft script `draft_showpiece.py` was removed with the pick (git history holds it).
  - This replaces the Two wings positions of 4.24; everything else in 4.24 stays.
  - **Balcony prow, layout L5** (owner 2026-11-29, approval page https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss, "spawn L5"; follow-up "stays hidden"): layout L5 of `docs/SPAWN_LAYOUT_DRAFT.md` is the plaza's layout, the same in both worlds (WORLD_REDESIGN_SPEC 4.2 "consistent with world"). It changes three things and keeps the rest (owner 2026-11-29):
    1. (Position replaced 2026-11-30 by "Hub layout H1" below: the World Portal stands on the right.) The World Portal (the world gate) moves from the plaza's south-east corner (76, -96) to the north edge at (-40, 110), beside the Boss Gate: 27 degrees left of the spawn facing, 117 studs out, whole in the join view. Its look, lock rule and destination stay (owner 2026-11-29).
    2. (Replaced 2026-11-30 by "Sakura Dojo Hub" item 4: the deck is removed.) The terrace gains a deck, a raised prow toward Race Start, over its gate side: at the spawn's height (y 3.4), with a balustrade, from the terrace out along the path to four broad steps down to the path; the path's stones start at the foot of those steps instead of 27 studs out. The three steps stay under it (owner 2026-11-29).
    3. (Replaced 2026-11-30 by "Sakura Dojo Hub" item 3: three pedestals on the right, no buds, facing the spawn.) Four game-pass pedestal slots stand on four bastions of the deck's right-hand balustrade (the player's right, facing Race Start); the left side stays open to the gates (since 4.43 "Hub layout H1" the World Portal is on the right, behind the bastions; owner question in `docs/OWNER_QUESTIONS.md` "2026-11-30 hub layout H1"). Each slot is the Saitamo pedestal's plinth; a slot with no statue shows a sealed lotus bud on a gold collar with a sleeping white glow, so an unsold slot reads as an ornament. All four are built as sealed lotus buds. Slot 1, nearest the spawn, is the Saitamo pedestal's place; it stays hidden behind `PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false` (owner 2026-11-29, "stays hidden"), so it shows the bud too. Slots 2 to 4 have no pass (owner 2026-11-29). Facing (owner 2026-11-30, "Face the path"): every slot, and the Saitamo statue on slot 1 when it returns, turns toward the walkway as drafted, so players walking to the race see them front-on; this replaces the older reading that the statue faces the spawn, for the slots (WORLD_REDESIGN_SPEC 4.3 "Pedestal slots").
    Kept: the spawn at (0, 0) facing Race Start, the SpawnLocation, the gate pad, the torii, the Sensei, the Great Sakura, the sky loop and its posts, the ring of 84 with its buildings, the Team altar, the Index, the Boss Gate at S4 and the floor (the torii, the ring of 84 with its buildings, Great Sakura, Team altar, Index, Boss Gate at S4 and floor replaced 2026-11-30 by "Sakura Dojo Hub" items 1, 5, 6, 7, 8 and 9). Coordinates and sizes: `docs/WORLD_REDESIGN_SPEC.md` 4.3; sizes **proposed**, the arrangement fixed (owner 2026-11-29).
  - **Hub layout H1** (owner 2026-11-30, verbatim: "have the world gate be on the right side (its on the left side right now) so there is the boss gate and summon altar on the left and the world gate on the right. Group makret, shop, index, etc closer together and remove potions entirely since potions can be accesible through the market, so no need for potion merchnat. Empty spacees is fine with the new layout, can add stuff later to fill in gaps. also to change the small npc runners that run in a circle on the highlighted track, i would like you to make the outline of the spawn location (which is just a square) and make that the highlighted blue track and have small runners run through there so the circle pillars dont take up visual space in the middle"). Both worlds' hubs. Left and right are the player's at the spawn, facing Race Start. Readings are the lead's under the owner's pre-approval (2026-11-30); questions in `docs/OWNER_QUESTIONS.md` "2026-11-30 hub layout H1". Coordinates `docs/WORLD_REDESIGN_SPEC.md` 4.4; positions **proposed**, the arrangement fixed (owner 2026-11-30):
    1. (Position replaced 2026-11-30 by "Sakura Dojo Hub" item 1: the ahead-right terrace.) The World Portal stands on the right: world (-70.51, 2.70) (hub-local (47.49, -77.30); first built at (-71.4, 18.6), moved 2026-11-30 after the Studio check so its shards stay over the floor), about 41 degrees right of the spawn facing and 71 studs out, its front facing the spawn, whole in the join view, its moving shards inside the floor. Its look, lock rule, motion and destination stay. This replaces L5 item 1's position (owner 2026-11-30).
    2. (Replaced 2026-11-30 by "Sakura Dojo Hub" items 1, 5, 6 and 8.) The Boss Gate (S4, World 2) and the Summon altar stay where they are, on the left; the Team altar and Best Roll stay too.
    3. (Replaced 2026-11-30 by "Sakura Dojo Hub" items 1 and 5: Index, Market and Shop on the left.) Market, Shop and Index form one cluster on the ring of 84 behind the spawn: Shop, Market, Index side by side, every front facing the spawn, the Market unchanged at (3.1, -83.9) (cluster radius 48, **proposed**). Best Roll and the Sensei keep their places. The old slots stay empty (owner: "Empty spacees is fine").
    4. (For the Items stall replaced 2026-11-30 by "Sakura Dojo Hub" item 6.) The potion merchant is removed entirely: stall, keeper, sign, header and prompt. Potions stay buyable in the Market's Potions tab (4.7) and the Shop panel. No saved data changes.
    5. The raised circular sky loop, its ribbon and its posts are removed. In their place a thin highlighted blue track (neon strip on the ground, no collision) runs along the outline of the square plaza floor (replaced 2026-11-30 by "Sakura Dojo Hub" item 10: the round plateau's outline), inset from its edge and round the Great Sakura's tree pit, and the small client-only runners (3, as 4.24's 2-3) lap it. World 2 keeps its cyan (4.47). Sizes and speed **proposed**.
    This replaces, in the L5 "Kept" list, "the sky loop and its posts" and the ring slots of the Shop, Potions and Index; everything else in L5 stays.
  - **Sakura Dojo Hub** (owner 2026-11-30; plan page https://claude.ai/artifact/WpdRqPkJGjFnSzd1RKhwu7; reference `~/AnimeRun-plan/Sakura Dojo Hub.png` on the owner's Mac, look and layout only). Owner request, verbatim: "plan a full blender rehaul of world 1 and world 2 lobby layout mirroring what the reference shows you. This includes individually rendering leaderboards now and the 3 pedastals for gamepasses for later on as placeholders. This also means expanding the look of the summon altar to be more grand and wider when its behind the user. This also means styling and blending with sakura dojo in scope. additionally, i since the lobby will rise because of mountains, i want the outsiee of th emountains or the outside of the lobby where it touches the track or what the track sees should not just be a flat wall,it should act as natural terrain and look like seamless scenerey from the outside"; "the lining of the lobby in the refernce is thin blue, that could be thelittle runners running alongside the whole lobby". Answers to the plan's 10 choices, verbatim: "1, leaderboard logic saved by rerendered and into blender for redesgin, 2, 3 pedatstals as shown in the reference, 3, yes, 4, yes, build ontop of both world1 and world 2 spawn altar models to expand them and make them wider, particles and dynamic parts as well (much wider), 5, I want to leave best roll pedastal next to race start on the other side of sensei, keep Items slot and make new renders for items, quests, and team altar merchant, 6, yes, 7, yes have boss gate open to anybody but locks denys users that are inelgible (rebirth 2 since everyone gets a free sidekick), 8, yes, 9 yes, 10, yes"; then, asked directly: Items opens "Market, Potions tab"; pedestals "Look only, no figures". Both worlds' hubs. Left, right, ahead and behind are the player's at the spawn, facing Race Start. Positions and sizes: `docs/WORLD_REDESIGN_SPEC.md` 4.5, all **proposed** until the owner approves the Blender layout draft; the arrangement below is fixed (owner 2026-11-30). The layout is drafted in Blender and shown to the owner before any piece is modelled or any Studio work (4.24).
    1. Layout from the reference: a round plateau at the spawn's present floor height (floor top y 1; the spawn, its terrace and the Race Start pad's link to Track 1 stay). Ahead: the RACE START gate, a two-tier red and gold pagoda gate with a sakura crest (the gyro portal motion of 4.48 stays in its opening), reached by a red carpet with blossom motifs from the spawn terrace, lined with stone lanterns, with a round sakura island on each side. Ahead-left on a raised terrace with stairs: the Boss Gate. Ahead-right on a matching terrace: the World Portal (its look, lock rule, motion and destination stay). Left, front to back: Leaderboards, Index, Market, Shop. Right, front to back: Gamepass pedestals, Quests, Team, Items. Behind: the Summon altar court. The Sensei stays beside the Race Start gate; the Best Roll pedestal stands beside the gate on its other side. Race Start's bold banner (4.24 Wayfinding) hangs on the pagoda gate.
    2. Leaderboards return (replaces 4.16's removal): the existing leaderboard logic and data stores are kept as they are (`LeaderboardService`, `LeaderboardConfig`; no save change); the boards are new Blender models, each board its own model, three gabled wooden boards on one stone plinth with gold, silver and bronze crowns and a shared plaque, showing the 3 boards of `LeaderboardConfig` (Money Earned, Most Rolls, Rarest Character, **proposed** as the plan recommended). Test and harness sessions still skip leaderboard writes (4.24).
    3. Three gamepass pedestals in a row on the right, styled as in the reference: octagonal stone and gold plinths, each with a coloured aura ring (purple, orange, blue). No figures, statues or prompts for now ("Look only, no figures"). They replace the four L5 bastion slots and their lotus buds; the new pedestals carry no lotus bud. Pedestal 1 is the Saitamo pedestal's place: it shows the plain plinth and aura like pedestals 2 and 3, and the Saitamo statue, header and prompt stay hidden (`EXCLUSIVE_PEDESTAL_LIVE` false). Facing (owner 2026-11-30, "Face the spawn"): every pedestal faces the spawn (replaces L5's "Face the path" for these pedestals). No figure from the reference is copied (section 5).
    4. The L5 balcony prow deck is removed; the red carpet starts at the spawn terrace (owner: "3, yes").
    5. The Summon altar moves behind the spawn and becomes a grand sunken court, much wider than today's altar (owner: "much wider"). It is built on top of each world's existing approved altar model, expanding it rather than replacing it (World 1 AltarGreatLotus, World 2 AltarTwinRoof), with added stairs, rune circles, rings, statues, particles and moving parts. Its prompt and turning Mythic model stay (4.36). The locked look is scrapped (owner 2026-11-30, verbatim: "you can scrap the locked look for summon altar, players will get denied if ineligible"): the altar and its court always show the open look, in both worlds; a player below rebirth 2 who uses its prompt is denied with a short message (wording **proposed**) instead of opening the summon page. The Market, Shop and Index cluster of "Hub layout H1" item 3 moves to the left side (replaces H1 item 3).
    6. Stalls: Index, Market and Shop are restyled to the Sakura Dojo look. New renders (owner: "make new renders for items, quests, and team altar merchant"): an Items stall whose prompt opens the Market on its Potions tab (owner 2026-11-30; a world stall for potions comes back, replacing H1 item 4's "stall, keeper, sign, header and prompt" removal for this stall only; no save change; buying stays in the Market panel); a Quests board whose prompt opens the Quests panel (new entry point); the Team altar redone as a Team merchant stall keeping its "Team" prompt (4.45). Headers (owner 2026-11-30, "Yes, both"): the Items stall and the Quests board each float a service header like the others (4.24 "Service headers").
    7. Sakura Dojo dressing (replaces 4.24 "Clear plaza"'s one-tree, plain-path and four-lantern rules): many sakura trees (woods on the mountain ring, two by the carpet, two by the altar), lanterns along the carpet and rim, a low red railing round the plateau's edge, falling petals. The Great Sakura and its tree pit are retired. Cyber accents (owner 2026-11-30, "Keep, toned to fit"; replaces 4.24 "Dojo with cyber accents"'s torii trim and wall screens): thin neon trim on the roofs and the pagoda gate, and the drones, stay, restyled to the Sakura Dojo look; the stall wall screens are dropped; World 2 keeps its cyan accents (4.47). Floor (owner 2026-11-30, verbatim: "are you able to change the flooring of the lobby into brick tiles like what it shows in the reference photo with evident divider"): the plateau is paved in stone brick tiles like the reference, warm pink-beige laid in rings round the centre, with clearly visible joints (tile size, texture and band layout **proposed**, `docs/WORLD_REDESIGN_SPEC.md` 4.5).
    8. Boss Gate in both worlds (replaces 4.37's "World 1 has neither the gate nor him" and "off in World 1" for the gate, and its spot "next to the plaza's Summon altar"): the gate stands on the ahead-left terrace in both worlds and anybody can walk to it. Prompt (owner 2026-11-30, "Opens Bosses popup"): for an eligible player, rebirth 2 or more (owner: "rebirth 2 since everyone gets a free sidekick", the free summon of 4.36), its prompt opens the Bosses popup as before (4.37), where the existing event rules (the teleport window, an equipped Sidekick) apply unchanged; below rebirth 2 the gate shows a locked message instead (wording **proposed**). The rebirth-2 lock is at the gate only: the Bosses button and the 30-minute invite keep their own rules (4.36, 4.37). Gojio stays World 2 only (4.37, not changed), so `BossGuideConfig.LIVE_IN` no longer matches the gate's.
    9. A round plateau ringed by mountains (replaces 4.43 "Wider floor"'s square floor and 4.24's "no enclosed area, no wall" reading for scenery; there is still no wall or door to pass through): stylised stepped cliffs, sakura woods, lanterns and two waterfalls on the inside; open gaps at Race Start and the terraces. The outside, wherever a track can see it, is natural terrain that reads as seamless scenery: smooth Terrain slopes, ridges, rock outcrops, grass and trees blending into the track's biome, never a flat or sheer wall (slope limit **proposed** in the spec). Where a road runs too close for a mountain (Track 1 beside the west edge, and Track 1 about 2 studs from the floor's south edge at z -119, on the right-behind toward the altar court and Items), the ring drops to a low natural bank. No hub part or ridge comes within 2 studs of a road (**proposed**, the floor's present gap). Layout draft (owner 2026-11-30, on the approval page https://claude.ai/artifact/B3BQYaAxaPD12cf4Mw16FP: "expand overalll size of l0bby and ensure when you blender, looks close to layout of reference photo. I alot more small bushes of sakura and decoration notes", "Fill the track loop", "otherwise approve all"): the plateau grows into the unused space inside Track 1's loop, to the left and behind (about 1.4 times the drafted area, **proposed**), with the spawn and the Race Start pad where they are; the Race Start gate stands just ahead of the pad (it cannot stand over it beside Track 1), flanked by the Sensei and Best Roll; the outside stays a natural slope (30 degrees in the draft, **proposed**), so the hills are lower where roads are near; the World Portal terrace is no taller than the right-side bank; the ridge dips behind the Boss Gate with peaks either side; the draft's positions, re-spaced for the larger plateau, become the spec's values (still **proposed**); the layout matches the reference's proportions as closely as the roads allow, with many small sakura bushes and more decoration (flower beds, rocks, lanterns, banners, ridge torii, pools). The redrafted renders go to the owner for approval before any piece is modelled. Full review (owner 2026-11-30, review page https://claude.ai/artifact/4fZuC21Nj5MUY8aXuWWuMQ, verbatim: "everything else looks fine to me, approved"; every recommended answer taken): the bigger lobby keeps its lower hills (L1) and the off-centre spawn (L2); the Race Start gate stays 46 wide (L3); the runner lane runs round the outer rim (L4); World 2's islands move out (L5); the World Portal terrace is 30 deep and moves toward the spawn, its approved gate unchanged (L6; "toward the spawn" replaced 2026-11-30 by the owner's "Keep it, whole in frame" below); the altar court widens to about 104 across (budget about 13,500 triangles per world, **proposed**), its gold rings circle the whole altar, fox collars red in World 1 and purple in World 2, banners on the rim (A1-A4); leaderboard rows show name and value in two columns, Most Rolls adds "rolls", pedestal 1 is the left (purple) one seen from the front, board sizes as modelled, no headers over the boards or the empty pedestals (the Saitamo header of 4.24 stays hidden with its statue) (B1-B5); keepers Items leaf_medic, Quests fr_hero, Team sea_captain, the Shop 25 wide, generic busts, the Market ring turns and the Shop gem floats (off under Reduced Motion and REDUCED EFFECTS), a larger Quests sign (S1-S5); the gate budget counts new geometry only, World 1 neon trim gold, the pagoda crest pink in both worlds, purple braziers, generic komainu (G1-G5); smooth-shaded canopies and bushes, warmer grey lantern stone, a cheap far bush for the outer ring (D1-D3). Sizes and budgets stay **proposed**. The Summon altar gets moving parts drafted like the portal motion of 4.48 (owner 2026-11-30, verbatim: "i still want the dynamic frame shots and motion animation of the summon altar. (like what was done for the world portal and boss gate)"): candidates as frame strips and clips, owner picks before any build. The altar's motion is outside 4.48's fixed budget, which covers the three portal landmarks; its own budget and Reduced Motion / REDUCED EFFECTS behaviour were drafted with the candidates, and WORLD_REDESIGN_SPEC 4.5's "off under both" held until the owner's picks below (M3-M5). Altar motion and floor picks (owner 2026-11-30, pick page https://claude.ai/artifact/8Gpx5QJcRCYqYRx2haouo1, verbatim: "yes approved all"; every recommended answer): the altar plays "Summon Surge" in both worlds (M1); the approved altar meshes are uploaded again in parts so the World 1 lotus petals and World 2 fan pleats can move, their shapes unchanged (M2); the altar's own budget is at most 30 new moving pieces, 16 pieces cut from the altar mesh, 6 emitters and 150 particles per court (M3; this answers the open question above); with Reduced Motion the altar does what the portals do (4.48): a slow drift at 4 times the period with no breath, beat, surge or burst, the spirits, helix and ring riders hidden (M4); with REDUCED EFFECTS its emitters are off and the moving pieces stay (M5); a 2-second "summon moment" plays when someone summons, drafted for the owner's approval like the loops (M6); the floor is 4 x 2 stud bricks in running bond laid in rings over the whole lobby (F1-F3), no radial seams (F4), and the spawn terrace steps get the same paving (F5). Values stay **proposed** where the spec says so. Summon moment and build questions (owner 2026-11-30, asked directly, every recommended option): the summon moment is approved as drafted ("Approve as shown", SM1); the altar court is trimmed to fit its 13,500-triangle budget by making the railing and banner cloth one-sided or thicker, with no visible change (SM2, "Trim to fit"); the World Portal stays whole in the join view (Balcony prow item 1's rule kept; "Nudge it into frame"): its terrace moves until the portal is whole in the join view, to +34 / 74 (world (-73.1, 11.4)), 3 studs further out than draft 2 and 10 degrees toward the Race Start axis, with the portal 12 studs behind the terrace's centre at +34 / 86 (about (-85.0, 13.3)); asked again, the owner answered "Keep it, whole in frame" (2026-11-30, final page https://claude.ai/artifact/E3hUmWyvtdk437aG7zCZK1): whole in the join view wins, replacing L6's "toward the spawn"; at rebirth 2 or more the Boss Gate's prompt opens the Bosses popup whether or not an event is running, like the Bosses button, and teleporting is still only possible in an event's window ("Opens the Bosses popup"; replaces WORLD_REDESIGN_SPEC 4.2's proposed "closed, its prompt does nothing" for players at rebirth 2+). World Portal spot (owner 2026-12-01, pick page https://claude.ai/artifact/P9gFmYahsRd4y12G9AfhQb, verbatim: "A approved,continue implementation and renders"): the approved portal mesh (29.6 deep) and its tidal3 rings did not fit the earlier spot without reaching Track 1, and no spot kept it whole in the join view at the old camera height; the join camera's head height rises from 5.5 to 7.0 (CAMERA_SPEC "Join", a proposed value) and the World Portal stands on its terrace at +26 / 72 (world about (-68.9, 20.9)), terrace and portal turned 10 degrees left of facing the spawn, 3.5 studs clear of both worlds' roads; the sakura islands move to ±30 / 38 (radius 9). This replaces the +34 / 74 spot above.
    10. The runner lane (H1 item 5) follows the new plateau's outline inside the railing, round the whole lobby, with its 3 runners (owner: "the little runners running alongside the whole lobby"); World 2's stays cyan.
    11. World 2 gets the same layout, pieces and mountains in its Rift Shrine look (4.47: dusk, cyan accents; its islands and rift stay outside the ring, the rift beyond the pagoda gate), with its own expanded TwinRoof altar court. Its return gate to World 1 is the World Portal on the ahead-right terrace.
    This replaces: 4.16's removal of the boards; in "Hub layout H1", item 1's World Portal position (now the ahead-right terrace), item 2's Boss Gate, Summon altar, Team altar and Best Roll positions, item 3 (the cluster behind the spawn), item 4 for the Items stall and item 5's path (the square outline); in L5, items 2 and 3 (prow deck, four bastion slots) and, in its "Kept" list, the torii, the ring of 84 with its buildings, the Great Sakura, the Team altar, the Index, the Boss Gate at S4 and the floor; in "Spawn showpiece", the ring of 84 positions and its "Unchanged" torii, 4 lanterns, Great Sakura and floor (188 x 220); "Wider floor"'s square floor, Great Sakura tree pit and boss gate S4; in 4.24, Sky loop's "floor's outline" (now the plateau's, item 10), Reveal's "through the torii" (now the pagoda gate), Clear plaza's tree, path and lantern rules, Wayfinding's "banner on the torii" (now on the pagoda gate), "Dojo with cyber accents"'s torii, Great Sakura and wall screens and its "no enclosed area, no wall" reading for scenery, and Exclusive pedestal's slot (now pedestal 1); in 4.36, "the middle of the summon wing" (now the court behind the spawn) and the altar's locked "Rebirth 2" look (item 5); in 4.37, "next to the plaza's Summon altar", "off in World 1" and "(and the World 2 gate)"; in 4.45, the Team world altar's look and spot (now the Team merchant stall; its "Team" prompt kept) and its open question on the plaza Team altar's look (items 6 and 9, S3); in 4.47, the return gate's spot (the World Portal's terrace) and the rift "beyond the torii" (now beyond the pagoda gate). Everything not named here stays.
- Tests `dojo`, `workshop`, `workshop_phase2`, `workshop_boost`, `showcase`, `ui_workshop_modal` and `ui_workshop_showcase` are retired; a `data` check covers the refund.
- Wider floor (square floor replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 9: a round plateau; the Great Sakura and its tree pit by item 7 (retired); boss gate S4 by items 1 and 8 (the ahead-left terrace); 2026-11-26, lead's choice under the owner's "Go ahead and expand spawn location radius to your descretion. You approve this change", change log f2446967; sizes **proposed**): the walkable floor grows on its open sides only. Nothing approved moves: the spawn stays at (0, 0), and the ring of 84, the gate pad, the Sensei, the Great Sakura, boss gate S4, the sky loop and the statue keep their spots (the sky loop replaced 2026-11-30 by the outline track, 4.43 "Hub layout H1"). The west edge (x -94, facing Track 1's first straight) stays; the east edge moves to x 131.6, the north edge to z 132 and the south edge to z -119 (to -132 the south side would come within 0.7 studs of Track 1's wall). The Great Sakura keeps a tree pit of open ground round its trunk. Spec: `docs/WORLD_REDESIGN_SPEC.md` 4 "Plaza size".
- Spawn scatter (2026-11-26, lead's choice under the same owner words; numbers **proposed**): avatars put at the walk spawn (join, respawn, Stop) do not stand on top of each other: a player stands at the walk spawn when it is free and otherwise at a free spot of two rings round it on the spawn disc (`docs/WORLD_REDESIGN_SPEC.md` 4 "Spawn scatter"). Players without a client (tests) stand at the walk spawn.

### 4.44 Track power-ups (owner 2026-11-11)
- Power-ups lie on the runner's path on all 10 tracks. A track win is no longer only the team's cruise against the
  NPC's fixed time (4.4): power-ups picked up on the way count too. Spec: `docs/POWERUP_SPEC.md`.
- Per player: each player gets their own set; other players never see or take them. The server rolls the set and
  decides every pickup; the client only draws them.
- Every placed power-up is on the runner's path and is always picked up (no steering, no misses; owner 2026-11-11).
- Count scales with track length: about 1 per 500 studs (owner 2026-11-16 "more per track"; was 1,000; the number is
  a **placeholder**; Track 1 about 6, Track 10 about 44).
- Two types for now, both timed boosts (owner 2026-11-16):
  - **Speed**: a x1.2 turbo boost on cruise for 1 second (owner 2026-11-16; was 2 s, before that x1.5 for 3 s). This
    boost may pass `MAX_CRUISE` (800) for that second (owner 2026-11-11). It is the one timed exception to "the runner holds exact
    cruise everywhere" (3) and "cruise fixed for the whole run" (TEAM_AND_STAMINA_SPEC) and to the loading budget in
    4.18 (**proposed**). When it ends the runner goes back to its normal cruise.
  - **Stamina**: a 2 second stamina boost (owner 2026-11-16): for 2 seconds whoever is running loses no stamina; the
    bar and number hold still, then drain again. Same on every track. A second Stamina pickup while one runs resets the
    timer to 2 s, no stacking (**proposed**). Replaces +3 s / +2 s of extra seconds and the overfill past a full bar
    (2026-11-11/12).
- Look (owner 2026-11-11, from the drafts https://claude.ai/artifact/AY1UokGYtRPBfzdVHgtWJz): each power-up is a
  **run-through ring** standing across the runner's lane (draft I4); the runner runs through it. Speed is orange with
  chevrons inside, Stamina the stamina bar's blue with a drop. Idle (owner 2026-11-11): the rim's
  pattern turns slowly and the glow breathes; REDUCED EFFECTS keeps only the turn.
- HUD (owner 2026-11-11, draft H2): an active Speed boost shows as a badge on the running portrait's top-right corner
  with a ring that drains over the boost's 1 second; while a Stamina boost runs the running slot's seconds number
  turns blue.
- Never saved. Not a paid item and never pays Money.

### 4.45 Sakura Dojo pages: Summon and Team Setup (owner 2026-11-17)
Owner brief 2026-11-17 ("Summoning Page" and "Team Roster / Team Setup Page"), with the owner's answers the same day. The
snapshot walkthrough the owner approved is in `docs/TEAM_AND_STAMINA_SPEC.md` "Team Setup" and `docs/SIDEKICK_SPEC.md`
"Sakura Dojo transition". Every size, timing, colour and offset in this section is **proposed**.
- One look for both pages: warm wood, burgundy, cream, sakura pink, muted gold and selective cyan; flat controls with
  medium-thin outlines, icon first, few rounded containers, no thick borders, subtle cyan underlines or accent tabs.
  The summon page keeps the blossom-shrine presentation of 2026-11-14 (it is the Sakura Dojo backdrop).
- Shared transition: both pages open and close through one transition. Owner reference 2026-11-17 (summon sheet panel 10,
  "Close / return transition"): page, then a full-screen soft pink wash of large sakura petals, then the next view; the
  page switches while the wash covers the screen, so no half-open frame shows (about 0.65 s; the wash's lower edge
  takes a hint of the page accent, Summon pink, Team cyan). Replaces the shoji-paper sweep written earlier the same day. Gameplay movement is locked while either page is open and restored on
  close. A second open while one is opening is ignored. Reduced effects: a short fade, no petals.
- Entry points, one page each, never a duplicate: Summon opens from a new Summon button in the right column under Shop
  (key letter G, **proposed**) and from the plaza's Sidekick summon altar (its prompt text becomes "Summon"; below rebirth 2 the prompt denies instead, 4.43 "Sakura Dojo Hub" item 5). Team opens
  from the Team button (key T), from a click or tap on the bottom team minibar (hover still shows its info card; this
  replaces "display only" for clicks) and from a new world Team altar in the plaza (below).
- Team world altar (look and spot replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" item 6: the Team merchant stall on the right; the "Team" prompt stays): a small stacked octagonal shrine (dark wood and stone, cyan edge light) on the showpiece ring in the
  slot before the gate axis, (-3.1, 83.9), facing the spawn, with a ProximityPrompt "Team". A floating TEAM header in the Team accent hangs over it like the other ring headers (orchestrator 2026-11-17, **proposed**). The gate-axis slot stays
  empty (replaces "the slot on the gate axis and the one before it empty", 4.43).
- Team Setup page (replaces panel A "Line-up" of 4.40; the rules of choosing a team stay). Owner 2026-11-17, from the
  owner's mockup: a full-screen page over the blossom-shrine scene (not the game-wide panel frame of 4.42), and each
  member stands on its altar as its 3D model with a pink light column (cyan over an empty altar): an exception to the
  portrait-art rule for Team Setup only; a small drawn-portrait badge sits by the name. Slot labels read "SLOT n".
  - Centre: exactly three octagonal altars, each one dark-wood slab with a cyan neon rim, a pink top and an inlaid
    five-petal sakura emblem (owner 2026-11-17: "one slab with a sakura logo embedded"; never circular; the plaza Team
    altar is the same slab), well spaced, labelled SLOT 1-3. An occupied altar shows the member's 3D model standing on
    it with name, rarity and cruise above it (characters have no level; **open question** for the owner whether one is
    wanted); the rarity colours the cruise line and the rim brightens on the picked altar. An empty altar
    shows a glowing "+" and "Add Character".
  - Top-left party icon and "Team Setup"; top-centre three slot dots; top-right a Team Bonus button (opens the team bonus
    as a small popover) and Close.
  - Bottom-left "Team 1" and the status (Ready / Unsaved changes); one team only, no rename, no presets. Bottom-centre
    "n / 3 Slots Filled" with a thin bar. Bottom-right Quick Setup and Deploy.
  - Bottom roster tray with Characters and Sidekicks tabs, Sort and filter. Cards show portrait, name, cruise, rarity
    marker, equipped marker, and in the top-right corner the character's relic emblem (diamond) and Sidekick icon
    (circle), apart from each other and clear of the face. Hover, tap or gamepad focus on an icon shows its name, rarity
    and effect. Sidekick icons on Team Setup cards use the drawn portraits (adds Team Setup to the 4.36 portrait list).
  - Staged draft: edits are a local draft; Deploy sends one `SetTeam`. The saved Team stays the truth until Deploy.
    Closing with an undeployed draft asks Deploy or Discard; an unchanged draft just closes. Deploy plays the three-altar
    activation and closes the page.
    Owner 2026-11-17 (after the rules audit): opening another page over an undeployed draft asks Deploy or Discard
    first, as closing does; if the saved Team changes while the page is open (a Deploy elsewhere), an untouched draft
    takes the new saved Team and an edited draft stays as it is.
  - Quick Setup fills the draft's empty slots with the owned characters with the highest cruise, ties to the higher rarity,
    never a duplicate; the server picks them (replaces "the Best team button (left out: needs a rule)", 4.40).
  - On the Sidekicks tab, picking a Sidekick and then a placed member equips it at once through the existing Sidekick equip
    (not part of the draft). Relics are inspect-only here; equipping relics stays in Items.
- Hanging-scroll look (owner 2026-11-19). The owner picked, from the round-2 drafts
  (https://claude.ai/artifact/VGWPRegzUqHKEJDNr74scm), R3 "Enso and seals" for Summon and T2 "Ledger scroll" for Team
  Setup, both in the Sumi ink skin, type pairing P5 and the brush title. This replaces the layouts above where they
  differ; behaviour, controls, server rules, the staged draft and the shared transition stay. Every size, timing and
  colour here is **proposed**.
  - Kit: a mounted hanging scroll: cord and hook from the top edge, black lacquer top rod, grey linen top mount with two
    hanging strips, a thin grey rule, white washi paper, a grey bottom mount, black roller with dark end caps. Paper ink
    near-black, accent vermilion (#C8302C). Body text Titillium Web; headings and button labels Permanent Marker. The
    titles "Summon" and "Team" are a baked brush wordmark image, each with a vertical vermilion kanji (召喚, 編成). Kanji
    are decoration only; every label stays English.
  - Motion: on open the scroll drops in (0.22 s), unrolls (0.5 s from 0.12 s, the roller travelling down), its text inks
    in from 0.5 s and the other controls rise from 0.48 s; close rolls it up in reverse in 0.3 s. It runs inside the
    shared Sakura transition. Reduced effects: a fade only.
  - Summon (R3): the scroll on the left holds the wordmark, the banner name and rotation, the featured Mythic's drawn
    portrait inside a brushed enso ring with the rotation timer as a red seal, its name and rate, the rate of each rarity,
    both pity counters, and the Details and Auto Sell links. Adds the Summon page's featured unit to the 4.36 portrait
    list. The three summons are red hanko seals at the bottom right: 十 Many 500, 一 Once 50 (largest, centre), 自 Auto;
    a press scales to 0.94 in 0.12 s. The gem balance sits on a paper slip above them. Top right: Close, and under it the
    gem packs the page sells, as hanging burgundy tags with pink rims (the owner's one change to R3).
  - Summon 1:1 reference (owner 2026-11-19: "Set this reference image for 1-1 redesign or implementation of summon
    screen. Current summon screen is close to reference but make it 1-1"; image `assets/ui/summon_ref/owner_reference_2026-11-19.png`).
    The page matches that image; where it differs from the R3 lines above, the image wins. Layout, kit, motion, controls,
    costs, odds, pity and server rules are unchanged. Differences from the R3 build: the rotation timer is a larger red
    seal ("Ends in" over the time) at the enso's lower right; the featured rate sits in a red brush pill in white
    ("Mythic, 0.5%"); under a thin rule the rarity rates and the pity counters are two columns split by a thin vertical
    rule, the counters labelled "Legendary Pity" and "Mythic Pity", each with its bar; Details, Auto Sell and Info are
    three outlined paper buttons in the brush face (Details with a vermilion rim and a small red 選 seal at its corner),
    replacing the links; the three summon buttons are equal cream paper tiles with a brown rim, a dark ink glyph
    (+ Many, - Once, 自 Auto), the label, and the cost or "until stop" (replaces the red hanko seals and the larger Once);
    the gem packs are burgundy cards with pink rims hung on one cord from the top right, each with gem art at its left,
    the pack name, "+1K Gems" / "+2.5K Gems", the Robux price in gold and a cream Buy pill; More shows a chest of gems and
    a cream arrow pill; on the stage the names are white with a dark outline, rarities in their colour with a dark
    outline, and the centre's "Featured!" sits with a star in a dark red pill above the Mythic's name; the two
    Legendaries stand Beroo left, Ryuuk right as drawn. Sizes and colours are **proposed** within the image's look.
    Owner approved the built page from the Studio capture on 2026-11-20 ("summon page looks good to me for now, can mark
    as approved"): parchment scroll skin edge to edge with brown wood rods and leather strips, Kalam Bold on the paper
    buttons and pack titles, equal wood-plank summon tiles, burgundy pack cards on a red beaded cord. The More card's
    chest of gems stays a gem cluster until a chest image is uploaded (**open question**).
  - Team Setup (T2): one tall scroll on the left is the team ledger: wordmark, "Team 1" and its status, n / 3, three
    numbered rows (seal 一 二 三, portrait, name, rarity, cruise, relic and Sidekick icons with their tooltips; the picked
    row has a cyan bar), Team Bonus with View (opens the popover), and on its bottom mount Quick Setup and Deploy. The
    stage view shifts right so the three altars stand beside the scroll. Each altar carries a numbered seal (the picked
    one glows cyan) instead of the SLOT label and the name line; an empty altar keeps "+" and "Add Character". The roster
    is a horizontal handscroll along the bottom, right of the ledger, with the Characters and Sidekicks tabs, Sort and
    search at its left end; cards are paper cards with portrait, name, rarity strip, the team-slot seal, and the relic
    and Sidekick icons as before. Close at the top right. The top-centre slot dots go (the ledger shows the slots).

- Team Select night dojo (owner 2026-11-19/20; replaces T2 "Ledger scroll" where they differ, and in the base Team Setup bullet above
  it replaces the blossom-shrine backdrop, the pink / cyan light columns (a soft red-pink aura behind the centre member
  instead), the equal one-slab altars (pink top, cyan rim, sakura emblem) and the diamond / circle relic and Sidekick
  icons (square icons as drawn); the plaza Team altar keeps its slab until the owner rules on it (**open question**; answered 2026-11-30 by 4.43 "Sakura Dojo Hub" items 6 and 9, S3);
  approved from the Studio captures
  https://claude.ai/artifact/16AdtJyLjWfV8AUwD2mo4D on 2026-11-20). Reference: the owner's Team Select image (in
  assets/ui/team_dojo/drafts and the review pages). Sizes, offsets and timings are **proposed**; the look is fixed.
  - Backdrop: the night-dojo plate (assets/ui/team_dojo, `rbxassetid://84852553726102`), floor vanishing point (1089, 242)
    on 1920x1080. Stage: one ViewportFrame camera matched to it (level, 6.52 studs up, focal 1870 px). Altars: two-tier
    octagons in dark lacquered wood with gold trim, a flat face to the camera, a glowing gold-orange ring on top. Slot 1
    centre X 0 depth 35.1 (r 5.9/4.9, h 1.42, scale 1.0); slots 2 and 3 at X -9.37 / 10.26, depth 47.5 (r 3.5/3.1,
    h 0.60, scale 0.905), turned 11 deg / -12 deg toward the camera.
  - Members: the real character models in an idle stance (legs out 13 deg, arms out 15/19 deg and forward 8/14 deg,
    3 deg lean, head tilt 2.5 deg) with breathing on top (3.4 s sine; torso Y +2.2 %, Z +3 %, rise 0.035; shoulders
    rise 0.05 and roll 2 deg; head nod 2 deg; sway 0.46 deg over two breaths; slots offset 1.12 s and 2.24 s).
  - UI (Makimono layout, Summon parchment look): header bar, left parchment scroll (Team 1 row, Team Status, Team
    Members, Team Bonus with the preset name in a red brush pill, Quick Setup, Deploy), nameplates in dark lacquer with
    gold (centre pink with a star) over each member, the "1 Selected" plate and 2 / 3 badges on the altars, pink ring
    arrows on the ellipse centred (1102, 442) 555 x 149, nav arrows, Characters / Sidekicks tabs, Search, Sort, and the
    roster handscroll of parchment cards. Drawn icons from assets/ui/team_icons.
  - **Open questions** (the look shows them; behaviour unchanged until the owner rules): the Team 1 dropdown and pencil
    (one team, no rename today); cruise shown where the reference shows Lv. and Power; Team Bonus shows only the
    4.8 series / preset bonus; what the ‹ › nav arrows do (the approved captures show the reference's fixed order,
    slot 1 in the centre); how a picked altar shows now that the rings are gold-orange (until ruled, the picked slot keeps
    the "Selected" plate and a brighter ring); the plaza Team altar's look (answered 2026-11-30 by 4.43 "Sakura Dojo Hub" items 6 and 9, S3).

### 4.46 Scroll Dojo look, game-wide (owner 2026-11-20)
Owner brief 2026-11-20: a full redesign of every current GUI, taking its look from the Summon and Team Select pages
(scroll, dojo, sakura), with a scroll that opens from the middle out to the left and right. Reference screenshots go to
the owner before any build. Spec: `docs/UI_SCROLL_SPEC.md`. Every size, timing and colour here is **proposed**.
- Summon (4.45) and Team Select (4.45 "Team Select night dojo") are the style source only: their pages, layouts and
  motion do not change.
- Scope: every panel and popup (Index, Items, Shop, Market, Quests and Daily, Rebirth, Stats, Settings, Tracks, Duel, starter choice, item menu and its confirms, gift and slot pickers, Auto Sell and Details, the loser card,
  toasts and banners) and the boss event UI (Bosses panel, rewards popup, event HUD). The always-on HUD (buttons,
  counters and bars) was in scope as option A (owner 2026-11-23: reverted, "too blocky and cluttered"; owner 2026-11-24: out): it keeps its look from before this
  redesign ("HUD look" below). Not in scope (owner 2026-11-20): the Upgrades tree keeps today's look,
  full-screen layout and open motion.
- Look: the Summon parchment kit on a horizontal handscroll (makimono): parchment paper, brown wood rollers at the left
  and right ends with dark caps, leather edge strips, brush wordmark titles with a vertical vermilion kanji (decoration
  only, every label stays English), red brush pills for highlights, vermilion hanko seals as badges, cream wood tiles
  and outlined paper buttons for actions, burgundy cards with pink rims for paid offers, dark lacquer plates with gold
  for names, sakura blossoms as accents. Fonts Roblox can load: Permanent Marker titles, Kalam Bold buttons, Titillium
  Web body. Drawn portraits stay in every character and Sidekick card (4.36).
- Open: the panel unrolls from its centre. Both wooden rollers start together at the middle and travel out to the left
  and right edges while the paper widens behind them (about 0.45 s, ease out). Content inks in as the paper reaches it;
  each control is live as soon as it shows, so no input waits on the motion (meets 4.20's input rule). Close rolls the
  paper back to the middle (about 0.25 s). Reduced effects (UiMotion): a short fade, no roll. Replaces 4.20's panel
  open and close (scale 0.9 to 1 and 0.95) for every redesigned panel and popup. The 35% world dim (4.42) stays.
- Kept from 4.42: the 1200 x 620 band and its fit between the HUD columns, the spacing grid, list counts in the footer,
  the scroll-list fade rule. Replaced from 4.42: the AnimeSkin art, the slanted strip header and the GothamSSm heavy
  italic type, for every redesigned GUI.
- Per-GUI layouts (owner approved the references 2026-11-20, https://claude.ai/artifact/QBw9E424FXKxbjNo76eKRe,
  frames in `assets/ui/scroll_redesign/drafts/`). Each panel keeps the game's own tabs, buttons and content; only the
  look changes. Numbers in the frames are placeholders.
  - Index: Characters tab; locked entries as silhouettes; count on the footer plate. Phone: same parts, 5 columns; every
    panel follows the same phone rules.
  - Items: team marker, copies, studs/s, Sidekick and Relic names; Sell spares on the footer row; the panel is 50 px
    taller to fit two rows (**proposed**).
  - Shop: the one long list laid out in three columns: Gamepasses; Potions and the bundle; Server Luck and Codes. Paid
    offers are burgundy cards with pink rims. Potions keep the game's own art (the drafts' bottles are stand-ins).
  - Market: Trails tab, grid left, detail card right, the picked item stamped with a seal.
  - Quests: ready, in progress and claimed rows; a claimed row gets a seal; a thin progress bar per row.
  - Daily rewards: 7 days; claimed days get a seal; today glows vermilion. After Day 7 the streak starts again at Day 1
    the next day, so an unbroken streak cycles Days 1 to 7; a missed day also restarts at Day 1 (ECON-01) (owner 2026-11-30, approved as recommended).
  - Rebirth, Stats, Settings (lacquer ON / OFF switches) and the Settings Profile tab.
  - Tracks: one scrolling list of long track cards with the road shots. Duel pick and invite.
  - Popups are small handscrolls with the same header: starter choice (no close button, as today), item menu and sell
    confirm, gift and slot pickers, Auto Sell and roll odds. Toasts and banners use paper slips, lacquer plates and
    brush pills, no scroll: checkpoint bonus, biome welcome, team toast, VS banner, loser card, roll toast.
  - Boss event UI: Bosses panel (live boss with rewards, the others dimmed with "Not this time"), rewards popup, boss
    invite, in-event HUD (boss HP bar, status icons, Leave, dodge bar, team row; side columns hidden as 4.40 says).
  - HUD option A "wood plaques" (reverted, owner 2026-11-23; **withdrawn**, owner 2026-11-24; history only, "HUD look" below is the rule): cream
    wood tiles with brush labels, vermilion key-letter seals, lacquer counters for Money and Gems, a lacquer and gold
    team row (owner 2026-11-22: circles and slanted arc kept) and a wooden Turbo bar with a vermilion fill.
    Its code (`Client/HudPlaque`) is removed (main PR #29).
  - The kanji and short sub lines under each title stay (decoration only).
- **HUD look** (owner 2026-11-24, latest ruling of that day: "revert HUD to world 1 hud or old hud. not scrol hud.
  Scroll Gui can stay."; the reading is the orchestrator's: the old look in World 1 and World 2 alike): the always-on
  HUD keeps its look from before this redesign (main at `6a36029^1`, before option A) in both worlds: the 4.40 Tab tilt
  icons with white outlined labels and key letters and no tile frame, dark round top-right pills, Money and Gems as
  gradient numbers with no plate (4.40 no-box rule, blue Gems), the Turbo bar's generated look (not the 2026-11-22
  wooden bar), dark team circles with the team ring and dark plates for the team bonus badge and info card. It covers
  the left and right columns, the Auto / Upgrade pair, Daily, Market and Settings, the Bosses and Team second column,
  Money and Gems, the Turbo bar, the team minibar and the World label (4.47; added after the redesign, so it takes
  the old pills' dark round pill). Every panel, page, popup, toast and banner and the boss event UI (its in-event HUD
  included) keep the Scroll Dojo look. Positions, sizes, key letters, badges and behaviour do not change (4.40,
  `HUD_LAYOUT_SPEC`). No switch: `Client/HudPlaque` is removed (main PR #29). This withdraws HUD option A and agrees with the
  owner's 2026-11-23 verdict on it, "too blocky and cluttered" (PR #29, as the orchestrator reports it).
- Display only: the server decides every number, cost and claim, as before.

### 4.47 World 2 (owner 2026-11-23)
- World 2 is a **separate place** in the same universe, built from the same source tree (`world2.project.json` adds
  `ReplicatedStorage.WorldId = 2`; `Shared/WorldConfig`). Spec: `docs/WORLD2_SPEC.md`.
- Gate: a World 2 gate stands in the World 1 spawn plaza. It is **locked for everyone** for now ("COMING SOON"); admins
  travel with `/world2` and back with `/world1`. Opening rule (owner 2026-11-24, confirmed): World 1 Track 10 beaten and rebirth >= 5,
  no Money cost, nothing resets.
- Shared across worlds: Money, Gems, Rebirth, stat points, Index, Copies, Sidekicks, Relics, passes. Per world: `BestTrack`,
  `Checkpoint`, `RaceBestTimes` (World 2 saves them under `Worlds.W2`; World 1's layout is unchanged) and the team.
- 10 tracks, one per new series first, then classic arcs: Frieren, Solo Levelup, One Punch, Dandadan, Kaiju No. 8,
  Saw Man (owner 2026-11-25: Tracks 1 and 6 swapped), then Solo Levelup, One Punch, Frieren, Saw Man (names and enemies **proposed**, `WORLD2_SPEC`). Routes follow
  `WORLD2_SPEC` "World 2 track layout" (owner 2026-11-26: a wider World 2 layout); biomes are new.
- World 2 spawn plaza (owner 2026-11-24: "rift shrine approved"): "Rift Shrine": World 1's plaza layout, footprint,
  spawn and services unchanged; dusk sky; cyber accents and the plaza sky loop cyan (since 4.43 "Hub layout H1" the outline track's cyan) instead of World 1's colour; a
  generic dimensional rift (a swirling blue-violet disc in a ring of floating stones, not any show's gate design)
  standing above and beyond the torii on its view axis (beyond the pagoda gate from 2026-11-30, 4.43 "Sakura Dojo Hub" item 11); five floating rock islands outside the plaza edge; the return
  gate to World 1 at hub-local (194, -176) (moved 2026-11-29 by the owner's spawn L5, 4.43: hub-local (78, 30); moved 2026-11-30 by the owner's hub layout H1, 4.43: hub-local (47.49, -77.30), on the right; replaced 2026-11-30 by 4.43 "Sakura Dojo Hub" items 1 and 11: the World Portal's ahead-right terrace). Concepts: `assets/world2_draft/plaza/` (B chosen by the owner over A
  Moonlit Dojo, which the coordinator had built first, and C Ember Dojo). Colours and light levels are
  **placeholders**.
- Blender first (owner 2026-11-23): every World 2 track and asset is made and rendered in Blender
  (`tools/blender/world2`) and approved by the owner before it goes in the game.
- Speed: one rarity cruise table serves both worlds (`RaceConfig.RARITY_BASE`) with a per-world carry factor: World 1
  characters run at x0.1 in World 2 (`CARRY_CRUISE`, **proposed**); the studs/s band stays World 1's (48-800). World 2 adds
  the Eternal rarity (cruise 780, fixed: owner-approved 2026-11-24 in "Cast in game" below) (W2-06, W2-07) (owner 2026-11-30, approved as recommended).
- **World 2's UI is World 1's** (owner 2026-11-24: "UI and GUI should stay exactly the same with world 1 with the
  exception of a 4th team slot"; the exception is gone, owner 2026-11-26: "Remove 4th team slot mechanic (this includes
  fixing ui and everything that is related to 4 members"): the two worlds share one look, HUD and panels alike, the
  Team panel, the TeamHud row and the boss team included (3 slots in both). *Replaced 2026-11-26: "What differs in
  World 2 is the fourth team slot (Team panel, TeamHud row, boss team)" (2026-11-24).* The World 2 welcome popup and
  the Awakening bar exist only in World 2 and stay (owner 2026-11-25, "keep awakening bar and welcome popup"). Which look the HUD has is
  4.46 "HUD look" (owner's latest ruling of 2026-11-24): the old HUD, in both worlds.
- Arriving in World 2 resets nothing (owner 2026-11-24: "world 2 should not reset character so they dont need to go
  through tutorial again or choose starter"): a first entry keeps the World 1 team as World 2's first team (changed there
  freely afterwards; a World 2 team that holds only the placeholder starter counts as none, **proposed**), and World 2
  never opens the starter choice (4.21), the roll tutorial or the first-join flow (4.24). A save that owns no character
  runs as the placeholder starter there.
- **Team of 3 in World 2** (owner 2026-11-26: "Remove 4th team slot mechanic"): World 2's Team has 3 slots, exactly as
  World 1's; 4.2 and 4.8 hold unchanged in both worlds (a bonus needs a full team of 3). *Replaced 2026-11-26: "World 2
  only: a team of 4 (slot 4 unlocked on first entry; this amends 4.2 and 4.8 for World 2: bonuses need any 3 matching
  members)" (2026-11-23/24).* A save whose World 2 Team holds 4 loses nothing: it loads as its first 3 owned members
  and the 4th stays owned, in the Bag, with its Copies, stars and gear (migration rule: `WORLD2_SPEC` "Save").
- World 2 only: **Awakening** (duplicate Copies buy up to 5 stars per character; owner 2026-11-24: each star gives +3% cruise and
  +3% stamina, so +15% of each at 5 stars; star costs 1, 2, 4, 8, 16 Copies are **placeholders**).
- World 2 rewards (owner 2026-11-24): first-clear Gems pay again on World 2 tracks (they are new tracks); World 2
  tracks pay more Money than World 1: Track N pays World 1 Track 10's Money times a growing multiplier (x2 per track
  step is a **placeholder**).
- World awareness (**proposed**, `WORLD2_SPEC` "World HUD and welcome"): a small "World N" label on the HUD, a
  "Travelling to World N..." toast while a trip runs, and a one-time World 2 welcome popup (new summon pool,
  the return gate), given once per save (`Worlds.W2.Welcomed`).
- World 2 HUD look: the same as World 1's, the old HUD of 4.46 "HUD look" (owner 2026-11-24: "revert HUD to world 1
  hud or old hud. not scrol hud. Scroll Gui can stay."; the orchestrator reads it as both worlds). History of that
  day: first "edit world2 ui to be old hud instead of scroll hud, gui can stay" (old HUD in World 2 only,
  `HudPlaque.Old = WorldConfig.Id == 2`), then the "World 2's UI is World 1's" ruling above (option A in both), then
  this one. Panels, pages, popups, toasts, banners and the boss event UI keep the Scroll Dojo look in both worlds.
- Boss events in World 2 (owner 2026-11-24): World 1's boss events run in World 2 unchanged (except the sky arena's height, World 2 about 2,330, owner 2026-11-27), with a team of 3 as in
  World 1 (owner 2026-11-26; *replaced: "with the World 2 team of 4"*); no World 2 bosses yet. Unchanged includes damage and
  lap speed: inside a boss event a World 1 character uses its full cruise, not the x0.1 carry (W2-01) (owner 2026-11-30, approved as recommended).
- Roster: Saw Man and Solo Levelup (the 12, owner 2026-11-05), Void Saitamo, and full casts for One Punch, Dandadan,
  Kaiju No. 8 and Frieren (owner 2026-11-23). World 2 rolls only World 2 characters.
- Cast and Sidekicks (owner 2026-11-23): the full World 2 cast and a new 12-Sidekick set are drafted as models and digital art
  for owner approval; list, names and rarities **proposed** in `docs/WORLD2_CAST.md`.
  Looks of all 42 approved by the owner 2026-11-23; names and rarities stay **proposed**.
- Cast in game (owner 2026-11-24: "complete full run until everything is ingame, world2 should have this as their set
  sidekick gacha rotation. I preapprive all decisions". Then, answering in session the same day, the owner approved:
  the names and ids as final, the uploads, the model-loading rule, full cruise in World 1, the starters' exemption, no Secrets,
  shared pity, the per-world Index, the Day 7 cap, the Eternal numbers, the Sidekick attack poses. Other numbers **proposed**):
  - World 2 rolls only its 43 characters (12 Saw Man / Solo Levelup, Void Saitamo, 21 heroes, 9 rollable villains; Makina
    is one of the 12). Its Common catch-all is Mumon Rider. World 1's pool and odds do not change. Details lists the odds of
    the place the player is in, summing to 100% (section 6).
  - Rarity Eternal, above Secret, World 2 only: cruise 780, stamina 32 s, roll hold 5 s, sells for 25,000 (fixed, owner-approved 2026-11-24; W2-07, owner 2026-11-30, approved as recommended). World 2 has no Secret
    characters. Eternal odds are at most 1 in 9e18 (owner 2026-11-24), the
    RarestCharacter board's cap; each Eternal has its own odds.
  - A World 1 character (Saitamo included) runs at x0.1 of its final cruise in World 2. The starter and the starter picks
    run the same in both worlds, so an empty World 2 team is never stuck. World 2 characters run in World 1 at full cruise.
  - The Index lists its own world's characters and summon Sidekicks. Discoveries, stat points, Copies, the bag and
    worn gear stay shared, and every owned character or Sidekick of the other world still shows in the Bag and the Team.
  - Series names: Dandadun, Kaijo No. 8 and Frierin replace the real titles Dandadan, Kaiju No. 8 and Frieren (section 5).
  - World 2's enemies are the rollable villains (Track 10: Makina).
  - Daily login Day 7 in World 2 gives its rarest unowned character up to Legendary (owner 2026-11-24). World 1's Day 7 is unchanged.
  - Models (owner 2026-11-24): a server loads only its own world's character and Sidekick models at start, plus those every world
    shows; another world's model loads when a player in the server owns it or a rig wears it.
  - World 2's Sidekicks are its own set of 12 with its own rotation, World 1's never mix in; featured Mythic Belleon.
    Numbers are World 1's row of the same rarity. Pity counts stay shared.

### 4.48 Plaza portal motion (owner 2026-11-29)
Owner's request (2026-11-29): moving shards round the World Portal, the Boss Gate and Race Start. Picks (owner 2026-11-29,
approval page https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss, "portals: tidal3, gyro, gyre3 / closed gyre2; ... budgets yes",
and four follow-up answers the same day). Display only: no prompt, lock rule, destination, boss rule or reward changes.
Spec: `docs/PORTAL_MOTION_SPEC.md`; drafts `docs/PORTAL_MOTION_DRAFT.md`.
- **Picks** (owner 2026-11-29): World Portal `tidal3` "Tidal Crown" (seven crystal leaves round the arch and two crossing rings
  of stones and crystals over the roof, on one tide); Race Start `gyro` "Starter Gyro" (three nested rings of arc shards that
  tumble, lock into one eye and let go; it replaces the 14-bar scanning ring of the cyber accents, 4.24); Boss Gate `gyre3`
  "Thorn Gyre" for the open gate and the change, with `gyre2`'s closed gate.
- **Boss Gate closed** (owner 2026-11-29, "closed gyre2"): the closed gate stays bare, the approved draft "as it was" (WORLD_REDESIGN_SPEC
  4.2): no thorn, stone, rim or plate is added, the seal and chains do not move, and only `gyre2`'s seam glow beats on the doors'
  meeting edge. The thorns and small stones do not exist while it is closed.
- **Boss Gate change** (owner 2026-11-29, "gyre3" and "Swinging doors"): `gyre3`'s charge-in (the thorns and small stones push out
  of the doors' seam, growing and trembling) and burst (the seal breaks, one ring of light, sparks, the thorns blown out to the
  open ring). The doors swing back and the fire grows from the sill: the open mesh is uploaded again in parts (body, two door
  leaves, fire) so they can move. The change never fills the screen.
- **Closed-form motion** (owner 2026-11-29): no physics. Every moving piece's place, turn, size and glow is a formula of the clock
  (and of the Boss Gate's seconds since it opened), replayed on the client from the motion sheets; the loops repeat exactly. The
  server decides nothing about it. The approved gate meshes are not edited apart from the Boss Gate's open mesh split above.
- **Plaza effect budget** (owner 2026-11-29, "budgets yes"; fixed): the plaza's portal motion, all three landmarks together, is at
  most 81 moving pieces and 16 particle emitters. Pieces cut from existing gate meshes (the Boss Gate's leaves and fire) count apart.
  Other limits in the spec are **proposed**.
- **Reduced Motion** (owner 2026-11-29, "Slow drift"): with Roblox Reduced Motion on, each portal keeps its still composition and
  drifts slowly: no piece faster than about 2 studs/s, no pulse, flash, ripple, tide, heartbeat, lock, dart, flame or ember. The
  Boss Gate still changes state, as a plain short move with no charge, burst or ring.
- **REDUCED EFFECTS** (owner 2026-11-29, "follow the toggle"): the game's Effects setting (`ReduceEffects`) turns every portal
  emitter off; the moving pieces stay.
- **Locked World Portal** (owner 2026-11-30, "Full motion, locked tint"): a locked portal plays the full `tidal3` loop (its
  emitters off since the next ruling, owner 2026-11-30), with the gate's existing locked look on top (dimmer rift, lock sign), so World 1 still sees moving shards. It
  replaces the drafted "dormant" (the Reduced sheet, no emitters). Reduced Motion and REDUCED EFFECTS apply as above.
- **World gates' particles and shards** (owner 2026-11-30: "if world 2 gate is closed, then particles floating around it should
  be closed as well"; then "in world 2, gate back to world 1, particles are supposed to be blue instead of purple. World 1 gate
  to world 2 is closed for players that havnt unlocked it yet but also the particles are closed off too. Downsize HEAVILY,
  make the shards small shards that float like little particles instead of giant floating shards"; then "75% downsize"):
  - World 1's gate to World 2 is closed for a player who has not unlocked World 2 (the gate locked, or the 4.47 opening rule
    not met by that player). While it is closed for them, every particle emitter of that gate is off (no new particles,
    the ones out fade; nothing is removed); once it opens for them they turn on at once, live. The shards keep their full
    motion and the locked tint (the ruling above stands). REDUCED EFFECTS and Reduced Motion still turn them off as well.
  - World 2's gate back to World 1: its particles and its shards are blue instead of purple (the World 1 return gate's
    palette, colours **proposed**).
  - Both world gates: the floating shards are 0.25 of their old size (owner "75% downsize"), small shards that drift like
    little particles; their paths and counts stay, their bob is cut with their size (**proposed**), and the gate's
    particles are about half their old size (**proposed**). The Boss Gate and Race Start are unchanged.

### 4.49 Duels and weather (carried over from IVS; rulings owner 2026-11-30, approved as recommended)
- Duel numbers are the shipped `DuelConfig` values (no stake; request cooldown 10 s, track pick 15 s, invite 15 s,
  countdown 3 s, race timeout 180 s; **placeholders**), to be written into `docs/DUEL_SPEC.md` from the code for review
  (ECON-13) (owner 2026-11-30, approved as recommended).
- While a requester picks a track, only the requester is busy: the target stays free for other requests and is held
  only once the invite is sent (S-08) (owner 2026-11-30, approved as recommended).
- A pick whose target is already held by another duel cancels the request with "Busy" (owner 2026-11-30).
- A target who leaves while being picked cancels the request quietly: the picker closes, with no message (owner 2026-11-30).
- Closing the track picker without a pick (X, Escape or another panel) cancels the request at once (U05) (owner 2026-11-30, approved as recommended).
- A forfeit before the release (leaving, Stop or Auto off before or during the countdown) ends the duel with no win
  for anyone; a forfeit after the release still gives the other player the win (S-09) (owner 2026-11-30, approved as recommended).
- Weather numbers are the shipped `WeatherConfig` values (a pick every 15 minutes lasting 3 minutes, 5 events at equal
  chance; Rain Luck x2; Night Race Money x2 and NPC speed x1.25; Gold Rush Money x3; Aurora Luck x1.5 and Money x1.5;
  **placeholders**), to be written into `docs/WEATHER_EVENTS_SPEC.md` from the code for review (ECON-13) (owner 2026-11-30, approved as recommended).
- Night Race cap (CORE-02, ECON-02) (owner 2026-11-30, approved as recommended): weather never lifts an enemy to `MAX_CRUISE` or above (4.13):
  after the weather multiplier an enemy's speed is capped at `MAX_CRUISE - 1` (799 studs/s, **proposed**), so a team
  at 800 can still win Track 10 during a Night Race.

## 5. Characters and intellectual property (owner 2026-10-28)

- Characters are **based on real anime characters with tweaked names** (parody look-alikes), e.g. "Narito" for a
  well-known ninja hero. Each Series is a tweaked-name take on a real anime, and its preset trio is that anime's famous
  team.
- Risk accepted by the owner: rightsholders can still file DMCA takedowns against derivative characters, which removes
  the game (`docs/RESEARCH.md` section 2).
- Safeguards (owner-approved 2026-10-28):
  - Never use an official character name, series title, logo, sound, voice line or ripped model / texture. Character
    art is made in-house. World art, VFX and audio are made in-house or taken from free Roblox Creator Store assets
    (owner 2026-10-30): free only, no anime IP in them (no fan-made character models, show symbols or ripped
    assets), every script stripped, each id and its creator logged in the biome asset ledger.
  - Real character or series names never appear in the game title, description, thumbnails, icons, badges or
    developer product names.
  - Keep one list of every parody and its source (`docs/CHARACTER_GACHA_SPEC.md`) so a takedown can be answered by
    renaming / reskinning one character fast; character `Id`s never contain the real name, so a rename never touches
    saves.
  - Series initials in `Id`s and asset display names (`mha_`, `db_`, `ds_`, `jk_`) are allowed (owner 2026-11-03).
  - World 2 ids kept (CORE-04) (owner 2026-11-30, approved as recommended): the 34 World 2 ids that hold a word of a real name (character ids
    `kaiju_*`, `punch_*`, `solo_*`, `saw_*`, `dan_granny`; series ids `kaiju`, `punch`, `solo`, `saw`) stay as they are,
    because ids are permanent save keys: nothing is renamed and no save migration runs. A takedown changes the display
    name and art only. New ids follow the rules above.
- Signature marks (owner 2026-11-03): a character's headband plate, crest, cloak pattern or emblem is modelled in-house;
  its shape follows the Marks rule below. Official logos and ripped art stay banned (first safeguard). Each mark is
  listed in `docs/CHARACTER_ART_REFERENCES.md` and checked by the rules auditor. The owner accepts the higher takedown
  risk.
- Art style (owner 2026-11-03): characters use Roblox avatar proportions and rendering (blocky R15 body, flat face, big
  mesh hair), inspired by anime Roblox games such as Anime Adventures, with no art copied from those games. Every
  character must be distinctly recognisable as its source character.
- Art direction (owner 2026-11-03): close to the original character design, not cute: small sharp faces, drawn clothing
  and muscle lines. The owner accepts the takedown risk of the closer likeness. Models stay in-house; no ripped art.
- Target look (owner 2026-11-03; overrides the art style and art direction bullets above where they differ): chunky
  blocky Roblox-like 3D figures with no ink outline, hard facets on every mesh and soft shading painted into the
  texture. Head about 1/3 of body height (proposed), faceted angular hair, real 3D clothes (baggy trousers, boots, cuffs,
  belts), chunky blocky limbs, hands plain smooth blocks with no fingers, models downsized to 0.8 scale (0.8 proposed;
  `RunnerFactory.SCALE`, every rig). Models stay hand-built in-house; the reference image is look-only and never ships.
- Marks (owner 2026-11-03; overrides the Likeness and Unique assets bullets on this point): logos and symbols get small changes (emblems, clan marks, plate marks, glyphs, badges, symbol tattoos and earrings): same place, size and colours, a clearly different shape. The overall design stays the same. Scars, clothes, hair and faces are not marks.
- Likeness (owner 2026-11-03): designs match the source characters; only the display name differs. Models are still made
  in-house, no ripped art. The owner accepts the takedown risk: a tweaked name is not a license.
- Unique assets (owner 2026-11-03): all 30 characters get their own painted texture and their own hair, drawn as close
  to 1-1 with the original design as possible. No shared hairstyles. Drawn and modelled in-house only: no ripped models,
  textures or image files. Display names stay tweaked (first bullet of this section).

## 6. Monetization rules (fixed; Roblox paid random items policy, updated 2026-08-19)

- Free auto-spins stay the main source of characters.
- Any spin bought with Robux, or with a currency bought with Robux, shows every outcome with its odds as a percentage
  (summing to exactly 100%) before purchase, behind a button labelled "Info" or "Details" (not a bare icon).
- Paid luck boosts and any pity system show the updated odds while active. The roll view and the luck Shop cards have a "Details" button listing every outcome as a percentage at the player's current luck (owner 2026-11-04). Sidekick summons (Gems) list their odds per rarity, each rarity summed, the Secret first, as SIDEKICK_SPEC Details says (owner 2026-11-20), with every Sidekick on the current banner listed under its rarity at its own rate, so every outcome shows (owner 2026-11-20).
- Odds format (U23) (owner 2026-11-30, approved as recommended): the odds of an outcome are written as a percentage wherever they are listed (Details,
  the summon page's rates, the Featured Banner), through one shared formatter at Details' precision, so one outcome
  reads the same text on every surface; a list is rounded so it sums to exactly 100%. The "1 in N" text on Index tiles
  stays (`MONETIZATION_SPEC`).
- Pity odds on every surface (owner 2026-11-30, "Both show pity odds"): while a player's pity tier is due (the next summon
  is guaranteed, `SidekickConfig.DueTier`), the summon page and the summon Details panel both show the boosted pity odds
  the player actually rolls at (the due tier 100%, split evenly over its Sidekicks on the banner, every other outcome 0%),
  from one shared function the server's pity roll matches. By the odds format rule above, the Featured Banner reads the
  same. Otherwise every surface shows the rotation's base odds.
- Users flagged by `PolicyService:GetPolicyInfoForPlayerAsync` (`ArePaidRandomItemsRestricted`) get a free earnable
  path to every paid-random item, or see fixed disclosed outcomes; such items are not tradable.

## 7. Technical and data requirements

- Rojo project, Luau, `--!nonstrict`, tabs, same layout as IVS (`src/shared`, `src/server`, `src/client`).
- Save (`PlayerData` VERSION 19; the shipped list is the rule, CORE-11, owner 2026-11-30, approved as recommended): `Money`, `Gems`,
  `BossCredit`, `LastBossTeam`, `Sidekicks`, `CharacterGear`, `SidekickAutoSell`, `SidekickFreeUsed`, `SidekickPity`,
  `SidekickLegendaryPity`, `Relics`, `RelicGear`, `Cars` (sorted owned character ids; the IVS key name stays), `Copies`,
  `Team = { id1, id2, id3 }`, `Equipped`, `Rolls`, `StatAlloc` (incl. `Stamina`), `AutoSell`, `AutoSellChance`, `Upgrades`,
  `BestTrack`, `TurboCount`, `RebirthLevel`, `Boosts` and `ActiveBoosts` (potions), `DailyStreak`, `DailyLast`, the quest
  keys (`QuestDailyKey`, `QuestWeeklyKey`, `QuestDaily`, `QuestWeekly`, `QuestDailyClaimed`, `QuestWeeklyClaimed`),
  `OwnedAuras`, `OwnedTrails`, `SlotItems`, `MoneyEarned`, `DuelWins`, `Receipts`, `Codes`, `Checkpoint`, `RaceBestTimes`,
  `OfflineAt`, `Version`; World 2's own keys under `Worlds.W2` (`BestTrack`, `Checkpoint`, `RaceBestTimes`, `Team`,
  `Equipped`, `Awakening`, `Welcomed`; `WORLD2_SPEC` "Save"); `GiftMailbox` and `GiftReceipts`; the session bookkeeping
  below. `Speed` is no longer written (old saves keep it, never read). (`Showcase`, `WorkshopLevel` and `WorkshopStat` dropped 2026-11-11, 4.43.) Unknown ids are kept. Stamina is never saved. Pass ownership is never saved: Roblox owns it.
  Boss-event fields (owner 2026-11-04): `docs/BOSS_EVENT_SPEC.md`.
  Exact big Money and Gems (owner 2026-11-30, 4.41, no VERSION bump, additive): `MoneyExact` and `GemsExact` (top level, decimal text, the exact balances) beside `Money` and `Gems`, which stay written as their nearest doubles so an older build loads the save from them. A save without the text loads from the numbers as before; a text whose nearest double is not the stored number is ignored. Servers on an older build keep the fields.
  Session bookkeeping (owner 2026-11-29, option a, no VERSION bump; the save is at VERSION 19 today): `SessionSeq` (top level) and `Lock = { ..., Seq }` number each session that takes the lock; a save from an older session that another server has since started is refused. Old saves read `SessionSeq` as 0; servers on an older build keep the field.
- Read-only session (D-09) (owner 2026-11-30, approved as recommended): when the save was written by a newer VERSION than this server's, the player
  plays read-only as before and sees a notice at once that stays until they leave: "This server runs an older version.
  Your progress here will not be saved. Rejoin to play on the latest version." (wording **proposed**).
- No save store (D-10) (owner 2026-11-30, approved as recommended): when the save store cannot be opened at all, the player is kicked with the same
  message as a failed load (`PlayerData.FAIL_KICK`); nobody plays a session that cannot be saved.
- Missing specs (owner 2026-11-30, approved as recommended): `docs/SAVE_SPEC.md`, `docs/LEADERBOARD_SPEC.md` and every other spec the code cites
  that is not in `docs/` (24 names, CORE-05; among them `UPGRADE_TREE_SPEC`, `REBIRTH_SPEC`, `WEATHER_EVENTS_SPEC`,
  `QUESTS_SPEC`, `DUEL_SPEC`, `ADMIN_COMMANDS_SPEC`, `GAMEPASS_SHOP_SPEC`, `OFFLINE_DOUBLE_SPEC`, `SHOP_PURCHASES_SPEC`)
  are written from the code as it is and brought to the owner for review; the citations stay. A gift spec
  (`docs/GIFT_SPEC.md`: pending gifts, the `Open` list and `Released` flag, the 600 s pending timeout, receipts and
  `RECEIPT_DAYS`) is written the same way.
- Performance budgets (owner 2026-11-30, approved as recommended). These are approved budgets, checked by `tools/lune/perf_budget.luau`, the PERF
  groups of `tools/lune/biome_harness.luau` and the Studio perf tests (`docs/audit/2026-11-29/performance.md`):
  - Race route lookup: build cost scales at most x3 when the route doubles, and a partial lookup costs at most 2 ms
    for 200 calls.
  - Late track build: one track at a time, yielding at least once per 200 props, no stretch over 0.1 s without a
    yield (4.25).
  - Terrain: no chunks past the skirt, no build step over 0.05 s without a yield, the whole build at most 45 s
    (`BIOME_ENVIRONMENT_SPEC` 3, "Budget").
  - No one-part Model wrappers around props.
  - `CanTouch` only on WinPads; flat road slabs cast no shadows; at most 3,500 shadow casters within 1,024 studs.
  - Lights: at most 24 within 256 studs and at most 128 within 1,024 studs.
  - World 2 edge haze: at most 3 layers under REDUCED EFFECTS.
  - Streaming hook: a workspace stream-in costs at most 1.5x the same stream with no hook plus 1 ms; a runner beyond
    the streaming radius is posed at most 2 times per 2 s sample.
  - Race route: at most 1 + waypoints / 256 replicated instances per route on each client.
  - Runner effects at most 400 particles per runner; the idle duel tick allocates at most 16 KB per 10,000 ticks; a
    world ships at most 64 KB of the other world's theme modules.
- The server owns stamina, swaps, the race result and every payout. Clients see attributes and remote events only.
- Join size (owner 2026-11-10): large client-only data that a player needs only in a later phase (the boss pose data `BossRagaPoses`, 264 KB, and the Sidekick attack frames `SidekickAttacks`, 255 KB) is not required at join. It loads on the first boss event or summon reveal that needs it. Generated modules keep their tests as their contract. Per boss (owner 2026-11-12, as more bosses are added): each boss's pose data, models and images load only when that boss is needed, never at join: from 2 minutes before its timed event (**proposed** lead; the next boss is named earlier by `BossEventNextBoss`, but its data is not sent then, because anything delivered stays and would be paid by every later joiner), on a paid spawn, at an arena preview, and for a player who joins while its event runs. When a boss's event ends its delivered data is removed again, unless it is the next boss inside the lead, so a later joiner never pays for a boss that is not about to fight (owner's rule: the join cost does not grow with the number of bosses). A boss's data that is not ready when its event starts must not break the event: the player sees the boss as soon as it arrives (**proposed**: a loading sign on the boss's place until then). The Golden King's A3 arena (4.37) is part of his per-boss data under this rule: its meshes and drawn images load and are removed with his other data, never at join (owner 2026-11-29). So are the Elf Mage's arena C and Big Raga's arena B (owner 2026-11-30, 4.37).

## 8. Open questions (owner)

None open here; 4.25 marks its own open question.

## Change log
- 2026-11-30: owner, on the plan page "Sakura Dojo Hub Plan" (https://claude.ai/artifact/WpdRqPkJGjFnSzd1RKhwu7), answering its 10 choices and two follow-ups: both worlds' lobby is rebuilt from the owner's Sakura Dojo Hub reference (4.43 "Sakura Dojo Hub"): leaderboards return as new models with the logic kept (4.16), 3 gamepass pedestals with no figures replace the 4 L5 slots, the prow deck goes, the Summon altar becomes a much wider court behind the spawn built on each world's existing altar, an Items stall opening the Market's Potions tab, a Quests board and a Team merchant stall, many sakura (4.24 Clear plaza), the Boss Gate in both worlds for rebirth 2 (4.37), a round plateau with a natural mountain ring, the runner lane round the new outline, World 2 the same in its Rift look. Then, asked directly by the lead the same day: Boss Gate "Opens Bosses popup" (rebirth 2+ opens the Bosses popup as before, below rebirth 2 a locked message; the Bosses button and the invite keep their rules); cyber accents "Keep, toned to fit" (neon trim on roofs and the pagoda and the drones restyled, stall wall screens dropped, World 2 keeps cyan); pedestals "Face the spawn" (replaces L5's "Face the path" for them; pedestal 1 plain, Saitamo still hidden, no lotus bud); headers "Yes, both" (Items and Quests get service headers, 4.24). Gojio stays World 2 only. Positions proposed until the Blender draft is approved. Same day, on the layout draft page: "Fill the track loop" (the plateau grows left and behind inside Track 1's loop), closer to the reference with many more small sakura bushes and decorations, and the 5 draft picks approved (gate ahead of the pad, natural lower hills, low World Portal terrace, saddle behind the Boss Gate, drafted positions) (4.43 item 9). Later the same day: "you can scrap the locked look for summon altar, players will get denied if ineligible" (4.36, 4.43 item 5). Later: the floor becomes stone brick tiles with visible joints, as in the reference (4.43 item 7). Then the full review of every model, "everything else looks fine to me, approved" (all recommended picks, 4.43 item 9), and altar motion to be drafted like 4.48. Then the altar motion and floor picks, "yes approved all": Summon Surge, altar meshes split for motion, the altar budget, portal-style Reduced Motion and REDUCED EFFECTS, a summon moment to draft, 4 x 2 bricks in rings with paved terrace steps (4.43 item 9). Then four direct answers: summon moment approved, altar trimmed to its budget, World Portal kept whole in the join view, the Boss Gate prompt at rebirth 2+ opens the Bosses popup even with no event (4.43 item 9). Then, asked directly, "Keep it, whole in frame": the World Portal terrace at +34 / 74 and the portal at +34 / 86, whole in the join view, replacing L6's "toward the spawn" (4.43 item 9). 2026-12-01: World Portal option A, "A approved": join camera head 7.0, portal at +26 / 72 turned 10 degrees (4.43 item 9).
- 2026-11-30: owner, "On join only": on joining either world the camera starts behind the player facing Race Start; respawns keep the regular camera (4.12; `docs/CAMERA_SPEC.md` "Join"). Recorded here on 2026-11-30 from CAMERA_SPEC.
- 2026-11-30: owner, on the Big Raga arena B follow-ups, "everything asked is approved": the merged cloud meshes have their own cap of 60,000 triangles outside the 100,000-triangle arena budget (4.37 "Big Raga's sky arena, B"; `docs/BOSS_EVENT_SPEC.md` "Arena"). Recorded here on 2026-11-30 from BOSS_EVENT_SPEC.
- 2026-11-30: owner, on the Elf Mage banner and motif images (`Image_banner`, `Image_motif`), "Use them as they are": the ornament is approved background art, not a show symbol under section 5 (4.37 "Her colosseum, C"). Change-log line added on 2026-11-30; the rule was already in 4.37.
- 2026-11-30: section number only, no rule change: "Duels and weather" is renumbered 4.48 -> 4.49, because main's
  "Plaza portal motion" (owner 2026-11-29) already holds 4.48; every reference to duels or weather now cites 4.49.
- 2026-11-30: owner, answering two duel questions (4.49): a pick whose target is already held by another duel cancels the
  request with "Busy"; a target who leaves while being picked cancels the request quietly (the picker closes, no message).
- 2026-11-30: owner, answered to the lead: "Both show pity odds": while a pity tier is due, the summon page and Details
  both show the boosted pity odds the player rolls at (4.36, 6). Before this, Details showed pity odds and the page base odds.
- 2026-11-30: owner: "approve everything else": every open full-audit item (audit of 2026-11-29) approved with the
  recommended option, recorded where each rule lives and listed in `docs/audit/2026-11-29/rulings-2026-11-30.md`
  (3, 4.5, 4.7, 4.8, 4.13, 4.14, 4.22, 4.25, 4.36, 4.37, 4.41, 4.46, 4.47, 4.49 new, 5, 6, 7).
- 2026-11-30: hub layout H1 follow-up after the lead's Studio check (4.43; lead's choices under the owner's pre-approval, values **proposed**): the World Portal moves from (-71.4, 18.6) to (-70.51, 2.70) and its `tidal3` slab ring from radius 22.5 to 20.3, so the shards stay at least 1 stud inside the floor with a player near; the gate label hangs in front of the roof so it clears the RACE START header in the join view.
- 2026-11-30: hub layout H1 (4.43): the plaza generator sources now produce the H1 tables byte for byte, so the hand-edit exception of WORLD_REDESIGN_SPEC 4.4 is closed (no rule change).
- 2026-11-30: owner, on the hub (4.43 "Hub layout H1", 4.24, 4.47; the World Portal's motion of 4.48 follows the gate): the world gate on the right, the Boss Gate and Summon altar on the left; Market, Shop and Index grouped; the potion merchant removed (potions stay in the Market); the circular sky loop and its posts replaced by a blue outline track round the square floor with the small runners on it. Positions **proposed**; readings recorded in `docs/OWNER_QUESTIONS.md`.
- 2026-11-30: owner, on the L5 pedestal slots (4.43 "Balcony prow" 3, WORLD_REDESIGN_SPEC 4.3): "Face the path". So every slot, and the Saitamo statue on slot 1 when it returns, faces the walkway as drafted, not the spawn (owner 2026-11-30). Recorded here on 2026-11-30 from WORLD_REDESIGN_SPEC 4.3, where it was written first.
- 2026-11-30: owner, answering OWNER_QUESTIONS "Elf Mage arena lights under REDUCED EFFECTS": with REDUCED EFFECTS on, the Elf Mage arena's real lights (8 torches and the pool spot, the 9 Light instances) are also off; with it off they behave as before, including dimming with her strike (4.37 "Her colosseum, C", BOSS_EVENT_SPEC "Colosseum C").
- 2026-11-30: owner, on the approval pages "Elf Mage arena drafts" (https://claude.ai/artifact/SpVv6hreJqLNKkUXWPcsDH) and "Big Raga arena drafts" (https://claude.ai/artifact/3JUuve3xGXFtDnnPMHsphK): "mage C, budget yes, landmarks yes; glow dims with strike: yes; arena glow follows REDUCED EFFECTS: yes" and "raga B, pylons, sunset profile yes, budget yes, rail 1.2 yes, CastShadow off yes" (4.37, section 7). So: the Elf Mage's colosseum is rendition C, shipped as her per-boss late meshes, budget 90,000 mesh triangles, 220 placed pieces and 12 lights, its eight landmarks, arcade, balustrade, votives and vines approved, its unlit glow and baked pools dimming with her strike dim, its glow following REDUCED EFFECTS; Big Raga's sky arena is rendition B "Last light", shipped as his per-boss late meshes, beacon pylons instead of arches over the lanes, a sunset profile for his arena zone, budget 100,000 mesh triangles, 200 placed pieces, 580 cloud puffs and 12 point lights, the outer rail lowered from 5 to 1.2 studs, CastShadow off on landmarks, pylons and islands. Phase 2 stays darkish with no red tint.
- 2026-11-30: owner, on the plaza portal motion (4.48): "if world 2 gate is closed, then particles floating around it should be closed as well. Also downsize the purple shard particles around the world portal too a bit, its quite too big at the moment", refined the same day: "in world 2, gate back to world 1, particles are supposed to be blue instead of purple. World 1 gate to world 2 is closed for players that havnt unlocked it yet but also the particles are closed off too. Downsize HEAVILY, make the shards small shards that float like little particles instead of giant floating shards", and the figure "75% downsize". So: World 1's gate emitters are off while the gate is closed for the player and on, live, once it opens for them (shards keep moving); World 2's return gate is blue; the world gates' shards are 0.25 of their size (fixed, the owner's figure), their particles about half and the blue (both proposed). Earlier the same day: "Full motion, locked tint" for a locked World Portal.
- 2026-11-29: owner, on the approval page "Anime Run: Blender drafts for approval" (https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss): "portals: tidal3, gyro, gyre3 / closed gyre2; arena A3; spawn L5; budgets yes", and four follow-up answers: Saitamo pedestal "stays hidden", Reduced Motion "Slow drift", Boss Gate change "Swinging doors", halo and portal emitters "follow the toggle". So: (1) portal motion 4.48: World Portal `tidal3`, Race Start `gyro` (replaces the scanning ring), Boss Gate `gyre3` open and change with `gyre2`'s bare closed gate, swinging doors from the open mesh re-uploaded in parts, closed-form client motion, a plaza budget of 81 moving pieces and 16 emitters, Reduced Motion a slow drift of at most about 2 studs/s, REDUCED EFFECTS turns the emitters off; (2) the Golden King's arena A3 (4.37), shipped as his per-boss late meshes (section 7), budget 160,000 mesh triangles and 300 placed pieces in place of the 1,250-part cap, its crowd cards, eight towers, royal box with crest and canopy, low-contrast lane inlays and halo states approved, the halo following REDUCED EFFECTS and Reduced Motion; (3) spawn layout L5 (4.43 "Balcony prow"): the World Portal to (-40, 110), the terrace deck, four pedestal slots built as sealed lotus buds, Saitamo still hidden. "budgets yes" is read as the two budgets on that page only.
- 2026-11-30: owner, asked directly: "Count only what's paid": at the cap roll results, MONEY EARNED and the Backpack sale dialog and mass-sell bar show the real payout, $0 at the cap (4.41; was a lead proposal).
- 2026-11-30: owner, answering the lead's questions: at the cap (the double 1e30, confirmed) a spare-copy sale (single, mass or Relic) goes through and pays what fits, possibly $0; auto sell at the cap sells for $0 (4.41 "Huge balances"; reverses the lead's "refused, keeps copies" clause of the same day).
- 2026-11-30: owner: the exact big Money and Gems format of `docs/BIG_MONEY_DESIGN.md` is approved (4.41 "Huge balances", section 7 `MoneyExact` / `GemsExact`, no VERSION bump); `BigMoney.LIVE` on.
- 2026-11-29: owner: "for now, remove saitama gamepass pedastal, can keep in game files for later addition but i want it visually removed from spawn location for now": the Saitamo exclusive pedestal (its stand mesh and the statue with its header and buy prompt) is hidden from the spawn in both worlds behind `PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false`; the game pass, model and code stay.
- 2026-11-29: owner, on the approval page "World 2: Pictures for Your Review" (Question A: the edge fog band; Question B: the track effects): "A approve, B approve". The band-edge fog band lands as shown (near solid to 150, fading to 230); the World 2 track effects (smoke, haze, drakes, eel, prop motion) are approved and switched on (TrackFxConfig.LIVE).
- 2026-11-27: owner, asked directly: (1) the band-edge haze (1a) is a light tint only in Studio; to hide the far skylines it must be "Dense fog band (Recommended)": a near-solid soft fog band about 200 studs tall at each World 2 track's land edge, pictures to the owner before it merges. (2) The sky boss arena's fixed height (about 1,200) against the approved Track 2 ChainTower (top about 2,207, about 7,800 studs away): "Raise World 2's arena": World 2's sky arena is lifted above every part in the place (about 2,330); World 1 stays at about 1,200.
- 2026-11-27: owner, answering the lead's questions (1 neighbour skylines across the gaps: a thicker haze at the edge of each track's land / b lower far-city scenery / c keep; 2 sky-prop height rule: a enforce / b change numbers / c rely on fog and drop it; then the looks to confirm: the Abyss before Track 10's finish, the Track 9 city-wall stretch, Track 10's paler red light, Track 7's 45 ships, the lead's calls on the Track 6 back row, the Ant Island nest turn, the Track 6 finish Office, the five shrunk landmarks): "1a, 2c. approved". So: (1) a thicker haze where each World 2 track's land meets the next, so other tracks' skylines do not show from the run; (2) the proposed sky-prop rule is dropped, the fog hides the sky doors; the looks and calls listed are approved.
- 2026-11-26 (late): owner, in the lead session, on the track effects: "fix the facing now, pictures after the layout lands": the four effect meshes are turned back for the Open Cloud import (WORLD2_SPEC "Track effects", Import turn); LIVE stays off. Same night, lead under the owner's "fix rendering on all tracks" and pre-approval: Track 7's sea follows the ship hulls and 3 of its 48 ships (on the nest mound at a spiral corner) are left out, an exception to the Track 7 freeze for the owner's review.
- 2026-11-26: owner, after playing World 2 in Studio (landing candidate): "only thing is to adjust sky lighting so not too dim as to make it a bit mroe visible. Like solo leveling ant track, too dim cant see much\/dark". World 2 track lighting is raised a little so the track and scenery read clearly, most on Track 7 Ant Island (its dusk light); colours and skies kept.
- 2026-11-26: owner, on return, answering the lead's status list (1 re-export uploads, 2 heroes with no spot at approved scale: shrink to fit, 3 Track 6 HQ back on its legal spot, 4 Gojio on at the World 2 boss gate; 5 track-effects questions): "Approve 1-4, track effects stay out until approved, tone down track 10 red haze tiny bit, demoncastle drakes are fine, no, players have to manually select tehir team". So: (1) the colour re-export uploads go ahead; (2) T1 Town, T3 HeroHQ, T8 LairTower, T10 Abyss and T7 IslandVolcano may be placed at the largest scale that fits their own ground (below their approved scale); (3) the Track 6 HQ returns (lifts "for now" of 2026-11-25); (4) `BossGuideConfig.LIVE` on in World 2; (5) TrackFxConfig.LIVE stays false; Track 10 red GroundHaze a little less opaque; DemonCastle drakes kept as drafted; a kept roll does not replace a Starter-only team (auto-fill unchanged).
- 2026-11-26: lead, under the owner's "fix rendering on all tracks" (fault picked: "Ground/grass/z-fighting") and "Preapprove everything until tasks are fully finished" (the owner's 2026-11-26 entries below): road supports on the frozen Tracks 2, 3, 4, 5 and 7 (Fill, Pier, Bank) are cut to sit under the road on climbs (generators and their Draft rows only; footprints kept; bases kept except 6 rows sunk at SUPPORT_MIN 0.2). A recorded exception to the render-set freeze, for the owner's review on return (after pictures: assets/world2_draft/audit/render_2026-11-26/T2_fill_after.jpg, T5_pier_after.jpg, T7_bank_after.jpg).
- 2026-11-26: owner, after the toned-down Studio pictures ("World 2 Skies, Toned-Down Haze" page): "skies merge is fine, approved": the four World 2 track skies (Density 0.22, Haze 0.5 while a sky shows) merge into the World 2 branch; this meets the "pictures again before the merge" gate.
- 2026-11-26: owner, asked directly in the lead session whether agent-2 may re-export about 100 World 2 prop meshes in their approved colours and upload them tonight in 10 batches (Studio colour check before batch 2; GiantCorpse and the kaiju left out): "Yes, upload tonight (Recommended)". New ids go into the ledger; nothing is published (W2_REEXPORT_PLAN, W2_VISUAL_BUGS "w2-dark-props").
- 2026-11-26: owner, in the lead session during the unattended run (verbatim): "Ensure boss gate added to world 2 location, gate A  of approved gate blends"; "Remove 4th team slot mechanic (this includes fixing ui and everything that is related to 4 members"; "Go ahead and expand spawn location radius to your descretion. You approve this change and do it,  will check when i wake up"; "Begin drafting vfx for dynamic smoke on tracks and vfx for moving dragons and dyanmic movement for some track assets to increase immersive experience. You can go ahead and approve the assets that you draft up for and i iwll approve the vfx and motions after it is fully finished." Effects: World 2 Team goes back to 3 slots (reverses 4.47's team of 4, the WORLD2_SPEC fourth-slot lines and TEAM_AND_STAMINA_SPEC's World 2 amendment; UI and HUD then match World 1 exactly); the boss gate (draft A, stone ring) stands in World 2's spawn; the spawn area grows by the lead's choice (recorded in WORLD_REDESIGN_SPEC); track VFX and motion drafts: assets approved by the lead, VFX and motions wait for the owner.
- 2026-11-26: owner, in the lead session: "big issue: biomes/tracks on world 2 are much too close to each other where racing on one track is not immersive. Spacing per track in terms of wdith should be much larger , can have the track be straight even, not just circular. There should little to no overlaps in other tracks and fix rendering on all tracks"; asked directly, spacing "About 600 studs (Recommended)" (smallest road-edge gap between any two World 2 tracks) and the rendering faults to fix "Ground/grass/z-fighting, Other tracks visible, Dark or dull props". Then, starting an unattended run: "run end to end, do not stop and finish tasks fully until completion. Preapprove everything until tasks are fully finished". Under that pre-approval the lead picks the layout (docs/proposals/W2_WIDE_LAYOUT.md option C, square spiral of long straights), approves the re-placed scenery and its renders on the owner's behalf, and the owner reviews them on return. Not covered (kept out by the owner earlier or by the run's own limits): publishing a place; merging the skies before the owner sees the toned-down pictures ("pictures again before the merge"). Changes WORLD2_SPEC "World 2 track layout" (replaces the 2026-11-24 spacing choice and "Routes are World 1's") and this doc's 4.47 routes line.
- 2026-11-26: owner, after the in-game Studio pictures of the four track skies ("World 2 Skies in Studio"): "reccommended option, just tone down the haze across all a bit, colors are fine just too much": the four skies are switched on, with their haze toned down a little on all four so the scenery keeps more of its own colour; the sky colours stay as they are; pictures again before the merge.
- 2026-11-26: owner, answering owner question 35: "keep the overlap is ok": the new Track 5 kaiju's overlaps with other tracks' props (19 Track 6 boxes at site 1, 20 at site 2, plus the Track 3, 4 and 7 counts) stay; Track 6 keeps its committed layout and is not re-run against the kaiju.
- 2026-11-26: owner, on the "World 2 Scenery Review" page: "reccoemdned across all choices i approve": (A) the Hound placement on Track 1's ground stays out; (B) no option was marked recommended, read as confirming the smoke column is out; (C) Track 5's Office at (441, 339) and Smoke at (364, 555) are removed to clear Track 1's finish view; (D) the ground rule is applied to Track 3 (Track 5 Smoke at (-576, -519), Track 8 RockPillar at (-500, -345), Track 2 RuinB at (-508, -390) move or go; Track 2's Gate stays); (E) Track 6's lit landmark (Mansion at the bend, Office at the finish) merges; (F) the four track skies (Hell's Gate, Golden City, Ant Island, Demon Castle) are uploaded, then each is reviewed and checked in Studio before it is switched on.
- 2026-11-26: owner, asked directly: Market merchant's name "Readable, rare overlap": Rengoko's name is the same readable size as the others (about 1.7 studs) and may touch the MARKET sign from high side camera angles near the stall, never from the spawn or at player eye height.
- 2026-11-25: owner, asked directly: merchant names "Readable from spawn": each merchant's floating name is as large as it can be without covering its stall's sign or header (about a 2-stud label, readable from the spawn on 1080p); Kakashe's stays hidden.
- 2026-11-25: owner: "Kaiju ready to upload, merchants can be added already to merge": the new Track 5 kaiju mesh (GiantCorpse rework, 19,889 tris) may be uploaded under the owner's account, then reviewed (BIOME_ENVIRONMENT_SPEC 4.1 step 3) before its id is used; the plaza merchants may be turned on (`MERCHANTS_LIVE`) and merged into the World 2 branch.
- 2026-11-25: owner, asked directly (owner question 33): World 2 track skies: "Four tracks": Hell's Gate first, then Demon Castle, Golden City and Ant Island get in-house gradient skies made from their approved drafts' sky colours; the other tracks keep the default sky; renders to the owner before upload.
- 2026-11-25: owner, asked directly (owner question 34): "0 to 4 is fine": round finish slabs, the spawn plaza and the effects floor the brown strip may be 0 to 4 studs (never wider than 4, no grass on a slab); along roads it stays 2 to 4.
- 2026-11-25: owner, in agent-2's session (verified from the pane text): "drop two vans, keep the rubble under the fill, ok", answering owner question 32 on the Track 5 kaiju game export: the two SweeperVans touching the kaiju at site 1 (rows 226 and 228) are dropped; the frozen Rubble under the 12 fill props stays; "ok" read as accepting that the 4 Rubble rows inside the bodies are dropped. Placing it in the game still waits for the new kaiju mesh's upload and review.
- 2026-11-25: owner: "prposed approved", answering agent-1's two listed proposals (4.36, 4.47, WORLD_REDESIGN_SPEC 4.2): the locked Mythic's colours on the new altars, (74, 66, 92) on the World 1 lotus and (132, 120, 152) on the World 2 roof stage; merchants show their floating names but Kakashe, who stands under the SENSEI header. Turning the merchants on is not among them.
- 2026-11-25: owner: "keep colours, drop the limit", answering owner question 31 after the Studio pictures of both locked altars: the locked Mythic keeps (74, 66, 92) on the World 1 lotus and (132, 120, 152) on the World 2 roof stage, and the proposed contrast limit of 2.5 is dropped (no contrast check).
- 2026-11-25: owner: "lit landmarj approved", choosing option 1 of owner question 30: Track 6 (DevilTokyo) gets a lit landmark at the bend (shot 01) and the finish (04), built from pieces the track already has, the HQ stays out; as offered, renders come to the owner before anything merges.
- 2026-11-25: owner: "A with 12", asked to choose the Track 5 kaiju fill on the merged swap (14, 12 or 7 props): draft A (freed round 5 props come back) without the two Apartments that touch current vans, (-471.8, 875.3) and (-613.6, 876.6). The option was shown as needing no van to move. The overlaps with other tracks (21 boxes at site 1, 27 at site 2, agent-2's count before the cut) were shown, not ruled on.
- 2026-11-25: owner, asked directly: (a) the swap's two last tweaks accepted (one Konbini added at (1183.6, -381.5), one Office tower turned) and the swap merges into the World 2 branch; (b) "Go ahead" on reopening the frozen tracks' pieces that stand on Track 1's ground and the smoke column on its sightline (WORLD2_SPEC "Ground ownership"): renders come to the owner before anything merges.
- 2026-11-25: 4.42 exception recorded for the boss gate guide's popup (layout B): frame 520 tall, content from y 120, text size 48 units, kanji 案内 and sub line "Boss gate guide" (owner, "yes to all" item 8).
- 2026-11-25: owner, answering agent-1's five spawn piece questions (4.24, 4.36, 4.47, WORLD_REDESIGN_SPEC 4.2): "17.5 and 25 / Over the crest is fine / approved draft / Smaller kakashi, freieren can load world 1 / thats fine": the altar Mythic is 17.5 studs on the World 1 lotus and 25 on the World 2 roof stage; the altar's header stands over the crest; the closed boss gate is the approved draft without the added rim and back plate; Kakashe is the smaller merchant (draft 0.75) and Frierin may load in World 1; set B's stalls keep the cyber accents.
- 2026-11-25: owner: "No he shouldnt", asked whether Gojio should talk to players below rebirth 1 (4.37, WORLD_REDESIGN_SPEC 4.2): he stands there, with no prompt for them (the missing prompt is how it is built, **proposed**).
- 2026-11-25: owner: "yes to all", to eight listed decisions with the recommendations shown: (1) swap layouts of round 7 approved, Devil Hunter HQ left out for now, ground rule by base centre, the round 7 counts accepted; (2) white-mesh fix for textureless World 2 meshes; (3) grass off the road on World 2 with a brown strip of 2 to 4 studs; (4) upload the approved models and save both places; (5) lift the World 2 re-export hold after one test model is compared beside an old one; (6) split the always-red plaza test (guards always on, the waiting checks on demand); (7) the moved Index, Team altar and statue wait for the uploads before `main`; (8) Gojio's lines and popup layout B. Publishing a place is not among them.
- 2026-11-25: clarification of the owner's "approved all" (recorded above): where 4.43, 4.45 and WORLD_REDESIGN_SPEC 4 give older Index, Team altar, statue and loop-post spots, WORLD_REDESIGN_SPEC 4.2's fuller layout replaces them. The boss gate keeps its full size and may shift inward up to 2.5 studs of S4 (agent-1's proposed margin, **proposed**).
- 2026-11-25: owner: "approved all continue the merge", answering the list "the swap, the kaiju, and building the spawn pieces" (4.47, WORLD_REDESIGN_SPEC 4.2). Orchestrator's reading: boss gate spot S4 with the fuller layout, the revised altar B, the small stall clip fixes, and Track 1/6 swap and kaiju go ahead once their checks and the 7 bar pass; the swap's round 6 renders were not seen by the owner yet, so they are sent with the result. Uploads, place saves and publishing are not covered by these words.
- 2026-11-25: owner: "approved merchant casts, have gojo be at boss gate for to give players info on boss gate when walked up to. (they have to prss e to initiatie convo" (4.24, 4.37, WORLD_REDESIGN_SPEC 4.2): the drafted cast; Gojio (`jk_strongest`) is the boss gate guide, E starts the conversation.
- 2026-11-25: owner: "have boss gate stand next spawn altar, still send me the three spots for proposal. It does the same as clicking boss button, closed gate if there are not active bosses, Open if there is. Can reformat so saitama statue and index board dont block anything" (4.24, 4.37, 4.43, WORLD_REDESIGN_SPEC 4.2): the Saitamo pedestal and the Index ring slot of 4.43 may move; everything else on the ring stays.
- 2026-11-25: owner, on the spawn drafts (https://claude.ai/artifact/YQeWdGJUMrYyRH2MMGWyfp): "B gate approved, Have A gate be a boss spawn gate (closed if boss event inactive), A summon altar approved. B markets aproved", merchants take existing anime character models, "consistent with world"; "Only exception is world 1 summon altar is B summon altar instead. World 2 summon altar is A" (4.24, 4.36, 4.43, 4.47, WORLD_REDESIGN_SPEC 4.2). Looks approved as renders; nothing is in the game yet.
- 2026-11-25: owner: "world2 ui is same as world 1 ui with the exceptionof 4th character slot. keep gui and hud consistent" (4.46 "HUD look", 4.47): confirms the old HUD in both worlds and the Scroll Dojo panels in both; the fourth team slot is the only difference in look. Owner, same day: "keep awakening bar and welcome popup" (World 2 features, they stay).
- 2026-11-25: owner: "switching HUD back to old HUD (World 1 HUD)" (4.40, 4.46, 4.47): the 2026-11-24 ruling below stands.
- 2026-11-25: owner: Blender drafts only for a redrafted world gate, a much bigger and more extravagant Summon altar (with market research), and the plaza's markets and merchants (4.24, 4.36, 4.43, 4.47): nothing in game changes until the owner approves the drafts; positions, prompts, sizes and gameplay rules stay as written. Every size in the drafts is **proposed**.
- 2026-11-25: owner: World 2 ground ownership (4.47, WORLD2_SPEC "Ground ownership"): where two tracks' scenery meets, a spot belongs to the track whose road is nearest; other tracks' props there are moved or removed. A full count goes to the owner before any frozen track changes.
- 2026-11-25: owner: "switch elven lands with tokyo track (track 1) within world 2" (4.47, WORLD2_SPEC "Tracks"): Elven Ruin Plains is Track 1, Devil Hunter City Track 6. The biome, its name, lighting, card and enemy move; the road, pay, Gems, saved progress and enemy speed stay with the track number (plan approved by the owner the same day).
- 2026-11-25: owner: rework the dead kaiju of World 2 Track 5 (4.47, WORLD2_SPEC "Render set approvals"): the kaiju and its site are reopened, the rest of Track 5 stays frozen; sized to fit a legal spot; earlier form rulings may be dropped; reference renders need the owner's approval before export or placement.
- 2026-11-24: owner: "revert HUD to world 1 hud or old hud. not scrol hud. Scroll Gui can stay." (4.46 "HUD look", 4.40, 4.47; the reading is the orchestrator's): the always-on HUD goes back to its look from before 4.46 HUD option A in World 1 and World 2 alike; option A is withdrawn; panels, popups, toasts, banners and the boss event UI keep the Scroll Dojo look. Replaces the HUD part of the same day's "UI and GUI should stay exactly the same" line below; World 2 still differs only by the fourth team slot.
- 2026-11-24: owner: "UI and GUI should stay exactly the same with world 1 with the exception of a 4th team slot" (4.47): World 2's always-on HUD goes back to the 4.46 look; replaces the same day's "old hud" ruling.
- 2026-11-24: owner: "fix lighting in tracks" (4.47, WORLD2_SPEC "Track lighting"): World 2 track lighting keeps each draft sky's hue but has brightness floors so the road and the runner read on every track; numbers proposed.
- 2026-11-24: owner: "world 2 should not reset character so they dont need to go through tutorial again or choose starter" (4.47): a first entry to World 2 keeps the World 1 team; World 2 never opens the starter choice, the roll tutorial or the first-join flow. Replaces "a fresh World 2 team is the starter".
- 2026-11-24: harness saves (4.24; owner asked for the fix after a UI test run in World 2 reset World 1 characters on a real save; wording is the orchestrator's default): a test harness moves its Studio session to an in-memory copy of the save and never writes a real save, gift route or leaderboard; the client UI harness refuses to run until then.
- 2026-11-24: owner: "edit world2 ui to be old hud instead of scroll hud, gui can stay": World 2's always-on HUD keeps its look from before 4.46 option A; panels, popups and boss UI keep the Scroll Dojo look; World 1 unchanged (4.47).
- 2026-11-24: owner: World 2 (4.47): opening rule confirmed (gate stays closed until the owner opens it); Awakening +3% cruise and +3% stamina per star; World 2 pays first-clear Gems again and more Money; World 1 boss events run in World 2 with the team of 4; plaza Rift Shrine; all 10 track drafts approved.
- 2026-11-24: World 2 names that held a real name are retweaked (4.47, section 5; proposed names): `fr_gold` Makto, `side_shaman` Toskar, `side_dark` Darknez Devill.
- 2026-11-24: owner (answered in session): World 2 cast names and ids final, uploads confirmed, model-loading rule, Eternal odds at most 9e18, fixed side_lucky and side_acrobat art, the listed cast rules and the Sidekick attack poses approved (4.47).
- 2026-11-24: World 2 cast in game (4.47; only the in-game goal and the set Sidekick rotation are the owner's words, the rest proposed): its own roll pool (43, catch-all Mumon Rider), Eternal 780, World 1 carry x0.1, its own 12-Sidekick set rotation (featured Belleon), series names Dandadun, Kaijo No. 8 and Frierin; numbers proposed.
- 2026-11-23: owner: World 2 (4.47): separate place, locked plaza gate with /world2 for admins, per-world progress, 10 tracks Blender-first, per-world cruise, team of 4 and Awakening in World 2, 6 series.
- 2026-11-23: owner: World 2 (4.47): scenery placed from the approved Blender drafts keeps the drafts' clearance (24+ studs from the road centre line, overhead 14+), not World 1's 8-stud road-edge clearance; track names 'Devil Hunter City' and 'Wrecked Kaiju Base' (no real place names); the 8 approved tracks' meshes are uploaded under the owner's account.
- 2026-11-20: owner: game-wide Scroll Dojo look from the Summon and Team pages, center-out handscroll open about 0.45 s with input live, HUD and boss UI in scope; references first (4.46 draft; 4.20, 4.42 replaced for redesigned GUIs on approval).
- 2026-11-20: owner approved the Scroll Dojo references: every frame, HUD option A, Money and Gems on lacquer plates (4.40 no-box rule replaced), Shop in three columns, kanji and sub lines kept, game potion art; the Upgrades tree is left as it is (4.46).
- 2026-11-23: owner: HUD option A reverted ("too blocky and cluttered"); the HUD buttons, Turbo bar, Team minibar, Bosses and Team buttons and Money / Gems keep the 4.40 look; every panel and popup keeps the 4.46 look (4.40, 4.46).
- 2026-11-22: owner, HUD option A details: the team row keeps its circles and arc (lacquer and gold look only); the Turbo bar becomes wood with a vermilion fill (4.40, 4.46).
- 2026-11-22: owner: the summon page's Featured Banner rows keep the Sidekicks' drawn portraits; the summon result still shows the 3D model (4.36, SIDEKICK_SPEC).
- 2026-11-20: owner: Sidekick summon Details list odds per rarity (section 6, SIDEKICK_SPEC); Team Setup stays full screen and the Team button does not close it (4.40, 4.45).
- 2026-11-17: owner, after the rules audit: Team Setup asks Deploy or Discard before another page opens over an undeployed draft, and an untouched draft follows a saved Team change (4.45, TEAM_AND_STAMINA_SPEC).
- 2026-11-17: owner: Sakura Dojo pages: shared petal transition for Summon and Team; Summon button in the right column (G) and the altar prompt "Summon"; Team opens from the button, the minibar and a new plaza Team altar at (-3.1, 83.9); Team Setup replaces panel A with three octagonal altars, a roster tray with relic and Sidekick icons, Quick Setup (highest cruise) and Deploy (staged draft) (4.45; replaces parts of 4.40 and 4.43).
- 2026-11-16: owner: both power-ups are timed boosts and there are more per track: Speed is x1.2 for 1 s (was 2 s); Stamina stops the running character's stamina from draining for 2 s (was +3 s / +2 s of extra seconds, no more overfill); about 1 per 500 studs (was 1,000) (4.3, 4.18, 4.44, POWERUP_SPEC, TEAM_AND_STAMINA_SPEC).
- 2026-11-12: owner: animation rework of the Elf Mage, the Stone Golem and the Golden King: jointed models with elbows and knees, every move re-keyed with 10 key frames approved before in-betweens (replaces 3 to 5 for these moves, and the old approved keys become starting poses only); boss effects stronger, the whole arena flashes or shakes on a hit (4.37, BOSS_EVENT_SPEC "Animation rework").
- 2026-11-12: owner: runners' auras and trails are decreased during boss events (replaces "more visible in the event", 2026-11-06, and the lighter draw of 2026-11-09) (4.37).
- 2026-11-12: owner took the orchestrator's recommendations: 10 key frames per move is the rule for every future boss (replaces 3 to 5), and boss hits keep no FOV kick (the event FOV lock stays) (4.37).
- 2026-11-12 (morning): owner approved the overnight rework (mage and golem keys and jointed model, the king's remaining keys, uploads, 4,148 mage triangles, the beam with his hips, hover and arena as built) and changed the barrage: circles spawn one by one and all open before the beams fire, a bit bigger (4.37).
- 2026-11-12: owner: approved Blender key-frame renders are the final look; the game is compared to them side by side and reworked until it matches, for every boss attack going forward (4.37).
- 2026-11-12: owner approved the rework review page: jointed Golden King, his 10 Enuma Elish keys, the Ea wind swirl, his arena draft and its camera with FOV 60 in his arena only (an exception to the event FOV of 100, which stays locked for the whole event), longer laps at the same cap, portal design C (sun wheel), and strike windows counted inside a move's 10 keys (4.37).
- 2026-11-12: owner: the Golden King gets his own arena from the owner's concept image, larger than the colosseum; he keeps his size, hovers and gets stronger effects (replaces the treasure vault approved 2026-11-11 and "he does not hover") (4.37).
- 2026-11-12: owner picked the Team drafts: icon 1 in more neutral colours, panel A "Line-up"; team selection moves from Items to the Team panel (4.40).
- 2026-11-12: owner: power-ups tuned down: Speed is a x1.2 turbo boost for 2 s (was x1.5 for 3 s); Stamina gives +3 s on Tracks 1-5 and +2 s past Track 5 (was +5 s) (4.44, 4.18, POWERUP_SPEC, TEAM_AND_STAMINA_SPEC).
- 2026-11-12: owner: open panels and popups may overlap the HUD buttons, and the background behind any open panel or popup is dimmed lightly (4.42).
- 2026-11-12: owner: boss data loads per boss shortly before its event or when it is spawned, not at join and not at the 30-minute announcement, and is removed after the event (section 7 Join size); the Bosses button moves into a second column right of the left column, between Index and Items, with a new Team button below it between Items and Rebirth (Team: design first, its panel will take team selection out of Items) (4.40).
- 2026-11-12: owner: the Stone Golem has 1,000 HP per player (was flat 1,000); its rhythm dodge is slower and easier: a 3 second window (was 2), 3 circles 0.9 s apart, rings closing over 1.5 s, clicks within 0.35 s (4.37 Second boss, BOSS_EVENT_SPEC).
- 2026-11-11: owner, after the Golden King review page: the vault is his reference look (grey-brown stone brick, round arches on short columns, torches, banners, gold doors, chests in the arch bays, gold mounds, a stepped dais with a gold heap), replacing the proposed sandstone pointed arches and red drapes; the `boss_king`, `side_king` and `side_mage` models, vault pass 2 and all the digital art are approved; his key frames are pre-approved (and both Sidekick attacks, owner 2026-11-11 relayed) for this boss only, slices still rendered; upload allowed (4.37 Third boss, BOSS_EVENT_SPEC "The Golden King").
- 2026-11-11: owner: a third boss, The Golden King, based on Gilgamesh (Fate/stay night), in the colosseum shell re-dressed as a treasure vault; standing, 8 times a character's size (**proposed**); 3 Phase 1 moves: Gates of Babylon (projectiles and beams across the arena, Dodge bar, 20% **proposed**), Enuma Elish (3 s red charge as the Dodge window, 2 s beam, 40% **proposed**), Shield Gates (no Dodge bar, boss-side `Fortified`, 40% less damage until his next move, notice "The Golden King has fortified his defenses"); key art on his Dodge bar; his own 6 Relics and chest; Big Raga's rules as proposed defaults; 3 to 5 key frames per move approved before in-betweens; models and renders approved from one review page first (4.37 Third boss, 4.38, BOSS_EVENT_SPEC, RELIC_SPEC).
- 2026-11-11: owner: every boss's chest holds a separate 0.001% roll of that boss's own Sidekick (0.01% for an Adapted chest), a downsized boss with its own portrait, never in the Gem summon pool, may overflow the bag; `side_mage` and `side_king` join `side_raga`. Replaces "The Elf Mage's chest holds no Sidekick chance" (4.36, 4.37, 4.38, RELIC_SPEC, SIDEKICK_SPEC).
- 2026-11-11: owner, after the 2 s windows: purple lightning and the barrage are much heavier visual spam, 7 to 10 bolts or beams per strike, a strike every 0.15 seconds, across the whole arena for the 2 seconds; the drop rate list is removed from the boss event HUD for now (too much clutter), for both bosses; odds stay in the Bosses popup's Details, and Phase 2's rate spill is not shown while the list is hidden (4.37, BOSS_EVENT_SPEC).
- 2026-11-11: owner approved the Elf Mage drafts as shown (https://claude.ai/artifact/6ryNwFYrmU1C5EmpWwqT2b): Bosses cards draft B (one large card for the live or next boss, the others in a side strip); the new key frames (lightning and barrage 2 s windows, golem idle, sweep, fall, her watch); her 5 Relics and chest with their names, bonuses and art. The page's listed defaults stay **proposed** values (4.37, 4.38, BOSS_EVENT_SPEC, RELIC_SPEC).
- 2026-11-11: owner, after playing The Elf Mage: lightning and barrage strike constantly for 2 seconds with one dodge and one cost; the Stone Golem becomes a separate miniboss with its own 1,000 HP bar under hers, she idles while it stands, it has a slam and a sweep, each a 2 second rhythm dodge with the same debuffs; the rhythm game is easier (3 circles, wider timing); the Bosses popup becomes cards, the live boss highlighted and the others dimmed with the next spawn; she gets her own 6 Relics and chest (4.37 Second boss, 4.38, BOSS_EVENT_SPEC).
- 2026-11-11: owner, after the build: run speed is capped in The Elf Mage's colosseum so the background does not spin (cap 100 studs/s **proposed**; damage scale and shown cruise unchanged) (4.37 Second boss).
- 2026-11-11: owner, after the renders: The Elf Mage is 8 times a character's size; her models, colosseum, digital art and the key frames of all 4 moves are approved; one random boss every 30 minutes; Big Raga's rules as proposed defaults for her open rules; upload allowed (4.37 Second boss).
- 2026-11-11: owner: a second boss, The Elf Mage, in an enclosed colosseum, hovering at 4 times a character's size, picked at random per event; 3 Phase 1 moves (purple lightning 20%, golem slam with rhythm circles 15% and 20% less damage, barrage 30%); staff art on her Dodge bar (4.37 Second boss).
- 2026-11-11: owner: track power-ups on all 10 tracks, per player, always picked up, about 1 per 1,000 studs; Speed x1.5 for 3 s that may pass `MAX_CRUISE`, Stamina +5 s that may overfill the seconds but not the bar; a win now counts power-ups too; look: a run-through ring that turns and glows, HUD draft H2, a badge on the running portrait (4.3, 4.4, 4.44, POWERUP_SPEC).
- 2026-11-11: owner picked Spawn showpiece draft C "Terrace, wide court"; built: a 3-step terrace under the spawn with the Saitamo pedestal on it, the six service buildings on a ring of radius 84 facing the spawn (4.43; the Two wings positions of 4.24 replaced; WORLD_REDESIGN_SPEC 4 and 7).
- 2026-11-11: owner: Dojos removed entirely (plots, Dojo squad, workshop boost and levels, WORKSHOP panel, Dojo Master off sale); paid workshop levels refunded once (save VERSION 19); the freed ring becomes a Spawn showpiece, 3 Blender drafts first (4.43; 4.10, 4.19, 4.24 and the passes list edited).
- 2026-11-11: owner: the loading screen backdrop is intro draft B3 "Distant crowd" (Sakura gate with a small blended roster crowd), replacing the hybrid dusk scene (4.24 Loading screen).
- 2026-11-11: owner: the Bosses button takes the column buttons' exact cell, icon and label sizes and moves just below Roblox's top bar, left-aligned with the left column, or right of Roblox's buttons where it would reach the column (phones, short windows) (4.40).
- 2026-11-10: owner: the loading screen uses the hybrid draft: its dusk scene fills the screen behind the logo and the real loading bar, and the bar turns cyan with a pink outline (4.24 Loading screen).
- 2026-11-10: owner: no run bank; each won track pays into Money at its finish with a "Cashed out" notice, a loss keeps earlier payouts (3, 4.x run end); Money and Gems lose their boxes, Gems sits under Money, UNBANKED removed (4.40).
- 2026-11-10: owner: Market becomes a top-right pill like Daily; the Bosses button takes the Tab tilt Boss icon (4.40).
- 2026-11-10: owner, last pick of the day: no enclosed area; the plaza keeps its dojo look with hybrid cyber accents (4.24 Dojo with cyber accents). HUD icons become "Tab tilt", layout split L/R (Index, Items, Rebirth left; Quests, Shop, Market right); keybind letters, the 1200 x 620 panels and the parallelogram stamina arc stay; the gold Turbo and minibar look is dropped (4.40). Owner, same day: during a boss event both HUD columns hide; the pills, Auto and Upgrade and the event UI stay; Leave keeps its place (4.40, BOSS_EVENT_SPEC).
- 2026-11-10: owner, later the same day: the HUD tile, Gem and Boss icons become the Gold badge rendition (gold octagon badge, navy inside), replacing "today's art, no badge"; the Turbo bar and Team minibar restyle to the HUD tiles' gold rim, navy inside and outlined white text, look proposed; the left-block tiles show keybind letters and open on Index X, Items B, Rebirth R, Quests Q, Shop P, Market M, keyboard only, replacing "no keybind letters"; the minibar stamina arc becomes a curved parallelogram, a smooth band with both ends cut on a slant, replacing the round ends, slant proposed (4.40).
- 2026-11-10: owner: the boss exhaustion view's eye rises to 160 studs over the runner (was 80), clearing the outer arch posts (BOSS_EVENT_SPEC "Exhaustion view"); `IndexHudAppearance` removed from the 4.42 code list.
- 2026-11-10: owner approved the boss audit: the flat low-graphics boss image is removed (no duplicate Raga, 4.37), the running camera turns 75 deg inward and 26 deg up with the eye at least 6 studs over the deck, and Big Raga is drawn at 0.75 x (`BossScale`, proposed), the scream's close camera scaled with it (BOSS_EVENT_SPEC "Arena").
- 2026-11-10: owner: the 2 Legend pedestals are replaced by the Saitamo exclusive pedestal at the summon wing's gate end, with a rarity and hero-name header and a prompt to the 999 Robux pass (4.24, 4.35, WORLD_REDESIGN_SPEC 4 and 7, MONETIZATION_SPEC Saitamo).
- 2026-11-10: owner: the Sidekicks stall becomes a summon altar whose top shows the current rotation's Mythic model, turning slowly (4.36); owner: plaza Layout C, Two wings, replacing Clear plaza's service row, Best Roll gap, Legends beside the gate and the Dojo sight rule (4.24, WORLD_REDESIGN_SPEC 4). Owner, same day: Tracks 6-10 build after players join, nearest first, with a hold at the gate or finish line (4.25); boss poses and Sidekick attack frames load on first need, not at join (7).
- 2026-11-06: owner: boss arena ring radius 550, replacing 850, with Big Raga's size unchanged and its dais lower; the scream cutscene is 6 s, zoomed in, with the screen dimmed; the exhaustion view is zoomed in a lot; Phase 2 is darkish, with no red tint after the owner removed it the same day, and a bold red title; auras and trails more visible in the event (4.37, BOSS_EVENT_SPEC).
- 2026-11-06: owner: characters act individually with their own projectiles and damage numbers coloured by rarity, replacing one team damage (2026-11-05) and red and yellow numbers; Raga grows 25% in the scream cutscene; exhausted teams skip to the cutscene and revive after it; the wheel spins very fast then stops abruptly; FOV locked for the whole event; no duplicate Raga on attacks; white motes in the arena (4.37).
- 2026-11-06: owner: boss Phase 2 (Fully Adapted Raga), team runs in a line with no revive until an 8.5 s team timer, 7,500 HP per player, stacking statuses of 15 s and 20 s, Slice 15% and 30%, Vulnerable, 5% damage for rewards, chests, rewards popup, 100,000 Money, 1,000 Gems as a fifth Gem source, art for every Relic (4.35, 4.37, 4.38, BOSS_EVENT_SPEC, RELIC_SPEC).
- 2026-11-04: owner: Gems (4.35), Sidekicks (4.36), boss events with Big Raga (4.37), Relics (4.38); speed multi gains Sidekick and Relic entries (4.13); arena exhaustion respawns the team (overrides 4.3 inside the arena).
- 2026-11-04: owner: Gems can be bought in packs, the only Sidekick monetization; luck never affects summons; summon page reference; Sidekicks Bag category of 50; auto-sell filter; selling refunds Gems (4.35, 4.36).
- 2026-11-04: owner: Pochito smooth and closer to source, Kaizel thin with neon blue, Igriz stays red (4.36, overrides section 5's target look for these models); Big Raga's wheel sits on top of its 560-stud height; arena radius 850 kept; event camera turns inward (BOSS_EVENT_SPEC).
- 2026-11-05: owner: upload the Saitamo likeness with no license, takedown risk accepted (4.39).
- 2026-11-04: owner: first gamepass list, exclusive runner Saitamo with a spawn pedestal, Workshop tier passes removed (4.13, 4.24, 4.39, MONETIZATION_SPEC). Character bag, auto sell, upgrade tree Inventory branch; sold duplicates pay Money (3, 4.41, BAG_AND_AUTOSELL_SPEC). "Details" odds list (6).
- 2026-11-05: owner: Stats moves into the Rebirth panel as a tab, Items takes its tile, a new Auto button takes the Items slot and replaces the top-right pill; big roll popup needs 100x the 3rd-rarest discovered, or 1 in 100 before 3 discovered (4.40).
- 2026-11-04: owner: UI feedback pass: impact, motion and sound paired across the UI; ServerStorage impact folder copied to the client at start; up to 4 extra sounds (4.33, UI_FEEDBACK_SPEC).
- 2026-11-04: owner: universal run: every character without a `RunStyle` gets the deep speed lean and the ninja run's effect (4.34).
- 2026-11-04: owner: villains are rollable and redesigned to the player cast's rules (4.32).
- 2026-11-04: owner: roll animation shows the rolled model, cycles in place, larger normal roll, reference-style emphasized roll, fits the roll interval, head-and-torso framing, Auto toggle beside Daily, roll at the very top, Quests above Shop, every character and enemy preview uses a drawn portrait (4.31, ROLL_ANIMATION_SPEC).
- 2026-11-04: owner: enemy showdown banners (4.28), Defeated Enemies page (4.29), Bleech series of 6 (4.30). Enemy aura is a plan only: `docs/ENEMY_AURA_PLAN.md`.
- 2026-11-04: owner: a screen-edge pointer shows the enemy while it is off screen (4.26).
- 2026-11-03: owner: every track NPC is an enemy from its biome's anime, with an always-visible name and arrow indicator; cast replaces the 2026-10-28 rivals (4.26).
- 2026-11-03: owner: phone and tablet HUD rules: pair stacks and hides under panels at height 400 or less, tablets shrink, Backpack tabs shrink as Market's, rolls behind loading are not judged (4.27).
- 2026-10-28: document created: full stamina refill per run, exhaustion cashes out.
- 2026-10-28: section 5: real anime characters with tweaked names, Series = tweaked real anime, preset trio = its famous
  team. Parody cast, 6 preset trios, 10 NPC rivals and safeguards approved.
- 2026-10-28: Stamina stat point, Stamina potions, runner categories, Series and preset bonus (4.5-4.8).
- 2026-10-28: IVS cars and car-only features removed; every car model scrapped, placeholder runner rig, anime hub, Dojo plots, spiral layout (4.1, 4.10).
- 2026-10-28: map redesign: tracks x1.25 longer each, anime biomes (4.9). Track 1 cliff faces approved.
- 2026-10-28: weather events carry over with 3 event-only characters (Giyo, Toje, Rojer).
- 2026-10-28: preset names tweaked (Sayan Pride, Kamada Squad); real-name checks in tests store hashes only; daily login's guaranteed rare stays "rarest unowned character".
- 2026-10-29: runner rig (WORLD_REDESIGN_SPEC 2): instant start with no Teleporting phase, seat-failure checks retired, runner-rig tile and pedestal art, camera follows the runner, avatar welded in the Torso, mid-race switch as in IVS.
- 2026-10-30: smooth motion (WORLD_REDESIGN_SPEC 2): the client interpolates the anchored runner, replacing the IVS "rail never snaps" rule; rail-fall recovery retired; instant start is solo only, duels keep the countdown hold.
- 2026-10-30: tracks very long, F = 3; biomes researched from public info (4.9). Speed matters more than stamina; Marathoner cruise x0.8 (4.3, 4.5).
- 2026-10-30: full biome worlds (4.9, BIOME_ENVIRONMENT_SPEC): terrain generated by code at every server start, plaza first; agents may upload meshes, textures and sounds under the owner's account, every id in a ledger; PC-first, heavy layers hook into REDUCED EFFECTS; built in the Team Create place.
- 2026-10-30: free Creator Store assets allowed with the IP check, scripts stripped, id + creator in the ledger (section 5). Biomes built one track at a time, with screenshots after each.
- 2026-10-30: TRACKS_AND_BIOMES_SPEC: Track 1 uses the plaza torii as its gate; dressing budget grows with track length; horizon pieces about 100 studs from the road.
- 2026-10-30: BIOME_ENVIRONMENT_SPEC 3.3, 4.3, 4.4: optional terrain `Sections` and `Craters`, hero landmark `At` pin, skybox rows take one Id or 6 Faces.
- 2026-10-30: c1 rulings (TEAM_AND_STAMINA_SPEC Run end): wins bank, exhaustion cashes out, loss empties; a loss reset refills stamina and restarts at slot 1, at the checkpoint track.
- 2026-10-31: track camera (4.12).
- 2026-10-31: Tracks 5, 7, 8 redesigned (TRACKS_AND_BIOMES_SPEC, section 5 safeguards kept): every track is based on an anime, none original. Track 5 is the burning city of the Jogo vs Sukuna fight (night, fire-lit); Track 7 is the Shibuya Incident subway, an enclosed tunnel opening into a few station platforms and concourses; Track 8 is Skypeia, NPC rival Enelu [Enel].
- 2026-10-31: Track 1 gate plaque may stay blank (BIOME_ENVIRONMENT_SPEC 7).
- 2026-10-31 (later): Track 7 gets one fight scene the player passes (BIOME_ENVIRONMENT_SPEC 7): parody look-alike figures under section 5, names internal only, never displayed. Overrides the Track 7 "no character likenesses" flag for this scene only.
- 2026-11-01: no Speed stat or speed gain; fixed cruise; speed multi (4.13). Rebirth rewards (4.14). Leaderboards removed (4.16). Biome popup (4.17). Loading at speed (4.18). Base speed table proposed by the orchestrator.
- 2026-11-01: Track 7's subway feels very wide along the whole route. Orchestrator default (owner delegated): target inner width 120 studs, ceiling 26, narrowed only where a neighbouring corridor would be crossed; props line both sides along the whole tunnel.
- 2026-11-01 (later): Level / XP removed, rebirth needs Money (4.14); Kami at 800 studs/s, HUD speedometer removed, upgrade tree Speed branch, Common / Uncommon / Rare cruise 24 / 33 / 48 (4.13); per-distance exhaustion, Track 1 not shortened, no map shift (4.3); Speed Doubler passes removed, Best Roll pedestal kept, per-slot aura / trail with UI (4.16); `RunTrack` biome (4.18); hero landmark LevelOfDetail set ahead of time (BIOME_ENVIRONMENT_SPEC 4.3).
- 2026-11-02: stamina lowered for track-by-track progression, 3 swappable Team slots, vertical blue bar (4.2, 4.3); category stamina x0.9 / x1.1 proposed (4.5). Sensei checkpoints and bonus (4.15).
- 2026-11-03: workshop stat boost replaces passive gain (4.19). UI animations (4.20).
- 2026-11-03: Track 1 balance kept; category info card (4.5); team row, stamina bar look (4.3); upgrade tree Stamina branch (4.6).
- 2026-11-03: team row after the owner's reference image: stamina arc, head breaks out of a dark circle (4.3, TEAM_AND_STAMINA_SPEC HUD).
- 2026-11-03: the 30 avatar models are the only rollable cast for now; event-only characters not rollable, stay in the Index; starter popup (3, 4.21).
- 2026-11-03: section 5 art rulings: Roblox avatar look, closer likeness, unique texture and hair for all 30, target look with hard facets and 0.8 scale, series initials allowed in ids, designs match the source with only the name differing; Lufy keeps the vest. Logos and symbols get small changes, overall design stays.
- 2026-11-03: rebirth gives +5% cruise per level (4.13, 4.14). Upgrade tree Money branch +10% per tier (4.13).
- 2026-11-03: c3 rulings: finish pads may use their biome's palette colour; Track 6 keeps one street-wall row; a team that tires on a track the NPC already finished is an exhaustion (bank and per-distance share paid), not a loss: a loss is decided only at the runner's finish.
- 2026-11-03: every character that can drop has a numerical drop chance. The catch-all Common is "1 in 1" (value **proposed**): it still takes every roll the rarer characters miss, so roll results do not change.
- 2026-11-03: Index and Backpack share one collection card, Backpack gets Sort and Search (4.22). Ninja run for all 5 Leaf characters (4.23).
- 2026-11-04: owner: Market's floating header matches Index and the service row instead of floating high above the stall (4.24, WORLD_REDESIGN_SPEC 7).
- 2026-11-04: owner: Legends cut to at most 2 beside the Race Start gate; Market stall rebuilt in-house with a smaller flat sign, free to start from scratch; `soul_lord` gets no Legend (4.24, WORLD_REDESIGN_SPEC 1, 7).
- 2026-11-04: owner: clear plaza (4.24, WORLD_REDESIGN_SPEC 4, 7): straight service row in the west opening, Rebirth shrine removed (HUD tile stays), Best Roll in a Dojo gap, Market sign replaces its arch, Market reduced to one stall (empty vendor stalls and courtyard removed), path torii, strings, banners, planters, benches and small trees removed, one sky-loop leg moved clear of the Market sign, the stray checker block removed from the Aura stall meshes.
- 2026-11-04: owner: service headers (4.24, WORLD_REDESIGN_SPEC 7): Index, Shop, Potions, Market, Sensei, Race Start and YOUR DOJO float a bold white italic label over a coloured emblem; the pills and arrows go; the flat signs stay.
- 2026-11-03: first impression pass (4.24, changes BIOME_ENVIRONMENT_SPEC 2.1): loading screen waits for what a player sees first, 8 s minimum; Market and Race Start marked in bold; plaza petals, ambience, solid sakura trunks, Index icon without a car. The Sea Legend on the plaza is Lufy (`sea_captain`), not `sea_gold`.
- 2026-11-03: orchestrator defaults, owner accepted: first auto-roll waits about 5 s after a starter pick; Daily panel does not auto-open until the first run ends (4.24). Orchestrator default: Studio-only `TestSaveKey` test saves (4.24).
- 2026-11-03: track loading: Tracks 1-5 before load-in, the rest behind the game by player proximity (4.25, not built yet).
- 2026-11-03 owner: doc trimmed; superseded text removed, no live rule changed.
- 2026-11-04: owner: auras and trails can be bought more than once, up to 3 copies of each at full price; the inventory holds the copies and one copy is worn on one team slot (4.13, TEAM_AND_STAMINA_SPEC).
- 2026-11-04: owner: admin test commands `/narito` and `/newplayer` (4.13).
- 2026-11-04: owner: new players start with auto-roll off and a spotlight tutorial turns it on (4.21).
- 2026-11-05: owner: boss event gains a 1 minute preparation with a team HUD, Big Raga rises at 1:00 and the fight runs to 8:00, late joiners get an auto-chosen team until 3:00, team damage is the Sidekick average times a capped speed scale (replaces speed not changing damage), boss HP locks at 3:00, a red event header and a server-wide red chat message mark the spawn (4.37).
- 2026-11-05: owner: Sidekick summon shows actual models; portraits only in the Sidekick index and Bag equip (4.36).
- 2026-11-05: owner: Big Raga Sidekick drops from a boss defeat at 0.001%; Sidekicks page in the Index (4.36, 4.37).
- 2026-11-05: owner: auto-roll pauses only for participants; arena has a leave option; players in a duel can teleport in (4.37). Owner confirmed the 12-Sidekick pool's rates from the roster session (Legendary 1% each, Mythic 0.5% each, Secret 0.001% each; Pochito Common, Kaizel and Igriz Mythic), to be written into 4.36 with its table when its art is approved.
- 2026-11-05: owner: the Big Raga Sidekick drop may overflow the Sidekick bag (4.37). Summon screen accepted as a placeholder; its visuals follow a 30 minute rotation of the characters in the gacha pool, not yet specified.
- 2026-11-05: owner: 12-Sidekick pool (roster session's table) and a global 30 minute summon rotation with a hidden Secret (4.36).
- 2026-11-05: owner: Big Raga's spawn takes 2-3 seconds with the HP bar; each of its attacks takes 5% stamina from running characters; players get a wider FOV in the event and Sidekicks and their attacks must read clearly (4.37). Pity and banner work belong to the summon redesign session.
- 2026-11-05: owner: Big Raga's shout lowers players' damage for 5 seconds; its wheel turn gives it 10% damage reduction; both show as status effects under the HP bar (4.37).
- 2026-11-05: owner: Sidekick summon pity, Mythic at 300 and Legendary at 100 (4.36), relayed by the summon redesign session; replaces the spec's no-pity line for Sidekicks only.
- 2026-11-05: owner: pity details (Mythic resets only its own count, Mythic wins a tie, the tutorial summon counts, Secrets are independent); boss exhaustion view (4.36, 4.37).
- 2026-11-05: owner: summon page redesign from a new reference, this page only; Mythic pity at 300 carrying across rotations (replaces no pity); the Secret shows as a silhouette; rotation timer on the page (4.36).
- 2026-11-05: owner: Mythic pity 300 and Legendary pity 100 approved, with a Legendary pity bar; Details shows the live Secret's silhouette, rarity and chance, with no name column; the live Secret's id may reach clients (4.36).
- 2026-11-05: owner: Rare models join the summon poster with rates shown in it; the Secret moves to Details; a summon reveal in the style of anime tower defense games, original effects (4.36).
- 2026-11-05: owner: the spawn warning is flashing text with no border or background; Roblox chat notes each Big Raga attack, shout and wheel turn for players in the event; in the plaza the invite shows for 3 seconds, then teleporting stays open from the top-left Boss button, reading (Active), glowing and pulsing in size (4.37).
- 2026-11-05: owner: boss bar layout with a colour-coded Drop list of Relic rates and Big Raga's rate in black (4.37, `BOSS_EVENT_SPEC`).
- 2026-11-05: owner: VIP gets 10% off Sidekick summons (4.36), relayed by the monetization session, reversing the earlier no-discount line. That session creates all 5 products.
- 2026-11-05: owner: exhaustion camera hovers above the runner, replacing the front aerial view (4.37).
- 2026-11-06: owner: auto sell takes everything at or under N, new discoveries too; a full bag keeps auto selling and keeps warning (4.41).
- 2026-11-06: owner: a team bonus depends on the team alone, so an event's bonus comes from the event team (4.37); an auto sell button under the roll, with auto roll (4.41).
- 2026-11-09: owner: admin runner Kami has infinite stamina, wears Narito's model and runs NinjaRun (4.13); the VIP title is hidden while running (4.39).
- 2026-11-10: owner: the Index anime look goes game-wide, boss event UI included (4.42).
- 2026-11-10: owner: spacing standard for every panel: one header, toolbar row, 16/12 insets, five text sizes, footer bar (4.42, `docs/UI_SPACING_AUDIT.md`).
- 2026-11-09: owner: the Index anime skin is recorded, and Quests takes the same look (4.42).
- 2026-11-10: owner: panels 1.3 x wider at 1200 x 620 (4.42); spawn becomes an enclosed cyber dojo that hides the tracks until racing, and its theme reaches the player Dojos and the loading screen (4.24); boss Team HUD in the Versus look and rewards popup as the R1 Victory banner (BOSS_EVENT_SPEC). Button icons: original art in gold-frame tiles (not colour coded) and the L2 left block layout (4.40).
- 2026-11-09: owner: auto sell lives in Settings only, the roll view and under-roll buttons are removed; a sold roll shows no sale UI, only the Money gain (4.41).
- 2026-11-05: owner: boss start: team saved from the last event, average stamina on the team HUD, X to close with at least 1 character, red warning, display-only team run, Edit Team button, jump and smoke cutscene with the fight at 3 s, no team edits for late joiners, 5,000 HP per player, event timer, red and yellow animated damage numbers (4.37).
- 2026-11-05: owner: playtest notes: Big Raga's rise is 1.5 s, replacing 2-3 s; Bosses button and popup; separate event roster on the minibar, greyed with a revive fill during the wait (4.37). Sidekick and Relic click menu, character picker, sale confirmation (4.36). Relics sell for Money; Index Relics page (4.38). Auto icon stays green, arrows spin when on (4.40). Red fading BAG FULL text replaces the banner; click and mass sell of spares (4.41).
- 2026-11-05: owner: enemies much faster. A Common does not outrun the Track 1 enemy and a Rare is about level with it; NPC formula `48 x 1.363^(n-1)` (placeholder), replacing `16 x 1.51^(n-1)` and the 2026-11-03 "Track 1 balance kept" (4.13).
- 2026-11-04: owner: Tracks panel is one list of long horizontal cards with a road screenshot, a brief anime-context definition, recommended speed and enemy name; a card click picks the checkpoint; no 3D render, detail pane or START HERE (4.15).
- 2026-11-19: owner: the Summon page matches the owner's reference image 1:1 (4.45 "Summon 1:1 reference"); Team Select is being redrawn separately.
- 2026-11-20: owner approved the Summon 1:1 page from the Studio capture (4.45 "Summon 1:1 reference").
- 2026-11-20: owner approved the Team Select redesign from the Studio draft (4.45 "Team Select night dojo"): night-dojo plate, two-tier lacquer altars with gold-orange top rings, real models in an idle stance with breathing, Makimono layout with the Summon parchment scroll look, drawn icons (assets/ui/team_icons).
- 2026-11-20: owner approved the audit fixes (unattended night run; tunable values cite the line that marks them):
  - 4.41 auto sell starts on at N = 1 (Commons) for brand new saves only; written saves keep theirs. Bag full tip on the first BAG FULL of a session (4.21 style, no dim). Common sale price $5 -> $2 (4.41 "prices **proposed**", BAG_AND_AUTOSELL_SPEC).
  - 4.3 with Auto on, the next run starts by itself 3 s (**proposed**) after the team tires; the idle kick still applies (TEAM_AND_STAMINA_SPEC).
  - 4.2 kept rolls fill empty Team slots, never filled ones; while running they wait for the player to be on foot (TEAM_AND_STAMINA_SPEC).
  - Rare `Chance` db_scholar 1,000 -> 600, ds_thunder 4,000 -> 700, mha_icefire 13,000 -> 1,500 (CHARACTER_GACHA_SPEC "Placeholder `Chance`", inside the Rare band 500-13,000).
  - Turbo luck x10 -> x30 (section 3 table "turbo luck every 10th roll x10 (placeholder)"; `UpgradeConfig.BASE_TURBO`, CHARACTER_GACHA_SPEC).
  - Stamina Uncommon 15.5 -> 17, Rare 18 -> 21 (4.3 "in-between values proposed"); Common stays 13.5.
  - NPC speed Tracks 2-8 -> 56 / 66 / 88 / 130 / 190 / 280 / 410 studs/s; Tracks 1, 9 and 10 keep `48 x 1.363^(n-1)` (4.13 "NPC formula, placeholder"; NPC_RIVAL_SPEC, TRACKS_AND_BIOMES_SPEC).
  - Power-up mix 50/50 -> 70% Stamina / 30% Speed (POWERUP_SPEC "Type 50/50 ... (**proposed**)").
  - Rebirth price x10 each up to rebirth 7, then x4 (4.14 "x10 each after (placeholder)").
  - Checkpoint bonus cap x2 -> x3 (4.15 "placeholders +10% per track, cap x2").
  - Saitamo stamina 27 s -> 6 s, speed 350 unchanged (4.39 "Mythic look and stamina (**proposed**)"; MONETIZATION_SPEC).
  - Quest names "Finish 3 races" / "Finish 20 races" -> "Win 3 races" / "Win 20 races": the count was always track wins.
  - 4.36 Summon, Bosses, the plaza SIDEKICKS sign and the Bag's Sidekicks and Relics tabs hidden until rebirth 1.
  - 4.20 REDUCED EFFECTS starts on for low graphics levels (1-3) and small touch-only screens when not chosen this session.
  - Fixes with no rule change: Daily popup cards held at the top-left on the join popup (only Day 7 showed); the "+$X" money float starts right of the Money text, clear of the left column; loading screen bar colours moved to the palette (UiTheme.Dojo Cyan and Sakura).
  - Not changed, waiting on the owner: Dojo look on every screen, potion length (4.7 15 min vs spec 60 s), Quick Setup effective vs base cruise, Speed III BestTrack 2 gate, early tier prices, soft cap, new-player boost, guaranteed Rare by roll 10, rebirth luck table.
