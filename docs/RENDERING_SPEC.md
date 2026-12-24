# Rendering Spec

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/LightingConfig.luau:2` (section 1), `src/shared/TrackBuilder.luau:457` (section 2),
`src/server/Main.server.luau:190` (section 1, start order).

Related specs (cross-reference, not repeated here): `docs/BIOME_ENVIRONMENT_SPEC.md` section 5 (per-zone client
atmosphere), section 5.4 (World 2 band-edge haze) and section 8 (performance and the REDUCED EFFECTS quality hook);
`docs/WORLD2_SPEC.md` "Track lighting"; `docs/BOSS_EVENT_SPEC.md` (arena lighting and boss effects).

`DD` = `docs/GAME_DESIGN_REQUIREMENTS.md`. Rulings of 2026-11-30: `docs/audit/2026-11-29/rulings-2026-11-30.md`
("Perf" rows). Audit details: `docs/audit/2026-11-29/performance.md` (PERF-04 to PERF-07, PERF-11).

## 1. Lighting baseline

The server sets one lighting baseline for the whole place. Biomes never change the server's `Lighting`; their sky and
light changes are client-local (DD 4.9, lines 151-154: "Biome sky and light changes are client-local only; the
server's `Lighting` stays untouched."). The plaza follows the same rule (DD 4.24, lines 344-345).

### Start order

- `src/server/Main.server.luau:189-196`: the "Lighting" start step calls `LightingConfig.Apply()`. It runs before the
  "WeatherService" step (`src/server/Main.server.luau:205`), so the weather snapshot holds this baseline.
- `src/server/WeatherService.luau:103-112`: `WeatherService.Start` snapshots `ClockTime`, `Brightness`,
  `OutdoorAmbient` and the sky props; a clear weather restores them (`src/server/WeatherService.luau:25-32`).
- The step is `Required = false` (`src/server/Main.server.luau:192`): a failure there does not stop the server.

### Lighting properties (`src/shared/LightingConfig.luau:9-19`)

The code comment calls every number a placeholder (`src/shared/LightingConfig.luau:2`). No owner ruling sets them, so
all are **proposed**.

| Property | Value | Ref |
|---|---|---|
| Brightness | 2.8 **proposed** | `LightingConfig.luau:10` |
| Ambient | RGB 40, 42, 52 **proposed** | `:11` |
| OutdoorAmbient | RGB 112, 118, 136 **proposed** | `:12` |
| ShadowSoftness | 0.12 **proposed** | `:13` |
| EnvironmentDiffuseScale | 1 **proposed** | `:14` |
| EnvironmentSpecularScale | 1 **proposed** | `:15` |
| ExposureCompensation | 0 **proposed** | `:16` |
| ClockTime | 14.5 **proposed** | `:17` |
| GlobalShadows | true (server); clients may turn it off locally, section 7 | `:18` |

### Post effects (`src/shared/LightingConfig.luau:22-42`)

Each effect is found by name under `Lighting`, or made when missing (`src/shared/LightingConfig.luau:44-61`). Lighting
holds one Atmosphere only: an existing one is reused whatever its name (`:52-53`). The names `Grade`, `Bloom` and
`SunRays` are a contract: `Client/BiomeEnvironment` blends these three by name
(`src/client/BiomeEnvironment.client.luau:94-98`).

| Effect (Name) | Values (all **proposed**) | Ref |
|---|---|---|
| ColorCorrectionEffect (`Grade`) | Saturation 0.18, Contrast 0.15, Brightness 0.01, TintColor RGB 255, 250, 244 | `:23-27` |
| BloomEffect (`Bloom`) | Intensity 0.7, Size 28, Threshold 1.4 | `:28` |
| SunRaysEffect (`SunRays`) | Intensity 0.06, Spread 0.6 | `:29` |
| Atmosphere (`Atmosphere`) | Density 0.28, Offset 0.2, Haze 0.3, Glare 0.1, Color RGB 190, 206, 232, Decay RGB 110, 120, 140 | `:30-41` |

### Who else writes Lighting

- `WeatherService` (server) during a weather event, then restores the baseline (above).
- Client-local only: `Client/BiomeEnvironment` per zone (BIOME_ENVIRONMENT_SPEC 5); the Sidekick summon preview saves
  and sets neutral portrait lighting (Brightness 1.6, Ambient and OutdoorAmbient RGB 140, 140, 150, Exposure -0.15,
  GlobalShadows off) and restores it after (`src/client/SidekickUi.client.luau:409-424`; values **proposed**).

## 2. Track part materials

`src/shared/TrackBuilder.luau` builds every road piece with `newPart` (`src/shared/TrackBuilder.luau:317-332`; default
material SmoothPlastic).

| Part | Material | Ref |
|---|---|---|
| Road slab (`Road<i>`) | Asphalt **proposed** | `src/shared/TrackBuilder.luau:457` |
| Walls | Concrete **proposed** | `src/shared/TrackBuilder.luau:476` |
| Supports | Concrete **proposed** | `src/shared/TrackBuilder.luau:503` |
| WinPad | Neon | `src/shared/TrackBuilder.luau:570` |

Road slab thickness 2 studs (`ROAD_THICKNESS`, `src/shared/TrackBuilder.luau:49`, **proposed**); ground top at -1
(`GROUND_TOP`, `:53`). Road colours come from the biome theme (`colors.Road`), not from this spec.

## 3. Shadows

DD 7 line 1100 (fixed, owner 2026-11-30, approved as recommended): "`CanTouch` only on WinPads; flat road slabs cast no
shadows; at most 3,500 shadow casters within 1,024 studs."

- A flat road slab is a `Road` part with no `Support<i>` sibling (the audit's check, PERF-05).
- Shadow casters are counted within 1,024 studs of any 400-stud road sample (PERF-05 `shadow_casters_in_radius`).
- Code today:
  - Biome props: only a prop over 30 studs across casts (`src/shared/BiomeDressing.luau:272-279`,
    `src/server/BiomeAssets.luau:176-179`; BIOME_ENVIRONMENT_SPEC 8). A def's `CastShadow` overrides it.
  - Tunnel light strips and their SurfaceLights cast no shadow (`src/shared/Tunnel.luau:582`, `:610`).
  - Road, walls and supports keep the Roblox default `CastShadow = true` (`newPart`,
    `src/shared/TrackBuilder.luau:317-332`). See Open.

## 4. Lights

DD 7 line 1101 (fixed, owner 2026-11-30): "Lights: at most 24 within 256 studs and at most 128 within 1,024 studs."
Counted around any road sample (PERF-06 `lights_near`, `lights_in_radius`).

Code today:

- Tunnel ceiling strips every `LightEvery` studs (default 24, `src/shared/Tunnel.luau:568`); every strip stays Neon, and
  every `LIGHT_STRIDE` = 3rd ceiling strip holds one SurfaceLight (attribute `Lit`) (Range 40, Brightness 2, Angle 120,
  colour CFE8FF; `src/shared/Tunnel.luau:50-55`, `:604-611`; **proposed**; was Range 20 on every strip, PERF-06), plus
  side rows on every `SIDE_LIGHTS` = 3rd strip (`src/shared/Tunnel.luau:44`).
- Flicker: one lit strip in `FLICKER_EVERY` 4 (by `Lit`; with a light on every 3rd strip, about 1 strip in 12)
  flickers within `FLICKER_DISTANCE` 300 studs of the camera, stepped `FLICKER_HZ` 20 times a second over those strips
  only (`src/client/BiomeEnvironment.client.luau:714-765`; placeholders in the code, **proposed**; was one strip in 11,
  checked every Heartbeat). (Range and flicker follow the code: owner 2026-12-24, "go ahead with your rulings to the questions".)
- The audit measured 73 lights within 256 studs and 482 within 1,024 studs (PERF-06). See Open.

## 5. CanTouch

DD 7 line 1100 (fixed): "`CanTouch` only on WinPads". The approved check counts the parts under each track model
(PERF-05 `touch_only_on_pads`).

Code today:

- WinPad: `CanTouch = true` (`src/shared/TrackBuilder.luau:572`); `MoneyService` listens to its `Touched`
  (`src/server/MoneyService.luau:356-366`), but a touch pays nothing: a track is paid once, at its finish, by
  RaceService (`MoneyService.PadTouched`, `:343-348`; rules audit ECON-11, commit 6ae63a87).
- Track start part: `CanTouch = false` (`src/shared/TrackBuilder.luau:628`).
- Biome visual parts: `CanTouch = false` (`src/shared/BiomeDressing.luau:112-117`).
- Tunnel bands and strips: `CanTouch = false` (`src/shared/Tunnel.luau:531`, `:581`).
- Road, walls and supports keep the default `CanTouch = true` (`newPart`). See Open.
- Outside the track models, two kinds of parts rely on `Touched`: the spawn-area pads
  (`src/server/RunnerService.luau:629-641`) and the world gates (`src/server/WorldTravel.luau:429-438`). See Open.

## 6. Model wrappers

DD 7 line 1099 (fixed): "No one-part Model wrappers around props."

Code today: `BiomeDressing.place` wraps every prop in a Model (`src/shared/BiomeDressing.luau:202-205`); heroes clone
the `HeroLodTemplate` Model. The audit counted 12,706 one-part wrappers in World 1 (PERF-04). See Open.

## 7. REDUCED EFFECTS

The setting is Settings > REDUCED EFFECTS: the player attribute `ReduceEffects`, not saved.

- Toggle: `src/client/RollToast/RacerUiController.luau:2261-2266`.
- Low-end default (DD 4.20, lines 276-278): "while the player has not chosen REDUCED EFFECTS this session (the toggle
  is not saved), it starts on when Roblox's graphics level is 1-3 or the device is touch-only with a small screen
  (shorter side 500 px or less, **proposed**). The toggle still flips it." Code:
  `src/client/RollToast/RacerUiController.luau:2267-2276`.
- UI motion: `Client/UiMotion` treats Roblox Reduced Motion or `ReduceEffects` as reduced
  (`src/client/UiMotion.luau:28`; DD 4.20, lines 265-266). Roblox Reduced Motion is read only from
  `GuiService.ReducedMotionEnabled` (`UiMotion.ReducedMotion`, `:18-20`) (owner 2026-12-24, "go ahead with your rulings to the questions").
- Biomes (DD 4.9, line 154: "Heavy layers follow the REDUCED EFFECTS setting."). What turns off is listed in
  BIOME_ENVIRONMENT_SPEC 8 "Quality hook": zone and landmark particles, one-shots, per-zone post-FX (Grade, Bloom,
  SunRays stay at the section 1 baseline), client-local `GlobalShadows = false`, mesh prop shadows, every second
  tunnel strip, the tunnel flicker, `BiomeEffect` beams and lights, and far hero detail. Code:
  `src/client/BiomeEnvironment.client.luau:228`, `:239`, `:632-638`, `:644-661`, `:690`, `:709`, `:726-741`.
- Boss effects (DD 4.37, line 528): "the in-game Effects setting (the `ReduceEffects` toggle) and Roblox Reduced Motion
  turn boss visual effects off completely (no particles, beams, circles, trails, flashes, light pulses or camera
  shake ...). Gameplay telegraphs stay in both modes". Details: `docs/BOSS_EVENT_SPEC.md`.
- World 2 edge haze (DD 7 line 1102, fixed): "World 2 edge haze: at most 3 layers under REDUCED EFFECTS." Code today:
  `EdgeHaze.Layers(reduced)` returns one layer per band, 9 bands, in the normal look, and only the `REDUCED_STEPS`
  { 1, 5, 9 } (3 layers) when `reduced` (`src/shared/EdgeHaze.luau:142-167`); `Client/EdgeHaze` passes the player's
  `ReduceEffects` attribute and rebuilds when it changes (`src/client/EdgeHaze.client.luau:54-57`, `:95-107`), so the
  haze follows REDUCED EFFECTS (PERF-07; owner 2026-12-24, "go ahead with your rulings to the questions").
- Runner effects (DD 7 line 1106, fixed): "Runner effects at most 400 particles per runner". Code today:
  `RunnerEffects` has no cap and does not read `ReduceEffects` (PERF-11). See Open.
- Elf Mage arena real lights (DD 4.37 "Her colosseum, C", line 487, owner 2026-11-30; change log 2026-11-30 entry, line 1133;
  `docs/BOSS_EVENT_SPEC.md` "Colosseum C" REDUCED EFFECTS): "Under REDUCED EFFECTS (the `ReduceEffects` toggle) her
  arena's glow is off, and so are its real lights (owner 2026-11-30): the 8 torches and the pool spot (her key, rim
  and staff light are hers, not the arena's); they go off at once when the toggle goes on and come back when it goes
  off, live, with no rejoin; with REDUCED EFFECTS off they behave as before, dimming with her strike." Code: the 9
  Arena lights are set `Enabled = false` (never destroyed) and back on live (`src/client/BossMageArenaView.luau:17-22`,
  `:111-122`, `:449`; commit 1761ae8b; UI test `ui_boss_mage_arena_lights_reduced`).

## 8. Other approved budgets

DD 7 lines 1091-1107 (owner 2026-11-30, approved as recommended) also fix the race route lookup, late track build,
terrain, streaming hook, race route payload, idle duel tick and theme-module budgets. They are owned by
TRACKS_AND_BIOMES_SPEC, BIOME_ENVIRONMENT_SPEC 3 "Budget" and the code areas named in the rulings table; this spec
does not restate them. Checks: `tools/lune/perf_budget.luau` (red budget tests, commit 468df7cc), the PERF groups of `tools/lune/biome_harness.luau`, the
Studio perf tests.

## Open

- Shadows: DD 7 line 1100 "flat road slabs cast no shadows; at most 3,500 shadow casters within 1,024 studs". Road
  slabs keep default `CastShadow = true` (`src/shared/TrackBuilder.luau:317-332`, `:451-458`); audit worst 4,980.
  Ruling "Perf: CanTouch / shadows" (PERF-05).
- CanTouch: DD 7 line 1100 "`CanTouch` only on WinPads". Road, wall and support parts keep default `CanTouch = true`
  (`src/shared/TrackBuilder.luau:317-332`); audit 19,441 in World 1. Ruling PERF-05.
- CanTouch scope (question): the spawn-area pads (`src/server/RunnerService.luau:629-641`) and world gates
  (`src/server/WorldTravel.luau:429-438`) need `Touched` but are not WinPads. The approved check counts only track
  models; the DD line has no scope. Owner to confirm the rule covers track parts only.
- Lights: DD 7 line 1101 "at most 24 within 256 studs and at most 128 within 1,024 studs". Tunnel strips
  (`src/shared/Tunnel.luau:566-598`) give 73 / 482 (audit). Ruling "Perf: lights" (PERF-06).
- Model wrappers: DD 7 line 1099 "No one-part Model wrappers around props". `src/shared/BiomeDressing.luau:205`
  wraps every prop. Ruling "Perf: Model wrappers" (PERF-04).
- Fixed: edge haze, DD 7 line 1102 "at most 3 layers under REDUCED EFFECTS". `EdgeHaze.Layers(reduced)` returns 3
  layers when reduced (`src/shared/EdgeHaze.luau:142-167`) and `Client/EdgeHaze` passes `ReduceEffects`
  (`src/client/EdgeHaze.client.luau:54-57`, `:95-107`). Ruling "Perf: edge haze" (PERF-07). Spec amended to the code (owner 2026-12-24, "go ahead with your rulings to the questions").
- Runner particles: DD 7 line 1106 "Runner effects at most 400 particles per runner". No cap in
  `src/shared/RunnerEffects.luau`; audit worst 599. Ruling "Perf: particles, duel tick, themes" (PERF-11).
- Fixed (commit 1761ae8b): Elf Mage arena real lights. The ruling is in DD 4.37 "Her colosseum, C" (line 487) and
  BOSS_EVENT_SPEC "Colosseum C"; the 8 torches and the pool spot go `Enabled = false` under REDUCED EFFECTS and back on
  live (`src/client/BossMageArenaView.luau:111-122`, `:449`).
