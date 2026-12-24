# Panel Art and Gifting: runner auras and trails

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/ServerTest/RunnerEffectTests.luau:2-4`, `src/server/ServerTest/Scenarios.luau:13009`.

The name comes from IVS, where this spec covered Market art, gifting and the car's aura and trail effects (car ->
character: IVS "chassis" is the runner's root part, IVS `EquippedAura` / `EquippedTrail` are now the per-slot
attributes `Slot<n>Aura` / `Slot<n>Trail`). The file never existed in this repo. The only rule the code cites from it
is the runner effect rule quoted in `src/server/ServerTest/RunnerEffectTests.luau:2-4`:
"Effects attach to the chassis, have no collision, and never change mass or controls. Equip, respawn and skin
replacement preserve the server-owned EquippedAura/EquippedTrail attributes". This spec covers that rule.
Elsewhere:

- Panel art (Market look): DD 4.42 and 4.46 ("Market: Trails tab, grid left, detail card right, the picked item
  stamped with a seal"), `docs/UI_SCROLL_SPEC.md`, `HUD_LAYOUT_SPEC` section 2 "Market".
- Gifting: `docs/GIFT_SPEC.md` (DD 7 "Missing specs"). No code gifts auras or trails today (`src/server/GiftService.luau`
  has no aura or trail product).
- Per-slot equip and the cruise bonus: DD 4.13, `docs/TEAM_AND_STAMINA_SPEC.md` "Per-slot aura / trail".

## 1. Items

DD 4.13 (lines 186-188): "Auras and trails: one aura and one trail equippable per team slot; each slot's aura and trail
scale only that slot's character (damped, as `RaceConfig.ItemCruiseMulti`). A player may own up to 3 copies of each
aura and each trail, each copy at the item's full price (owner 2026-11-04); one copy is worn on one team slot."

| Kind | Id | Price (Money) | Item multi | Ref |
|---|---|---|---|---|
| Aura | `azure_aura` | `PayoutCurve.Cost(2500, 1)` | 1.2 | `src/shared/MarketConfig.luau:11-14` |
| Aura | `ember_aura` | `PayoutCurve.Cost(2500, 2)` | 2 | `:20-23` |
| Aura | `galaxy_aura` | `PayoutCurve.Cost(2500, 3)` | 3 | `:29-32` |
| Trail | `rainbow_trail` | `PayoutCurve.Cost(500, 1)` | 1.5 | `:40-43` |
| Trail | `solar_trail` | `PayoutCurve.Cost(500, 2)` | 2 | `:49-52` |
| Trail | `void_trail` | `PayoutCurve.Cost(500, 3)` | 3 | `:58-61` |
| Trail | `frost_trail` | `PayoutCurve.Cost(500, 4)` | 4 | `:67-70` |
| Trail | `prism_trail` | `PayoutCurve.Cost(500, 5)` | 5 | `:76-79` |

- Prices and item multis are **proposed** (no DD number).
- The cruise effect is damped: `1 + ITEM_CRUISE_DAMP x log10(item multi)`, `ITEM_CRUISE_DAMP = 0.5`
  (`src/shared/RaceConfig.luau:11`, `:34-39`; **placeholder**, owner 2026-10-28 in the code comment). The server
  applies it; the effect visuals below never change speed.
- `MAX_COPIES = 3` (fixed, DD 4.13 owner 2026-11-04; `src/shared/MarketConfig.luau:159`). Three slots, server
  attributes `Slot<n>Aura` / `Slot<n>Trail` (`:156-163`).
- `ascended_aura` has an effect profile but is not a Market item; only the VFX showcase shows it
  (`src/shared/RunnerEffects.luau:844`, `:1285-1291`).

## 2. Effects on the runner

- Every Market aura and trail has an authored effect profile of `Trail` ribbons and `ParticleEmitter`s
  (`src/shared/RunnerEffects.luau:77-997`), from drawn textures (`:12-30`).
- Effects attach to the runner's root part (in Anime Run the rig's Torso, `docs/WORLD_REDESIGN_SPEC.md` section 2:
  "Auras and trails attach to the runner's Torso instead of the car"), never to the skin
  (`src/shared/RunnerEffects.luau:2`, `:1110-1116`).
- The server adds only `Attachment`, `Trail` and `ParticleEmitter` instances, in a `MarketEffects` folder and on
  attachments marked `MarketEffect`: no parts, no collision, no mass, no change to controls (`:3-5`, `:1216-1234`).
- The runner wears the active slot's aura and trail: `RunSlot` while auto racing, else slot 1
  (`src/server/RunnerService.luau:256-259`; DD 4.13). Applied when the runner is built (`:300`), when the shown character
  changes (`:482-503`), and when the active slot's `Slot<n>Aura` / `Slot<n>Trail` attribute changes (`:646-656`).
  The boss event team rigs wear each slot's items too (`src/client/BossTeamRig.luau:60`).
- Equip, respawn and a mid-race character switch keep the server-owned slot attributes; the effects are rebuilt on the
  new runner (RunnerEffectTests `respawn_equipped_trail_kept`, `switch_aura_on_torso`). Unequip leaves no effect
  (`unequip_no_effect_left`).
- Motion (orbits, rings, volume emission) plays on the client only (`src/client/RunnerEffectMotion.client.luau:1-5`).
  Under reduced motion (Roblox setting or REDUCED EFFECTS) the attachments stay at rest (`:30-38`; DD 4.20).
  As built (written into this spec by the owner 2026-12-24, "go ahead with your rulings to the questions"; rates and sizes **proposed**, read from each
  attachment's attributes set by `Shared/RunnerEffects`):
  - Only Attachments tagged `RunnerFxMotion` (`RunnerEffects.MOTION_TAG`) move; untagging stops them (`:12-24`). An
    attachment with no `FxBase` CFrame, or with no Parent, is left alone (`:32-35`); at rest means at `FxBase`.
  - `FxMode` paths (`:40-65`): `orbit`, a circle of `FxRadius` at `FxSpin` degrees per second from `FxPhase`, in the
    plane `FxTilt` turns (none: flat round the runner); `orbitZ`, the same circle round the wake, in the plane across
    its z axis; `precess`, a turn in place about the runner's up axis at `FxSpin` degrees per second; `box`, a point
    that jumps each frame to a random spot in the box of half-size `FxBox` round `FxBase`; `ring`, a point that jumps
    each frame to a random spot on the flat ellipse of radii `FxBox.X` and `FxBox.Z`. Any other mode does not move.
- Boss events: runners' auras and trails are toned down so the boss's effects lead (DD 4.37 line 518, owner
  2026-11-12; amounts **proposed** in `docs/BOSS_EVENT_SPEC.md` "Animation rework"). Code: emitter rate x 0.25, trail
  opacity x 0.35 on the drawn copy (`src/client/RunnerView.client.luau:89-101`).
- Budget: DD 7 "Performance budgets" (owner 2026-11-30, approved as recommended): "Runner effects at most 400 particles
  per runner".

## 3. Tests

`runner_effects` (`src/server/ServerTest/RunnerEffectTests.luau`, wired at `src/server/ServerTest/Scenarios.luau:13010`):
Market ladder and prices, a profile per item, equip adds no part and no mass and leaves controls unchanged, the trail
is laid while running and stays on the root, a character switch keeps distance, cruise and aura, a respawn keeps the
trail, unequip clears everything.
The attachments' motion (section 2) is tested offline by `tools/lune/runner_effect_motion_test` (in
`tools/lune/offline_suite`, 2026-12-21): only tagged attachments move; orbit, orbitZ, precess, box and ring paths; at rest
under reduced motion.

## Open

- DD 7 "Performance budgets": "Runner effects at most 400 particles per runner". Code: no cap; `void_trail` alone is
  about 488 steady particles and the worst pair (`ascended_aura` + `void_trail`) about 599
  (`src/shared/RunnerEffects.luau:1159-1214`, `:1273-1284`; `docs/audit/2026-11-29/performance.md` PERF-11). Fix
  pending (PERF-11).
- The name "Panel Art and Gifting" covers no live code beyond runner effects. Owner to confirm that Market art stays in
  DD 4.46 / `UI_SCROLL_SPEC` and gifting in `GIFT_SPEC`, or rename the citation.
- `src/server/ServerTest/RunnerEffectTests.luau:2-4` still quotes IVS terms ("chassis", `EquippedAura` /
  `EquippedTrail`, "design doc ~line 750"); the code uses `Slot<n>Aura` / `Slot<n>Trail` and the Torso (DD 4.13).
  Wording only; behaviour matches.
