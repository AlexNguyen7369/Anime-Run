# Orchestrator goals

Owner's end goals for `/orchestrate` (config `.claude/orchestrator.md`). Only the owner adds, changes or closes a goal.
Game rules stay in `docs/GAME_DESIGN_REQUIREMENTS.md` and the specs.

## Global
- Definition of done (every deliverable): its harness scenarios green, the full harness `[SERVERTEST] END fail=0`, rules
  audit PASS (owner 2026-10-28).
- Owner 2026-10-30 (replaces the per-deliverable full harness): during development each deliverable needs only its
  own targeted scenarios green plus `stylua` / `selene`; tests are a development tool, not a gate that delays work.
  One full compatibility check (full harness `[SERVERTEST] END fail=0` + rules audit) runs once all features are built.

## audio: Full audio rehaul (owner 2026-12-23, design doc 4.58)
Status: active; a0-a4 merged into main (PR #53, 2026-12-23); a5 open: the owner's listen of the 15 licensed picks and the in-game listening pass
Owner-confirmed: 2026-12-23 (plan approved; Hybrid music, saved sliders, rules rewritten, listening page)
Branch: feature/alex/audio-rehaul (lanes feature/alex/audio-mix, audio-cues, audio-world)
Spec: design doc 4.58 and 4.33, docs/AUDIO_SPEC.md
Deliverables:
- a0 | Rules: DD 4.58, AUDIO_SPEC, SAVE VERSION 22 | rules audit PASS; owner approves rule text
- a1 | Proposal samples + listening page | every key rendered within its loudness target; owner approves sounds
- a2 | Mix, sliders, AudioSettings save (lane A) | sliders + save scenarios fail=0; SaveTests v22 green
- a3 | AudioBank + cues: rolls, racing, meta, UI (lane B) | ui_feedback, roll, mute scenarios fail=0
- a4 | Music, ambience, boss, world (lane C) | music state test, EnvironmentTests (W2 audio) fail=0
- a5 | Uploads + ledger, full harness both worlds, owner listening pass | [UITEST]/[SERVERTEST] END fail=0; rules audit PASS
Out of scope: Audio API migration, voice lines, gameplay and economy.

## anime-world: World redesign, every car model scrapped (replaces anime-maps)
Status: active (owner 2026-10-28)
Owner-confirmed: 2026-10-28 (scope); deliverables w1-w5 confirmed by owner 2026-10-28
Branch: feature/alex/anime-world (created on the first task)
Spec: docs/WORLD_REDESIGN_SPEC.md, docs/TRACKS_AND_BIOMES_SPEC.md
Deliverables:
- w1 | Placeholder anime runner on the rail replaces the car body; car physics and car-physics scenarios retired | `runner` + `scrap` scenarios green; full harness `[CARTEST] END fail=0`
- w2 | World layout + anime town plaza hub + 7 Dojo plots (Dojo squad rule) | `world_layout` + `dojo` + `spawn_area` green
- w3 | Track tests for Tracks 1-10, then layouts 1-10 at 984 x F x 1.25^(n-1) (F = 3) along the spiral, each researched from its anime (spec References) | every track test + chain green
- w4 | Biome themes 1-10, researched from public info on each anime and matched closely within section 5 | `environment` + clearance green; IP check PASS
- w5 | Rules audit PASS on the integration branch | `RULES AUDIT: PASS`
Out of scope: final character art, Robux products, merging into `main`.

## core: Core Anime Run gameplay from the design docs
Status: active, priority 2 (after `biomes`, owner 2026-10-30)
Owner-confirmed: 2026-10-30 ("develop core features explained in design docs")
Branch: feature/alex/anime-world (same integration branch)
Spec: docs/TEAM_AND_STAMINA_SPEC.md, docs/CHARACTER_GACHA_SPEC.md, docs/NPC_RIVAL_SPEC.md
Deliverables:
- c1 | Team of 3 + stamina + swap + run end by exhaustion + HUD (TEAM_AND_STAMINA_SPEC Team, Stamina, Swap, Run end, HUD) | its spec tests green
- c2 | Runner categories, Stamina stat point, Stamina potion, team bonus (series / preset) (TEAM_AND_STAMINA_SPEC, CHARACTER_GACHA_SPEC Series and preset teams) | its spec tests green
- c4 | Workshop stat boost (owner 2026-11-03, design doc 4.19, WORLD_REDESIGN_SPEC 5): chosen stat, squad rarity %, level scale, passive gain removed | stylua / selene clean, lune check of Workshop.Boost, Studio smoke when a Studio is connected (tests paused, owner 2026-11-01)
- c5 | Track enemies and indicator (owner 2026-11-03, design doc 4.26, NPC_RIVAL_SPEC): names and indicator first, then 9 new enemy models | stylua / selene clean, `npc` + `ui_billboards` checks green, Studio screenshot of the indicator, models in game
- c6 | Enemy showdown banners (owner 2026-11-04, design doc 4.28) | `ui_showdown` green, screenshot of both banners
- c7 | Defeated Enemies page in the Index (owner 2026-11-04, design doc 4.29) | `ui_defeated` green, screenshot
- c3 | Full compatibility check: owner 2026-10-30, the owner runs it manually when they approve; not an orchestrator task; (owner 2026-11-04) includes animated runs with aura and trails: no frame glitches or mesh bugs (`ui_run_visual`, captures reviewed)
Out of scope: final character art, Robux products, merging into `main`.

## biomes: Full anime biome worlds for all 10 tracks (priority 1)
Status: active, priority 1 (owner 2026-10-30)
Owner-confirmed: 2026-10-30 ("re-engineer the full biomes and environments of all tracks ... end to end")
Branch: feature/alex/anime-world
Spec: docs/BIOME_ENVIRONMENT_SPEC.md (to be written first), docs/TRACKS_AND_BIOMES_SPEC.md
Target: each track is a full world, not props along a road: shaped Terrain + water, custom in-house 3D meshes (Blender /
Studio generation) and free Creator Store assets (owner 2026-10-30), per-zone client atmosphere (sky, lighting, fog, colour grade, particles), ambient audio. Inspiration
from public anime Roblox games (general style only, nothing copied); section 5 safeguards hold.
Deliverables:
- b0 | BIOME_ENVIRONMENT_SPEC written (layers, budgets, pipeline, per-biome art direction) | owner reads it (DONE 2026-10-30, approved, merge 19ad0bf)
- b1 | Environment framework: terrain + water builder, zone atmosphere client, ambient audio, mesh asset pipeline | its targeted scenarios green
- b2 | Biomes 1-10 built end to end on the framework, one track at a time (owner 2026-10-30) | `environment` green; screenshots per track; owner visual review in Studio (owner 2026-10-31: Tracks 4-10 without per-track approval, reviewed together at the end)
Out of scope: gameplay changes, track layout changes (w3 layouts stay).

## char-art: Draft models for the 30 launch characters
Status: active (owner 2026-11-03)
Owner-confirmed: 2026-11-03 (a1-a3 chibi drafts retired by a4)
Branch: feature/alex/anime-world
Spec: docs/CHARACTER_GACHA_SPEC.md, design doc section 5
Deliverables:
- a4 | Avatar-style pilot (owner 2026-11-03, replaces chibi): Team Seven trio `leaf_hero`, `leaf_avenger`, `leaf_medic` in `assets/characters_avatar/` | 4 renders each; owner approves the look
- a5 | Other 27 characters in the approved avatar style | every id has 4 renders; rules-auditor sign-off; owner visual review
- a6 | The 30 models in game (owner 2026-11-03): uploaded, drawn by RunnerFactory; event-only not rollable; starter choice popup (design doc 4.21) | Studio check of a run, preview and popup
- a7 | Painted, unique look for all 30 (owner 2026-11-03): `tools/blender/paint/char_<id>.py` with its own hair for every id; re-export and re-upload | 4 renders each, contact sheet, owner visual review
Out of scope: R15 skeleton rigging and authored animation (runners use the procedural 6-part swing), models for the 3 event characters.

## first-impression: The first 30 seconds wow a new player (design doc 4.24)
Status: active (owner 2026-11-03: "continue these deliverables")
Owner-confirmed: 2026-11-03
Branch: feature/alex/anime-world
Spec: design doc 4.24, WORLD_REDESIGN_SPEC 7, BIOME_ENVIRONMENT_SPEC 2.1
Deliverables:
- fi1 | Plaza and Dojo meshes, golden-hour zone 0, sky loop, logo loading screen that waits for client assets | `world_layout`, `spawn_area`, `dojo`, `workshop` green; Studio check; rules audit PASS
- fi2 | Wayfinding: Market and Race Start clearly marked in bold (owner) | Studio shots from spawn; targeted scenarios above green
- fi3 | First join: camera reveal, lighter starter dim + in-world reveal, petal trail to the gate, Daily held until the first run ends, gate burst | Studio check on a fresh save; stylua / selene
- fi4 | Dojo extras: level-up effect, squad idle poses, stat-coloured lanterns, YOUR DOJO marker | `dojo`, `workshop` green; Studio check
- fi5 | Plaza petals and audio, sakura trunk collision, Index HUD icon without a car | Studio check; `scrap` still green
- fi6 | Emblem floating headers over Index, Shop, Potions, Market, Sensei, Race Start, YOUR DOJO (owner 2026-11-04) | Studio shots; `spawn_area`, `ui_billboards` green; stylua / selene; rules audit PASS
Out of scope: Market rebuild, phone performance testing (owner's device), c3 (owner's word).

## soul: Bleech series (owner 2026-11-04, design doc 4.30)
Status: active
Owner-confirmed: 2026-11-04
Branch: feature/alex/anime-world
Spec: docs/CHARACTER_GACHA_SPEC.md
Deliverables:
- s1 | 5 new models (Orihima, Rukiya, Renjy, Ichigu, Aizon) in the avatar pipeline, one evidence file each | exports under budget, renders reviewed, uploaded
- s2 | Catalog, Series, preset and Ulquiorro as `soul_hollow` on `foe_soul`, tests | `catalog` + `gacha` scenarios green, rules audit PASS
Out of scope: Bleech biome changes, rematch rewards, public release licensing.
## declutter: Clear spawn plaza (owner 2026-11-04)
Status: done
Owner-confirmed: 2026-11-04 ("declutter spawnlocation"; layout, Market sign, sky loop kept and trim level chosen by the owner; d1 draft and deliverables approved by the owner 2026-11-04)
Branch: feature/alex/anime-world
Spec: design doc 4.24 Clear plaza, WORLD_REDESIGN_SPEC 4 and 7
Deliverables:
- d1 | Rules written; Blender draft of the cleared plaza | renders from spawn and above; owner approves
- d2 | Approved draft in game | Studio shots from spawn show every Dojo; `world_layout`, `spawn_area`, `dojo`, `workshop` green; all prompts open; stylua / selene; rules audit PASS
- d3 | In-house Market stall replaces the fork's Aura stall; Legends cut to at most 2 beside the gate (owner 2026-11-04) | owner sees the render; Studio shots; `spawn_area`, `world_layout` green; Market prompt opens; stylua / selene; rules audit PASS
Out of scope: Market panel, Dojo meshes, gameplay numbers; sky loop kept (one leg moved, owner).

## villains: Villains redesigned and rollable (owner 2026-11-04, design doc 4.32)
Status: active
Owner-confirmed: 2026-11-04
Branch: feature/alex/anime-world
Spec: docs/CHARACTER_GACHA_SPEC.md, docs/NPC_RIVAL_SPEC.md
Deliverables:
- v1 | 9 `foe_*` models rebuilt with the character design skill, one evidence file each | exports under budget; owner approves renders; uploaded
- v2 | 8 new catalog characters sharing those models | `catalog` + `gacha` green, rules audit PASS
Out of scope: Freezo and Aizon models, new enemies.
## roll-anim: Every roll clearly shows the character rolled (owner 2026-11-04)
Status: active
Owner-confirmed: 2026-11-04 (layout, cycle in place, fit to interval, no new runtime dependency all chosen by the owner)
Branch: feature/alex/anime-world
Spec: design doc 4.31, docs/ROLL_ANIMATION_SPEC.md
Deliverables:
- r1 | Rules written in the design doc and the roll spec | rules audit PASS
- r2 | Result shows the real model, same framing and light from cycle to landing, in-place cycling, larger normal roll | `ui_roll_anim`, `ui_roll_emphasized` and the server roll scenario green; stylua / selene clean; rules audit PASS
- r3 | Emphasized look: big figure, gradient odds, outlined name, rarity crystal (our own art) | Studio captures of each phase look right; owner visual review
- r4 | Drawn portraits for every character (owner 2026-11-04, CHARACTER_GACHA_SPEC Digital art portrait), in the roll, Index and Enemies page, Backpack, starter card and showdown banner, with head-only art for the Team minibar | every rollable id in `CharacterPortraits` and `CharacterHeads`; roll and Index scenarios green; Studio capture; rules audit PASS
Out of scope: odds, economy, new dependencies.

## boss-event: Boss events, Relics, Gems and Sidekicks (owner 2026-11-04)
Status: active
Owner-confirmed: 2026-11-04 (plan approved)
Branch: feature/alex/boss-event (from aaf4b80, because it needs the unmerged universal run)
Spec: design doc 4.35-4.38, docs/BOSS_EVENT_SPEC.md, docs/SIDEKICK_SPEC.md, docs/RELIC_SPEC.md
Deliverables:
- b0 | Rules and research written | owner reads back and confirms
- b1 | Contact sheet: Big Raga and 3 miniature Sidekicks, no upload | owner approves designs
- b2 | Gems, quest rewards, save fields, HUD, admin | `gems` green: win and quests pay, duel and exhaustion do not
- b3 | Sidekick roll, summon page, gem packs, Bag of 50, auto-sell, equip, followers | `sidekicks`, `ui_sidekicks` green: luck cannot change odds, odds sum to 100%, full bag refuses without spending, equipped never sold
- b4 | Arena blockout, lanes, closed rail | owner reviews a size screenshot
- b5 | Event server: scheduler, teleport, prep and late join, team damage, boss run, HP, end, chat message | `boss_event` covers the full loop with 7 fake players
- b6 | Sky arena dressing | owner look, asset ledger signed
- b7a | Boss key frames: 3 moves, sliced renders | owner approves each move
- b7b | In-betweens, bake, in-game idle cycle | approved keys unchanged, owner look in Studio
- b7c | Team HUD, red header, spawn rise, HP bar, popups, VFX, SFX | `ui_boss` green, owner look
- b7d | Sidekick attacks: key frames, in-betweens, effects | owner approves each attack; `ui_sidekick_attack` green with 7 players
- b8 | Relics: data, drops, equip, UI, icons | `relics` green, odds sum to 100%
- b9 | Paid spawn | receipt test green: retry, active event, two buyers
- b10 | Sidekick tutorial | `ui_sidekick_tutorial` green
- b11 | Compatibility check | full harness and rules audit results reported
Out of scope: Relic or Sidekick trading, a second boss, an underground arena, pity, luck on summons, summon potions, VIP, shiny pass, extra banners.

## boss-phase2: Fully Adapted Raga, line run, chests and rewards popup (owner 2026-11-06)
Status: done 2026-11-06 (PR #5 merged, d2450c6)
Owner-confirmed: 2026-11-06 (plan approved: `~/.claude/plans/squishy-wishing-cook.md`)
Branch: feature/alex/boss-phase2 (from e87b19d, because `main` lacks the boss event and PR #4 is still open)
Spec: design doc 4.35, 4.37, 4.38, docs/BOSS_EVENT_SPEC.md, docs/RELIC_SPEC.md
Deliverables:
- p0 | Rules written | design doc and specs updated with the date
- p1 | Art for 5 Relics and 2 chests, uploaded | owner approves the contact sheet before upload
- p2 | Server: phases, stacks, Vulnerable, rewards, chests | `boss_event`, `relics` green
- p3 | Line run, 8.5 s wait, smoke | `boss_event`, `ui_boss` green
- p4 | Phase 2 presentation: title, wheel, scream, drop spill, faster bar | `ui_boss` green, owner look at a Studio capture
- p5 | Rewards popup, chest opening | `ui_relics`, `ui_boss_rewards` green
- p6 | Compatibility check | full harness and rules audit results reported, then a PR with a fresh review
Out of scope: 3D chests, new Raga key frames, moves faster than today's schedule, a chest screen outside the Relics inventory.

## boss-polish: Phase 2 cutscene, tone, closer arena, visible effects (owner 2026-11-06)
Status: done 2026-11-06 (PR #7 merged, 685b452; q5's UI harness stopped on the owner's word, reds in handoff)
Owner-confirmed: 2026-11-06 (plan approved: `~/.claude/plans/imperative-dazzling-grove.md`; "orchestrate all of the above tasks")
Branch: feature/alex/boss-polish
Spec: design doc 4.37, docs/BOSS_EVENT_SPEC.md
Deliverables:
- q1 | Scream 6 s, zoomed in, screen dimmed, Phase 2 blood red, bold red title | `ui_boss_phase2`, `ui_boss_vfx` green, Studio capture
- q2 | Ring radius 550, dais lower, boss size fixed | `boss_arena`, `boss_event` green, Studio capture
- q3 | Auras and trails more visible in events | `boss_event` Boost checks green, Studio capture
- q4 | Exhaustion view zoomed in a lot | `ui_boss` green, Studio capture
- q5 | Compatibility check | full harness and rules audit results reported, then a PR with a fresh review
Out of scope: Phase 1's spawn cutscene, new Raga key frames, a raised running camera pitch.

## ui-juice: The UI feels lively, consistent and smooth, with sound on every moment (owner 2026-11-04)
Status: done on the owner's word 2026-11-04 (u5 gaps accepted: last full server run 49/1, see handoff)
Owner-confirmed: 2026-11-04 (plan approved; ServerStorage folder plus copy, up to 4 extra sounds)
Branch: feature/alex/anime-world
Spec: design doc 4.33, docs/UI_FEEDBACK_SPEC.md
Deliverables:
- u0 | Live UI audit and SFX audit, rules written | `docs/UI_AUDIT.md` with captures reviewed; rules audit PASS
- u1 | 5 impacts in `ServerStorage/ImpactSounds`, up to 4 extras (superseded 2026-12-23 by goal `audio`, DD 4.33 as changed), `UiFeedback` cue table, `UiMotion` presets | every cue resolves to a loaded sound; `ui_motion`, `ui_reduced_motion` fail=0
- u2 | Consistency: one source for tokens, tint removed, kit bypasses closed | `ui_buttons`, `ui_hud` fail=0; stylua / selene clean
- u3 | Big moments: roll, showdown, defeat, Rebirth, money | `ui_roll_anim`, `ui_roll_emphasized`, `ui_showdown` fail=0; Studio captures
- u4 | Panels and small moments: open, tab, purchase, claim, denied, toggles, bars | targeted UI scenarios fail=0; new `ui_feedback` fail=0
- u5 | Compatibility check, owner 2026-11-04 "ensure ui and sfx are completely green, run compat check after the plan is fully finished": merge `orch/core/c3t`, full UI and server harness | `[UITEST] END fail=0`, `[CARTEST] END fail=0`, rules audit PASS; owner listens and looks. Status 2026-11-04: not met, stopped on the owner's word: UI pass=44 fail=0; server pass=49 fail=1 (`data`, fix not run), final server run skipped; audit FAIL, not re-audited
Out of scope: camera shake, gameplay and economy. (Per-category volume and music came into scope 2026-12-23: goal `audio`.)

## sensei-cards: Sensei Tracks panel as one list of road-screenshot cards (owner 2026-11-04, design doc 4.15)
Status: active
Owner-confirmed: 2026-11-04 (owner's request, reference image of a numbered horizontal card list)
Branch: feature/alex/anime-world
Deliverables:
- s1 | Tracks panel: long horizontal clickable cards with road screenshot, definition, recommended speed, enemy name | `ui_checkpoints` and the checkpoint_* clicks green; stylua / selene; rules audit PASS
Out of scope: checkpoint rules, bonus, server code.

## trim: Context and repo bloat removed (owner 2026-11-03)
Status: active
Owner-confirmed: 2026-11-03 ("delete old rules that don't matter anymore and unnecessary text; files, folders, assets unused by current gameplay")
Branch: feature/alex/anime-world
Deliverables:
- t1 | Stale docs shortened, unused assets and files removed | `rojo build`, `stylua --check src`, `selene src` clean; rules audit finds no live rule lost
Out of scope: gameplay, tests, git history rewrite.

## roster: New characters, tiers above Secret and the 12-Sidekick pool (owner 2026-11-05)
Status: paused for characters until `feature/alex/speed-balance` lands and `speed_probe` has run; Sidekick rows are with the boss-event session
Owner-confirmed: 2026-11-05
Branch: orch/roster/art1 (art committed, bca9b6e)
Deliverables:
- art1: models, portraits, evidence for 12 Chainsaw Mann and Solo Levelin characters, 9 Sidekicks, Void Saitamo; done: owner approved all 22 on 2026-11-05.
- side1: 12-Sidekick pool live; done when boss-event merges the art and applies the table, and each Sidekick is seen following a runner in Studio.
- tier1: Eternal tier (base Speed 5e16, proposed, owner OK 2026-11-05) and a curve anchor Speed 7e37 = 1000 studs/s, once `speed_probe` supports `MAX_CRUISE` 1000; done when `catalog`, `gacha` and the stamina scenarios are green.
- char1: 12 characters uploaded and rollable, rules in the design doc first; done when `catalog` and `gacha` are green and an Eternal roll and run are seen in Studio.
- void1: Void tier (base Speed 5e19) with Overspeed passives; Void Saitamo (`punch_void`) ships with the Void characters in a later update, after the monetization branch is merged.
Out of scope: backlog characters and Attack animation before key-frame approval.

## hud-tech: New icons, wider panels, dojo with cyber accents, boss screens (owner 2026-11-10)
Status: active
Owner-confirmed: 2026-11-10 (proposals https://claude.ai/artifact/ABuVWYy2pXgR58nSH3k79c: panels A, spawn E + F, team T2, rewards R1; icons in round 2 https://claude.ai/artifact/5QMx5w44ZWhRhMXkNxqJty)
Branch: feature/alex/anime-world
Spec: design doc 4.24 Dojo with cyber accents, 4.40 Tab tilt split L/R HUD, 4.42 Wider panels, BOSS_EVENT_SPEC Team HUD and Rewards
Deliverables:
- h1 | Icon set: Tab tilt icons, HUD split L/R with keybind letters (owner 2026-11-10, final pick after the gold tile and Gold badge rounds; approved from https://claude.ai/artifact/R2rirais8VST2kr1PcKjwG) | `ui_buttons`, `ui_hud` green; stylua / selene
- h2 | Wider frame 1200 x 620 for every panel and popup | `ui_layout` green at every viewport; Studio shots desktop and phone
- h3 | Boss Team HUD Versus look and rewards popup R1 | `ui_boss_event`, `ui_boss_phase2` green; Studio shots
- h4 | Spawn look: owner rejected the full cyber and hybrid enclosed builds 2026-11-10; plaza keeps its dojo look | done (superseded by h5)
- h5 | Dojo with cyber accents (no enclosure): torii trim, scanning ring, stall trim and screens, drones; owner approved 2026-11-10 | `world_layout`, `spawn_area` green; rules audit PASS
Out of scope: gameplay and economy numbers, track biomes, Market panel contents.

## boss-mage: The Elf Mage, second boss event, Phase 1 (owner 2026-11-11)
Status: active
Owner-confirmed: 2026-11-11 (plan approved: `~/.claude/plans/i-would-like-to-unified-moore.md`)
Branch: feature/alex/boss-mage (from feature/alex/anime-world)
Spec: design doc 4.37 Second boss, docs/BOSS_EVENT_SPEC.md "The Elf Mage", docs/char_evidence/boss_mage.md
Deliverables:
- m0 | Rules and evidence written | owner reads back and confirms
- m1 | Elf Mage model renders, no upload | owner approves the design
- m2 | Stone golem model renders, no upload | owner approves the design
- m3 | Colosseum draft renders and size check | owner approves look and size
- m4 | Hover idle key frames | owner approves the slices
- m5 | Purple lightning key frames | owner approves the slices
- m6 | Golem slam key frames | owner approves the slices
- m7 | Barrage key frames | owner approves the slices
- m8 | Digital art: staff icon, rhythm circles, status icons, portrait, screen mock-ups | owner approves the sheet
- m9 | In-betweens, bake, upload | approved keys unchanged; owner's upload word (unlicensed, section 5)
- m10 | Server: boss id, random pick, per-move costs, rhythm circle judge | `boss_event` green, tests written red first
- m11 | Client: colosseum, hovering boss, golem, staff Dodge bar, rhythm circles, VFX | `boss_anim`, `ui_boss_dodge`, `ui_boss_osu` green; owner look in Studio
- m12 | Compatibility check | boss scenarios and rules audit reported, then a PR with a fresh review (2026-11-11: full harness WAIVED by the owner; anime-world merged in 481a82d, merge audit PASS; PR #9 fresh review next)
Out of scope: Phase 2, her Relics, chest and Sidekick until the owner rules on them, changes to Big Raga's event.

## boss-mage-2: Elf Mage fixes: 2 s attacks, Stone Golem miniboss, boss cards, her Relics (owner 2026-11-11)
Status: active (g0-g6 built and verified 2026-11-12 with targeted scenarios; waits for the owner's look in Studio; the PR is m12's)
Owner-confirmed: 2026-11-11 (plan approved: `~/.claude/plans/peaceful-fluttering-mist.md`)
Branch: feature/alex/boss-mage
Spec: design doc 4.37 Second boss, 4.38, docs/BOSS_EVENT_SPEC.md "The Elf Mage" and "Bosses cards", docs/RELIC_SPEC.md "The Elf Mage's drops"
Deliverables:
- g0 | Rules written, dated | design doc and specs updated; rules audit PASS
- g1 | Bosses card screen: 3 drafts | owner picks one
- g2 | Key-frame slices: lightning and barrage 2 s windows, golem idle, sweep, fall, her watch | owner approves each move
- g3 | Relic proposal and art sheet (5 Relics, 1 chest) | owner approves names, stats and art; no upload before that
- g4 | Server: 2 s windows, golem with HP, sweep, easier rhythm, her chest | `boss_mage_event`, `boss_mage_anim`, `relics` green, tests red first
- g5 | Client: strikes over 2 s, golem HP bar and moves, card screen | `ui_boss_mage*`, `ui_boss_osu`, `ui_boss_paid` green; owner look in Studio
- g6 | In-betweens, bake, uploads | approved keys unchanged; upload scripts' `main()` guards checked first
Out of scope: Phase 2, her Sidekick, Big Raga's event rules, m12's PR.

## boss-king: The Golden King, third boss, and the /new-boss skill (owner 2026-11-11)
Status: active
Owner-confirmed: 2026-11-11 (plan approved: `~/.claude/plans/new-boss-gilgamesh-golden-concurrent-stream.md`)
Branch: feature/alex/boss-king (from feature/alex/boss-mage)
Spec: design doc 4.37 Third boss, 4.36 Boss Sidekicks, 4.38, docs/BOSS_EVENT_SPEC.md "The Golden King", docs/RELIC_SPEC.md "The Golden King's drops", docs/SIDEKICK_SPEC.md rows `side_king` and `side_mage`, docs/char_evidence/boss_king.md, side_king.md, side_mage.md
Deliverables:
- k0 | Rules, evidence `docs/char_evidence/boss_king.md`, `side_king.md`, `side_mage.md`; `handoff.md`, state file, board, goals | rules audit PASS, owner reads back
- k1 | Skill `.claude/skills/new-boss/SKILL.md` (+ `references/checklist.md`) | owner reads it; `/new-boss` loads
- k2 | Models: `boss_king` (`tools/blender/build_boss_king.py`, `avatar_chars/boss_king.json`, `paint/char_boss_king.py`, <= 3,000 tris, R15 block body, hair/face/paint only), Ea + key as separate parts; `side_king`, `side_mage` in `tools/blender/sidekicks/` | 4 renders each, no upload; screenshots of every model and render on one review page; the owner approves before k4 starts. Done 2026-11-11 (owner approved on the page: `boss_king` 2,872 tris, `side_king` 2,422, `side_mage` 3,148)
- k3 | Vault re-dress: `tools/blender/arena/build_vault.py` renders from the colosseum shell | owner approves the look; screenshots of every model and render on one review page; the owner approves before k4 starts. Done 2026-11-11 (owner approved vault pass 2 on the page)
- k4 | Key frames, one move at a time, 3-5 keys each, `assets/characters_avatar/boss_king/keyframes/keys.json` + `_slices.png` (`boss_king_keyframes.py` from `boss_mage_keyframes.py`): `idle`, `gates`, `gates_window`, `enuma_charge`, `enuma_beam`, `shields`, `fortified_idle`; Sidekick attacks `side_king`, `side_mage` | owner pre-approved 2026-11-11, slices still rendered
- k5 | Digital art (`portrait/draw_king_ui.py`): key icon (Dodge bar), boss portrait, 2 Sidekick portraits + heads, `Fortified` status icon, 5 Relic PNGs + chest (`draw_relics.py king`), Bosses card | owner approves the sheet. Done 2026-11-11 (owner approved on the page)
- k6 | In-betweens, bake `bake_boss_king.py` -> `BossKingPoses.luau`; uploads (`upload_king_art.py` -> `BossKingArt.luau`, ledgers `avatar_assets.json`, `king_art_assets.json`; check every `main()` guard first) | approved keys unchanged; owner's upload word
- k7 | Server (tests red first by the test-writer): catalog row, `Fortified` boss status, Sidekick drop generalised, `/boss king` | `boss_king_event`, `boss_king_anim`, `relics`, `sidekicks` green
- k8 | Client: vault dressing, `BossKing`, `BossKingVfx`, fortified notice, cards | `ui_boss_king*`, `ui_boss_cards`, `ui_boss_dodge` green; owner look in Studio
- k9 | Compatibility: boss scenarios, rules audit, PR with fresh review | reported
Out of scope: Phase 2 for any boss, Big Raga or Elf Mage rule changes beyond the Sidekick roll, trading, new arenas from scratch, m12's PR for boss-mage (lands first or in parallel on its own branch).

## hud-team: Team button and Team panel; Bosses button in a second column (owner 2026-11-12)
Status: active
Owner-confirmed: 2026-11-12 (screenshot of the placement; drafts https://claude.ai/artifact/HxUStQrgaVe1zAWfSmqcsp: icon 1 in neutral colours, panel A)
Branch: feature/alex/boss-mage
Spec: design doc 4.40 (Bosses and Team buttons), 4.42 Overlap and dim, docs/TEAM_AND_STAMINA_SPEC.md HUD
Deliverables:
- t1 | Bosses button in the second left column | `ui_boss`, `ui_buttons`, `ui_hud` green (done 2026-11-12)
- t2 | Team button and Team panel A, team editor out of Items | `ui_team`, `team` green; owner look (built 2026-11-12, owner look open)
- t3 | World dim on every panel and popup, lighter | `ui_panels` green (done 2026-11-12)
- t4 | Team icon in neutral colours, uploaded | owner picks N1 / N2 / N3 and gives the upload word (done 2026-11-12: N3, image 89758623094700; `ui_team`, `ui_hud` not yet rerun)
- t5 | Team panel matches draft A (owner 2026-11-12): slot numbers, coloured borders, stamina pills, arrows, 8 roster cards per row | `ui_team`, `team`, `ui_panels` green; rules audit PASS (done 2026-11-12: 52/52, 28/28, 1044/1044; picked-slot lighting and the empty-slot "+" proposed, owner page https://claude.ai/artifact/9k3a5yLP9djbZN4WCivdar)
Out of scope: Best team button, saved teams, moving the aura and trail slot rows.
## dojo-removal: Dojos removed, Spawn showpiece in their place (owner 2026-11-11, design doc 4.43)
Status: done 2026-11-11 (r4 merged into feature/alex/anime-world at 2c70abd; owner's look at the Studio shots pending)
Owner-confirmed: 2026-11-11
Branch: feature/alex/anime-world (r1 merged at a6d7a46, r4 at 2c70abd)
Spec: design doc 4.43 (and 4.10, 4.19, 4.24, passes list), WORLD_REDESIGN_SPEC 4, 5 and 7, MONETIZATION_SPEC
Deliverables:
- r1 | Rules: design doc 4.43 and every spec updated, Dojo Master off the pass list | rules audit PASS (done)
- r2 | Code and refund: plots, Dojo squad, workshop boost and levels, WORKSHOP panel, `WorkshopService`, YOUR DOJO marker and Dojo Master removed; one-time refund of paid workshop levels, save VERSION 19 | `stylua` / `selene` clean; Studio `world_layout,spawn_area,passes,gacha,team,team_bonus,data,upgrades,environment` and UI `ui_layout,ui_buttons,ui_panels,ui_upgrades,ui_progression_layout,ui_progression_hud,ui_billboards` green (done)
- r3 | Spawn showpiece drafts A, B and C rendered in Blender and shown to the owner | owner picked C 2026-11-11 (done; the draft script is removed)
- r4 | Draft C built: `Showpiece` terrace mesh and ring positions in `build_plaza.py`, `SpawnArea` terrace steps and ring, `PlazaAssets` regenerated, `LeaderboardConfig`, `PlazaWayfinding`, `spawn_area` scenario, rules flipped to approved | `stylua` / `selene` clean; Studio `world_layout,spawn_area,environment` and UI `ui_billboards` green; Studio shots from the spawn for the owner (done 2026-11-11: pass=3 fail=0, ui_billboards pass, audit PASS, shots https://claude.ai/artifact/3Cw9qTVqJwKKpB71S84xDS)
Out of scope: Max Players (stays 7 for boss lanes, 4.37), gameplay numbers, track biomes.

## powerups: Track power-ups, Speed and Stamina rings on the runner's path (owner 2026-11-11, design doc 4.44)
Status: done 2026-11-11 (p1 merged into feature/alex/anime-world at 752cf76; owner's look at the live shots pending)
Owner-confirmed: 2026-11-11 (plan `~/.claude/plans/new-addition-to-core-tidy-sedgewick.md`; picks I4 ring and HUD H2; "pass it on to orch is fine")
Branch: feature/alex/anime-world
Spec: design doc 4.44 (notes in 4.3, 4.4, 4.18), docs/POWERUP_SPEC.md
Deliverables:
- p0 | Rules: 4.44, POWERUP_SPEC, TEAM_AND_STAMINA_SPEC lines, OWNER_QUESTIONS entry | rules audit PASS (done, round 2 on 5298709)
- p1 | Server roll and pickup, client rings, H2 badge, overfill seconds, `powerups` scenario | `powerups`, `stamina`, `race`, `track_loading` green; stylua / selene; live shots (done: 22 / 33 / 52 / 82 checks fail=0; shots https://claude.ai/artifact/JEqy1rJqA7gCLrfZ4gdy1d)
Out of scope: more power-up types, boss arenas and duels, a drawn chevron / drop image (plain text symbols for now).

## boss-anim-rework: Elf Mage, Stone Golem and Golden King moves re-animated on jointed rigs (owner 2026-11-12)
Status: active
Owner-confirmed: 2026-11-12 (plan approved: `~/.claude/plans/would-like-to-research-logical-quail.md`)
Branch: feature/alex/boss-anim-rework (from main)
Spec: design doc 4.37 "Animation rework", docs/BOSS_EVENT_SPEC.md "Animation rework", docs/char_evidence/boss_mage.md and boss_king.md "Owner reference clips"
Deliverables:
- a0 | Rules: 4.37 bullet, spec section, evidence clip notes, OWNER_QUESTIONS entry, this goal | rules audit PASS
- a1 | Pilot, the king's `enuma` end to end: jointed `boss_king` model, new keys, bake, impact layer, pose-tied charge and beam | owner approves the model render and the key slices; then a live Studio capture; owner's verdict before a2
- a2 | Jointed `boss_mage` model (`build_boss_mage.py`), tails in segments | renders approved; tris and part counts reported; owner's upload word
- a3 | Key frames, one move at a time (`boss_mage_keyframes.py`, `boss_king_keyframes.py`): mage `idle`, `lightning` + window, `barrage` + window, `golem`, `watch`; golem `golem_idle`, `golem_slam`, `golem_sweep`, `golem_fall`; king `idle`, `gates` + window, `shields`, `fortified_idle` | 10 keys per move; owner approves every move's slices
- a4 | In-betweens and bakes (`bake_boss_mage.py`, `bake_boss_king.py`) | bake asserts green, approved keys unchanged, sizes reported, durations and events unchanged
- a5 | Impact layer (arena-wide flash and shake in `BossShake`, trails) and pose-tied effects (`BossMageVfx`, `BossKingVfx`); runners' auras and trails toned down in events (`Client/RunnerView`); tests red first | `boss_mage_anim`, `boss_king_anim`, `ui_boss_mage*`, `ui_boss_king*` green; owner look in Studio, REDUCED EFFECTS on and off
- a7 | The Golden King's own arena, draft: `tools/blender/arena/build_king_arena.py`, renders in `assets/arena_draft/KingArena_*.png` from the lane cameras and from above, part estimate | owner approves the look and the size before a8
- a8 | Arena in game: `BossArenaConfig` row, client build, sunset profile, hover and bob, camera row; vault code and tests retired | `boss_king_arena`, `boss_arena`, `boss_mage_arena` green; live captures from lanes 1, 4 and 7; part count and frame time reported
- a6 | Compatibility: boss scenarios, `late_data`, rules audit, PR with fresh review | reported
Out of scope: Big Raga, any change to move lengths, hit times, costs or cycles, Phase 2, new moves, Sidekick attacks.

## summon-ui: tests and tutorial follow the galaxy summon screen (owner 2026-11-12)
Status: active
Owner-confirmed: 2026-11-12 ("update tests, new rewrite should be updated, rewrite tutorial as well")
Branch: orch/summon-ui/s1 (from main after c4580fb, cb94348)
Spec: design doc 4.36 (vendor, free summon tutorial), 4.21 (spotlight tutorials), top-of-doc owner update 2026-11-12; docs/SIDEKICK_SPEC.md "Summon presentation"
Deliverables:
- s1 | ui_sidekicks and ui_sidekick_tutorial rewritten for the galaxy screen; the rebirth-2 free-summon tutorial rewritten to point at the galaxy screen's elements | both scenarios green in Studio; ui_hud, ui_sidekick_follow, ui_sidekick_attack, sidekicks unchanged
Out of scope: changing the galaxy screen's look or behaviour, summon costs, odds, pity.

## boss-vfx-360: Zoltraak lasers, Gates dome, Enuma 360 energy beam (owner 2026-11-13)
Status: done 2026-11-13 (PR #18, fresh review APPROVE)
Owner-confirmed: 2026-11-13 (plan approved; later "gates approved, go ahead and pre approve everything from here on. end to end implementation and merge")
Branch: feature/alex/boss-vfx-360 (from main e7bb37e)
Spec: design doc 4.37 "Boss effects after playing", docs/BOSS_EVENT_SPEC.md "Boss effects after playing"
Deliverables:
- v0 | Rules: 4.37 bullet with every dated ruling, spec values, OWNER_QUESTIONS 21 | done; rules audit PASS
- b1 | Blender sheets: Zoltraak barrage, Gates dome, Enuma 360 | done; owner approved all three
- v1 | Zoltraak lasers, black mist, impact mounds (`BossMageVfx`) | done; `ui_boss_mage_vfx` 125/125
- v2 | Gates dome radius 85, random firing; Enuma beam along Ea, 370 sweep, energy look, Ea re-key and re-bake | done; `ui_boss_king_vfx` 108/108, `boss_king_anim` fail=0
- v3 | Audit, PR into main, fresh review, merge, play build | done
Out of scope: server, costs, timings, other moves.

## team-dojo: Team Select follows the owner's night-dojo reference (owner 2026-11-19)
Status: active
Owner-confirmed: 2026-11-19 ("preserve the summon page for now, work solely on team select ... implement the correct backdrop that is within the reference image and propose more ui changes. give me several drafts")
Branch: orch/team-dojo/backdrop (from feature/alex/sakura-polish e987c91; Team Setup T2 lives there, not in main)
Spec: design doc 4.45 (Team Setup), docs/TEAM_AND_STAMINA_SPEC.md "Team Setup page"; owner reference image + Team Select brief (2026-11-19)
Deliverables:
- d1 | DONE 2026-11-20 (owner approved; uploaded 84852553726102) | Night-dojo clean plate for the Team page (Blender, original build matching the reference's hall: red torii, lanterns, shoji, sakura, dark wood floor; no altars, characters or UI) | renders shown to the owner; owner approves before upload
- d2 | DONE 2026-11-20 (owner approved the Studio draft) | Several Team Select UI drafts over that plate, closer to the reference, with open rule questions marked | owner picks one
- d3 | Rules WRITTEN 2026-11-20 (4.45 "Team Select night dojo", spec pointer); build in TeamUi next | Rules written for the picked draft (4.45, spec), then build on the hanging-scroll TeamUi | after owner pick
Out of scope: the Summon page (preserved), team rules (SetTeam, 3 members), new stats (level, power, new bonus kinds) until the owner rules on them.

## ui-scroll: Every GUI in the Scroll Dojo look, center-out handscroll open (owner 2026-11-20)
Status: done (merged into main 2026-11-23, PR #27, 6a36029)
Owner-confirmed: 2026-11-20 (plan approved: full redesign of current GUI from the Summon and Team pages' look, center-out scroll open, references for approval first; Summon and Team not redesigned; unroll ~0.45 s with input live; HUD and boss UI in scope, HUD shippable separately)
Branch: feature/alex/ui-scroll-redesign (from audit-fixes 3abadda; origin/main merged in 643a8d8 after PR #24)
Spec: design doc 4.46, docs/UI_SCROLL_SPEC.md
Deliverables:
- s0 | Rules draft 4.46 + spec | done 2026-11-20; layouts written after approval
- s1 | Reference frames for every GUI + unroll strip, review page https://claude.ai/artifact/QBw9E424FXKxbjNo76eKRe | done 2026-11-20; owner approved every frame, HUD A, Upgrades left as it is
- t1 | Client/DojoHandscroll + PanelSwitch open/close for redesigned panels | Reduced effects fade; ui_accessibility green
- t2 | AnimeSkin / PanelFrame / IndexAnimeStyle / QuestAnimeStyle re-skin, instance names kept | ui_shared_frames, ui_panels, ui_responsive green (rule-changed asserts updated by the test agent)
- t3 | Per-panel layouts from the approved frames | Studio captures beside the references
- t4 | Popups, toasts, boss event UI | ui_boss green
- t5 | HUD option A (wood plaques, lacquer Money/Gems plates) | ui_hud green
- t6 | Regression: Summon and Team unchanged; full harness once; audit; PR with fresh review
Out of scope: Summon page, Team Select page, the Upgrades tree (owner 2026-11-20), server rules, costs, any number.

## world2: World 2, a separate place with 10 new tracks (owner 2026-11-23, design doc 4.47)
Status: active
Owner-confirmed: 2026-11-23 (plan approved in session; nightly run "everything is approved")
Branch: feature/alex/world2-place
Deliverables:
- w2-place: separate place config, per-world save, locked plaza gate, /world1 /world2. Done when: code committed, WorldSave keeps World 1 keys, and a Studio Play in World 1 shows the locked gate with no red in the world_layout and spawn_area scenarios.
- w2-blender: all 10 World 2 tracks and the gate built and rendered in Blender (tools/blender/world2). Done when: 6 shots per track plus the gate shots are in assets/world2_draft and the owner has the approval set.
- w2-game (after approval): game BiomeThemes from the approved drafts, assets uploaded under the ledger rules, Studio screenshots. Done when: the track tests and environment scenarios are green in the World 2 mode.
- w2-cast (owner 2026-11-23): the World 2 cast and a new 12-Sidekick set (docs/WORLD2_CAST.md) as models and digital art. Done when: model, review views, portrait, head and evidence exist per id, an independent reviewer has scored each, and the owner has the contact sheet. No upload, no catalog row, no game code.
- w2-hud-old (owner 2026-11-24: "revert HUD to world 1 hud or old hud. not scrol hud. Scroll Gui can stay"; both worlds is the orchestrator's reading, backed by PR #29's 2026-11-23 "too blocky and cluttered"): the always-on HUD has its pre-scroll look, panels keep the Scroll Dojo look (design doc 4.46 "HUD look"). Done when: `ui_hud_look_by_world`, `ui_hud`, `ui_team` and `ui_boss` are green in the World 1 and World 2 Studio and the owner has a screenshot of each.
- w2-suite (owner 2026-11-24: "finish suite"; with the test-suite session): the server test suite is honest in World 2. Done when: a full World 2 server run ends with only the known owner-upload red (`boss_king_arena` `arena_ids_listed`), and World 1's full run is no worse than before.
- w2-boss (owner 2026-11-24: "add Boss to world 2", "adding boss back into w2"): World 1's boss events run in World 2 with a team of 3 (design doc 4.47; the team of 4 was removed by the owner 2026-11-26); no new boss. Done when: the World 2 place holds the baked boss models, the boss UI suites are green in World 2, and one full event to the reward popup has been played on a test save.
- w2-summon (owner 2026-11-24: "summon for w2 including incorporating w2 sidekick cast into w2"): World 2's Summon offers its own 12 Sidekicks (SIDEKICK_SPEC "World 2 set"). Done when: a server test summons 1x and 10x in World 2 with every result in `Lists[2]` and pity carried across worlds, `sidekick_*`, `world2_cast`, `ui_sidekicks` and `ui_sidekick_tutorial` are green in World 2, and the owner has screenshots of the Summon page and Details.
Out of scope until approval: Awakening, the speed table.

## blender-redo: Golden King arena remodel, spawn layouts, moving portal effects, as Blender drafts (owner 2026-11-29)
Status: active (phase 1 drafts done 2026-11-29 and reviewed blind; owner approval page https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss waits for the owner's picks)
Owner-confirmed: 2026-11-29 (the owner's request in session: "full blender do over"; deliverables below are the orchestrator's reading and wait for the owner's yes)
Branch: feature/alex/blender-redo
Deliverables:
- br-arena: The Golden King's arena remodelled in Blender, same concept (design doc 4.x line 509 list: sandstone stadium, tiered stands, arcade, glazed gate, winged lions, red banners, treasure mound), more detail and immersion, several renditions. Done when: at least 3 renditions exist as scripts under tools/blender/arena, each with the event-camera shot and 5 more shots in assets/arena_draft, a triangle and piece count per rendition, and the owner has the approval set.
- br-spawn: several spawn layouts in Blender in which the player spawns facing Race Start, each with a place for the Saitamo pedestal and 3 or more future game-pass pedestals. Done when: at least 4 layouts exist as scripts under tools/blender/plaza, each with a top-down plan, the join view and 2 more shots in assets/spawn_draft, a note of what each layout moves against WORLD_REDESIGN_SPEC, and the owner has the approval set.
- br-portals (the owner's main emphasis): moving shards and effects for the World Portal, the Boss Gate and Race Start, animated in Blender. Done when: each of the 3 has at least 2 motion renditions as scripts under tools/blender/portals, a rendered loop (frames and a video or frame strip) in assets/portal_draft, a motion sheet (per moving piece: path, period, amplitude, phase) that a client script can replay, a still that shows the static look alone, and the owner has the approval set.
- br-arena-mage (owner 2026-11-29: "rerender and improve visuals of boss arena for mahoraga and freiren, give me the approval pages when ready"): The Elf Mage's arena re-rendered and improved in Blender, same concept, several passes with a blind review. Done when: renditions under tools/blender/arena/, event-camera and 5+ more shots per rendition in assets/arena_draft/redo_mage/, counts per rendition, a blind review says SHOW, and the owner has an approval page.
- br-arena-raga (same owner request): Big Raga's arena, same as br-arena-mage. Shots in assets/arena_draft/redo_raga/.
- br-game (owner picks 2026-11-29: "portals: tidal3, gyro, gyre3 / closed gyre2; arena A3; spawn L5; budgets yes"; uploads approved 2026-11-29: "Yes, upload when green", i.e. each set uploads after its Studio check with stand-in parts is green, ids recorded in the ledgers): build the picks in game in three streams, bg-arena (A3 meshes as per-boss late data, KING_ARENA_PARTS_MAX to the new budget), bg-spawn (plaza layout L5, four hidden pedestal slots), bg-portals (client replay of the motion sheets, Boss Gate swinging doors). Done when: each stream's red tests are green in Studio in World 1 and World 2, rules audit PASS, uploads recorded, and Studio screenshots of each match the approved drafts.
- br-game (superseded entry kept for history: after approval, not started): the approved drafts in game. Needs rules first: plaza effect budgets and Reduced Motion, game-pass pedestal slots, the arena's mesh budget against `KING_ARENA_PARTS_MAX`, per-boss late data, and any moved plaza piece.
Out of scope in phase 1: uploads, game code, test changes, any change to a fixed rule, other bosses' arenas.

## rec7: Seven recommendations: Copies stars, Ascension perks, ghost races, event drops, run styles, funnel, relay (owner 2026-12-16)
Status: done (merged into main 2026-12-22, PR #48, d50e60d5; fresh review APPROVE; owner go-ahead 2026-12-22)
Owner-confirmed: 2026-12-16 ("continue all, impelemnt through all"; picks in the design doc change log; "continue with loop intergations until fully implemented all tasks with 0 regression bugs")
Branch: feature/alex/rec7
Deliverables:
- stars: Copies stars 4.53 (agent 1); done when star/stamina tests green, offline suite red 0, rules audit PASS, Studio UI check
- run-styles: 12 series run styles 4.56 (agent 1); done when style tests green, Studio shots of all 12 for the owner
- asc-perks: Ascension perks 4.52, VERSION 21 (agent 2); done when perk/migration tests green, UI desktop+phone in Studio
- funnel: onboarding steps 9-11 (agent 2); done when analytics tests green
- ghost: Ghost races 4.54 (agent 3); done when ghost tests green and a live Studio run shows it
- event-drops: weather drops 4.55 (agent 3); done when drop tests green
- relay: Relay runs 4.57 (lead); spec docs/RELAY_SPEC.md waits for the owner's review, built last after approval
- Goal check: full harness on feature/alex/rec7 (both worlds) red 0, then PR into main with a fresh reviewer
Out of scope: friends' ghosts, Party API lobbies (open question), publishing (on hold).

## leftovers: Clear the open bug list and the board's leftover items
Status: done (merged to main by PR #50 as 566e24bd on 2026-12-23, owner "approved, all done. straight to the merge"; opened owner 2026-12-21, "see most recent tasks and any leftover tasks, delegate work between agents 1-4 and push them out")
Owner-confirmed: 2026-12-21
Branch: feature/alex/leftovers (from main)
Deliverables:
- L1 | Agent 1: client bugs daily-status-never-clears, enemies-page-wrong-count, index-equip-on-team-members, secret-rainbow-border-invisible | each reproduced red first, then green; offline suite red 0; rules audit PASS
- L2 | Agent 2: UI harness bugs ui-harness-daily-popup, ui-team-boss-button-race, ui-team-page-left-open, ui-boss-guide-money-relics | the same
- L3 | Agent 3: server and loading bugs late-model-no-retry, loading-shared-model | the same
- L4 | Agent 4: index-enemies-tab-phone-overlap (IndexUi layout at phone sizes) | the same
Out of scope: relay (PR #48), rule changes, World 2 art and asset uploads, publishing.
