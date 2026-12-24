# Owner questions

## oq5: fw3 rule refinements, orchestrator default (2026-10-31, owner delegated)
- A pinned (At) hero whose footprint reaches a road corridor is pushed outward 4 studs per try (max 24) instead of
  warning; measured pushes 4-8 studs (Landmark_259, _263, _315, _49).
- A padded prop (house) whose footprint reaches a corridor sits at the corridor's lowest ground under it (CorridorLow)
  so it never floats; pads never overlap (9 Docks houses removed by that rule).
- Chosen as the recommended fix (houses gap 0, TileRing gap 0, 0 warnings in the Lune harness). Spec 3.2 Pad details.
  Review in the morning; revert = commit on orch/biomes/fw3.

## Morning review list (overnight run, 2026-10-31)
- Track camera: session-only setting (TrackCamera attribute), not saved across sessions, like the other toggles.
- fw4 (orchestrator default): halls in narrow gaps sit at road level (Track 4: 22 of 35) instead of being dropped; 7 fewer padded props kept overall.
- Track 6: billboards show abstract shapes, not made-up text (spec 7 wording; avoids the generator writing real words).
  ToppledRobot hero ~31 x 25 x 31 placed (under the placeholder 60-220 hero height; the mesh generator caps short sides
  at ~16 studs). AcademyTower stretched 2.6x vertically to ~200 placed.
- NPC rival names (spec: label RIVAL over <Name>) are not implemented in code: NpcConfig has no Name field (label shows track08_NPC). Enelu [Enel] is in the spec only; implementing rival names/models is a separate task (not in biome scope).
- Track 7: heroes sized to fit under the 20-40 stud tunnel ceilings (~23-33 tall), below the placeholder 60-220 hero height; the stalled train stands on a bay platform (framework builds bays as platforms).
- fw6: on tunnel tracks a pinned hero that cannot fit in its bay is not built (warns) - the 'never deleted' rule cannot place it in the earth.
- Track 7: plain tunnel stretches between bays carry no dressing props (Prune keeps props 8 studs from the road, leaving <1 stud to the wall); only tiles, stripe and light strips. Kept as is (orchestrator default).
- Track 8: GiantBeanstalk and CloudTown heroes are part-built (generator caps ~2:1; CloudTown try read as a face). Bell toll is ProSoundEffects 9113804175 (Studio cannot upload audio). 0.82-1.0 Inner is now cloud mounds so the bell is visible.
- Track 4: MoonPeak horizon backdrop reads as a flat pale box (T4_Landmark). Track 10: hard near/far water edge in the aerial; dome-house doors face away from the road.

## 2026-11-03 uipolish: active runner animation (rules audit)
Design doc 4.20 says every animation goes through `Client/UiMotion`. The team row's active glow and marker bob are a RenderStepped loop in `TeamHud.client.luau`, not a UiMotion preset; they do stop under reduced motion, and `CheckpointUi` uses the same pattern. Question: does that gate satisfy 4.20, or must the loop move into UiMotion? Blocks nothing.
- Track 5: BrokenStorefront has a weak face reading (see T5_Storefront.jpg). SlicedTower top floats above the cut; viaduct deck stays level.
- 2026-10-31: the Track 8 builder killed and restarted the IVS dashboard (`server.py --port 8765`). Check it runs with your usual flags.
- Max Players: Edit-mode Players.MaxPlayers still read 60 (`WorkshopConfig` needs 7); check in a live server. Resolved 2026-11-11: the plots are gone; 7 is still needed by the boss lanes (4.37).

## 2026-11-03 trim: doc and code disagree (left as written, owner to rule)
- `MAX_CRUISE_TOTAL_MULTI`, `CruiseStatMulti`: design doc 4.5, 4.8, TEAM_AND_STAMINA_SPEC and CHARACTER_GACHA_SPEC cite them; `MAX_CRUISE_TOTAL_MULTI` is not in `src/`, `CruiseStatMulti` only in tests as retired (`Scenarios.luau:2876,2911`).
- Rock colour: TRACKS References Track 1 says #9C8F7E, BIOME 3.4 and `TerrainBuilder` say #8A6E52; both tagged owner 2026-10-31.
- Track 7 heroes: BIOME 7 lists three; `Desert.luau:115` also builds a collapsed escalator.
- Design doc 3 loops back to Track 1; 4.15 and `RaceService` loop to the checkpoint.
- Design doc 7 save list says VERSION 1 and `Speed`; code has VERSION 13, no `Speed`, plus `RebirthLevel`.
- Design doc 4.13 lists the Money branch under speed multi. Design doc 4.4 omits the c3 exhaustion ruling (it is in the change log and spec).
- Design doc 4.7 Stamina potion x1.5, 15 min; code has tiers StaminaI-III.
- TRACKS "never change global Lighting" (tests cite it) vs client-local Lighting in BIOME 1 and design doc 4.10. TRACKS "stat speed" wording vs the retired Speed stat (4.13).
- CHARACTER_GACHA_SPEC `SpeedMulti` row and TEAM_AND_STAMINA_SPEC `CruiseStatMulti` vs the retired Speed stat (design doc 4.13). CHARACTER_GACHA_SPEC "33 rollable" vs event-only characters not rollable.
- WORLD_REDESIGN_SPEC leaderboard text vs design doc 4.16. NPC_RIVAL_SPEC "start track" vs design doc 4.15.
- WORLD_REDESIGN_SPEC scrap list names `CarFactory`, `CarConfig`, `rusty_hatchback`; they are still in `src/` or `tools/`.

## 2026-11-03 trim: proposed rule
Add to CLAUDE.md: `handoff.md` holds current state only; replace stale lines, never append history. It grew to 53 KB by appending.

## 2026-11-04 ui-juice: flow rulings from the UI audit (docs/UI_AUDIT.md); nothing is blocked
- A1 Rebirth: one tap wipes the player's money with no confirm. Add a second step? Motion pass adds the celebration either way.
- A3 Emphasized roll closes Index, Stats, Settings and Rebirth mid-use (seen once, inferred from code). Hold the emphasized view until the panel closes, or use the compact roll?
- A19 Auto turns off with no message when the team is exhausted (`RaceService.luau:632`), so an idle game needs a tap per run. Intended? If yes, the exhausted toast gains "Auto stopped".
- `docs/HUD_LAYOUT_SPEC.md` is cited by code and harness but is absent from the repo. Panel open scale: 4.20 says 0.9, `UiSpec.luau:1261` says 0.92.
- Sounds: Coin and Denied are community uploads with unknown origin, not ProSoundEffects; listen and swap if needed.
- 2026-11-04: to review: panels close on outside click (Duel excluded), Upgrades has no EXIT and hides the HUD buttons while open, Quests has a claimable badge (design doc 4.33).
- 2026-11-04: Index Equip on Team slots 2 and 3 stays active per design doc 4.2 (single equip moves to slot 1, the server swaps), although audit A14 suggested "IN TEAM" on all 3. Only slot 1 is disabled.

## 2026-11-04 ui-juice u5: rulings from the rules audit; nothing is blocked
- RULED 2026-11-04 (owner): Burst may play over the moment's own panel; UI_FEEDBACK_SPEC 3 amended. Was: Burst over open panels: Daily, Quest and Rebirth claim inside their own open panel. `docs/UI_AUDIT.md` rows pair them with Burst; UI_FEEDBACK_SPEC 3 bans Burst over open panels. Kept as the audit table says until ruled. A running roll now always skips Burst.
- One Sound per cue (UI_FEEDBACK_SPEC 2) against RollSecret's Boom + Chime (`docs/UI_AUDIT.md`). Kept both. Chime now plays at 4.5 (spec x5), Boom at 0.9.
- Audit fixes not listed in design doc 4.33, each changing pins or behaviour: Backpack opens on Characters (`UiContracts.luau:841`), race map moved (`UiResponsive.luau:84`), track name changed (A17), "NEXT REBIRTH" label (A25), grey BUY (A18). Add them to 4.33?
- Coin and Denied are community uploads of unknown origin and no sound has been heard, so design doc 5's "no anime IP" rests on asset details only.
- `ui_run_visual` `mesh_loaded`: a mesh whose fetch ends up to 5 s after the drawn copy first appears passes. A real player sees that model pop in on its first run; no preload of worn models exists. Accept, or preload the Team's models?

## 2026-11-06 boss-polish: exhaustion view crop in Phase 2
The zoomed exhaustion view (120 studs out, 80 up, 4 deg down) shows all of Big Raga in Phase 1. At Phase 2's 1.25x the wheel top is cropped on every lane (about 53 to 56 deg against the 50 deg limit). `BOSS_EVENT_SPEC` also says the player "sees everything from above". Answered by the owner 2026-11-06: the crop is fine, keep the zoom.

## 2026-11-10 boss audit: camera angles and the flat boss (for approval before commit)
Uncommitted in the main checkout. Screenshots are in the session report.
1. Camera while running: yaw 75 deg inward, pitch 26 deg up, eye at least 6 studs over the deck (were 55, 12, 2). FOV 100 and the 40 stud zoom unchanged. Result: the whole boss, wheel included, sits under the HP bar from every lane at the Phase 2 size, and the damage numbers over its chest land mid-screen instead of behind the bar. Approve, or give other angles.
2. The flat low-graphics boss image is deleted: it was the "second Raga" (a still image peeking out beside the posed model while it idles), and at quality 1 the real model now draws from the lanes on the 550 ring. Not checked on a real phone. Approve the deletion?
3. Owner 2026-11-10, from the screenshots: "still should see mahoraga a bit more, can downscale overall size of boss if needed". From the ring the camera alone cannot shrink the boss, so it is drawn at 0.75 x (`BossArenaConfig.BossScale`, proposed): 421 studs to the head top, 603 to the wheel top, 754 in Phase 2 (was 561 / 804 / 1005). The scream's close camera scales with it. Approve 0.75, or give another factor?
4. Seen while screenshotting the scale (not changed): the exhaustion view's eye (placeholders 120 studs out, 80 up, spec "Exhaustion view") can sit behind an outer arch post, which then hides the boss for the whole 8.5 s wait (screenshot 8). A higher eye (about 160 up) or a shorter reach (about 60 out) would clear the posts. Want it changed, and which way?
Answered by the owner 2026-11-10: items 1-3 approved and committed (angles 75 / 26 / 6, flat boss deleted, 0.75 x). Item 4: owner 2026-11-10 chose the higher eye, 160 up.

## 2026-11-11 boss-mage: rules still open for The Elf Mage
None of these block the renders and key frames. All of them block the server work (m10).
1. Interval: you answered "random, either or every 60 minutes". Is it one random boss every 30 minutes (today's timer), or every 60 minutes?
2. HP, time limit and late join: the same as Big Raga (7,500 HP per player, 8 minutes)?
3. Rewards: her own chest and 6 Relics (4.38 says every boss brings 6), a boss-drop Sidekick, Money amount. Until ruled, should she pay Big Raga's Phase 1 rewards, or nothing?
4. Vulnerable (next hit costs 50% more after an undodged move): does it apply to her moves?
5. Golem slam's 20% damage cut: 15 seconds and stacking, like Shouted?
6. Rhythm circles: 4 circles in 2 seconds, +/- 0.18 s, any miss counts as hit. On phones, is the same count fair, or fewer circles?
7. Spawn texts: "The Elf Mage has awakened, take her down!!!" and the chat line.
8. Upload: no license was found for the source; uploading her model, golem and art needs your word, as for Saitamo (4.35).
Answered by the owner 2026-11-11: use Big Raga's rules as proposed defaults for items 2-7 (4 circles on every device), one random boss every 30 minutes, upload allowed. Size 8x; all renders and key frames approved.

## 2026-11-11 boss-mage: build defaults taken while you were away (all proposed, change any)
1. Wall moved out to radius 164 (was 132 in the approved draft): the event camera sits 40 studs behind and outside the runner, which put it behind the wall on lanes 4 to 7. The room is 328 studs across; the look is unchanged.
2. Small ring lap feel: a lap is 465 to 767 studs, under 1 second at 800 studs/s. No speed cap was added, because 4.37 says real cruise. Look in Studio and say if a cap or a larger ring is wanted. Answered by the owner 2026-11-11: cap the run speed in her arena so the background does not spin. Cap 100 studs/s is proposed.
3. Vulnerable applies to all three of her moves (your Raga-defaults answer): after one undodged move every later hit costs 30 / 45 / 22.5%. Three undodged barrages empty a team.
4. Rhythm circles: the first circle appears 1.35 s into the golem move, 0.65 s before the 2 s wind-up, so that 4 beats with a 1 s ring fit before the slam.
5. A dodged slam dashes to the next lane like a Dodge bar dodge.
6. She enters by lowering from the broken dome in 1.5 s (Big Raga rises from below).
7. The Bosses popup's idle text names Big Raga and the sky arena today. Proposed for both bosses: "Every 30 minutes a boss awakens. Defeat it for a treasure chest!"
8. During her event the drop list still shows Raga's Treasure with "Big Raga 0.001%" (her rewards are Raga's until her own exist).
9. Also taken as proposed: camera pitch 14 in her arena; arena centre (0, 1200, -7000) (World 2: -7700, proposed 2026-11-27, clear of the wide layout's baseplate); the server judges the click times only, not where the click landed (same trust as the Dodge bar); status name "Crushed"; hit texts "You were struck by her lightning", "You were blasted by her barrage", "The golem crushed you"; "The Elf Mage is casting right now"; the move chat lines, invite title and hint, "The Elf Mage Defeated!" and the caption "Golem Slam! Hit every circle!" (all in BOSS_EVENT_SPEC "The Elf Mage").
10. Load at join: her pose data (269 KB) loads at join, like Big Raga's today, against section 7 "Join size". The fix rides on the unmerged lazy-data branch. Merge that next, or accept for now?
11. Gamepad players cannot press the rhythm circles (click or tap only), so they always take the golem slam. Add a gamepad path?

## 2026-11-11 boss-mage-2: defaults taken for the Stone Golem miniboss and the cards (all proposed, change any)
1. Golem HP is a flat 1,000, not per player. Her HP is 7,500 per player, so the golem falls in a few seconds with a full arena. Flat, or 1,000 per player?
2. The golem attacks every 5 s, slam then sweep.
3. The event's 8 minute timer keeps running while the golem stands, and a timeout with it standing pays nothing.
4. Vulnerable applies to golem hits, as on her moves.
5. Her HP bar dims while she is immune; the golem's bar is about 60% of her bar's size.
6. Rhythm: 3 circles, +/- 0.28 s, circle 14.5% of the screen height (19% on phones), all 3 needed.
7. Lightning and barrage keep their 10 strikes (4 under REDUCED EFFECTS), now spread over the 2 s window. More strikes?
8. Bosses cards: the server picks the next boss when it schedules the event, so one dimmed card can show "Next event in m:ss". Without that, no card can name the next boss.
9. Her Relics favour attack speed and luck. Names: Dwarf's Helmet, Hero's Bracelet, Elf Staff, Priest's Flask, Master's Grimoire. Odds as Big Raga's Phase 1 table. Her chest has no Sidekick roll (superseded 2026-11-11: every boss chest rolls its own Sidekick, design doc 4.37; see boss-king item 11).
Answered by the owner 2026-11-11: "approved, go with draft B" on the review page (cards B, all new key frames, Relics and chest). Items 1-9 stay as proposed values. Not answered one by one: golem HP flat or per player (built flat), strike rate (built as today's 10 per move), a boss portrait for Big Raga (not drawn). Upload of the new art: asked before g6's upload step.

## 2026-11-11 boss-mage-2: found while building (all proposed, change any)
1. Her pose data grew from 269 KB to 511 KB with the golem's own moves, and it still loads at join (section 7 "Join size"). Fix by merging the lazy-data branch, or by storing golem block positions only when they change. Which, and when?
2. Golem damage shows in a player's total but does not count toward the 5% share that earns rewards.
3. A paid spawn picks a fresh random boss; the announced next boss is unchanged.
4. The approved golem crumble inside the old slam move (4.8 s) is no longer played; the new approved `golem_fall` is the crumble.
5. Lightning's cost moved from 1.6 s to 2.0 s into the move, the start of the 2 s window.
Answered by the owner 2026-11-12: golem HP is 1,000 per player; the rhythm is slower (3 s window, 0.9 s apart, 1.5 s rings, +/- 0.35 s). Still open: pose data join size (recommendation given: lazy per-boss load), the Bosses button edit found in Studio.
Answered by the owner 2026-11-12: boss data loads per boss on announcement (the lazy-load recommendation); the Bosses button moves up next to Roblox's headphone icon. The Studio-only edit hiding the button while the Sidekicks panel is open was not committed: the new position should clear the panel headers; check after the move.
Superseded 2026-11-12, same day: the Bosses button is not next to Roblox's headphone icon; it sits in a second left column with the Team button (design doc 4.40). Boss data is sent 2 minutes before a boss's event, not at the announcement, and removed after the event (section 7).
Answered by the owner 2026-11-12: Team icon N3, upload allowed (image 89758623094700, ledger `tools/blender/hud_icon_assets.json`).

## 2026-11-11 boss-king: proposed values for The Golden King (all proposed, change any)
1. Size: 8 x a character (about 44 studs), standing on a gold mound, arms folded, no hover.
2. Arena dressing on the colosseum shell: sandstone pointed arches, 8 pillars, treasure mounds, urns, swords and spears stuck in gold, red drapes, warm gold light. Ring, wall, camera and the 100 studs/s cap unchanged. Answered, owner 2026-11-11: vault pass 2 approved, his reference look (grey-brown stone brick, round arches on short columns, torches, banners, gold doors, chests in the bays, gold mounds, stepped dais with a gold heap); counts stay proposed (22 bays, 12 torches, 10 banners, 6 mounds).
3. Entrance: he rises from the floor with his mound over `RiseSeconds`, like Big Raga (open question in BOSS_EVENT_SPEC; the other option is standing there already).
4. Gates of Babylon: 12 to 20 portals; 2.0 s of volleys, one every 0.15 s, 7 to 10 projectiles or beams each, across the arena; one Dodge bar before; hit 20% of a full bar, once per move.
5. Enuma Elish: 3 s red charge as the Dodge window, then a 2 s red-black beam over the whole arena; hit 40% of a full bar, once per move.
6. Shield Gates: 5 to 7 shields; no Dodge bar, no cost; boss-side `Fortified`, 40% less damage from everyone until his next move starts; the shields shatter then.
7. Fortified notice "The Golden King has fortified his defenses" in the red header style; chat "The Golden King raises his shields! He takes 40% less damage until his next move"; status icon with no seconds.
8. Defaults as Big Raga: HP per player, 8 minutes, late join, Vulnerable on Gates and Enuma Elish, Phase 1 Money, no Phase 2, no miniboss, uniform random pick over the 3 bosses; the move order Gates, Enuma Elish, Shield Gates with idles between, repeating.
9. Texts (the two move chat lines and "Enuma Elish tore through you" are fixed by the plan; the rest proposed): warning "The Golden King has arrived, take him down!!!"; chat "THE GOLDEN KING HAS ARRIVED, TAKE HIM DOWN FOR REWARDS"; move chat "The Golden King opens his vault! -20% stamina", "The Golden King unleashes Enuma Elish! -40% stamina"; hit texts "The King's treasures struck you" (Gates; my wording, not in the plan) and "Enuma Elish tore through you"; invite "THE GOLDEN KING EVENT" and hint "Teleport to fight The Golden King before the timer ends"; rewards "The Golden King Defeated!"; Bosses card "The Golden King is judging you right now".
10. Relics, priority damage and money gain: Common Gold Coin, Rare Royal Goblet, Epic Chain of Heaven, Legendary Golden Armor, Mythic Key of Babylon (the Dodge bar's key art), Secret World Core; bonuses follow Big Raga's pattern with Damage and Money first, then Attack Speed and Luck; ids `relic_coin`, `relic_goblet`, `relic_chain`, `relic_armor`, `relic_key`; odds Big Raga's Phase 1 table.
11. Chest "Golden King's Treasure", id `relic_chest_king`, with a separate 0.001% roll of `side_king`.
12. Sidekicks `side_king` and `side_mage`: Secret, +10% cruise +10% stamina, hit 40 every 1.5 s, sell 30 Gems (all as `side_raga`); `side_king` walks and fires a small Gate volley, `side_mage` flies and fires a small lightning bolt.
13. Key frames: `idle` 3, `gates` 5, `gates_window` 3, `enuma_charge` 4, `enuma_beam` 4, `shields` 5, `fortified_idle` 3; REDUCED EFFECTS 3 per volley, shields kept, sky tint dropped. Answered, owner 2026-11-11: key frames pre-approved for this boss ("finish end to end"); slices still rendered and shown, in-betweens may start without a second approval. Counts and REDUCED EFFECTS values stay proposed. (Superseded 2026-11-12: 10 key frames per move, see 2026-11-12 item 8.)
14. Please drop the 10 reference images (vault x3, Gilgamesh x2, Gates x3, Ea raised x1, key x1) into `../AnimeRun-orch/art-backup/anime_refs/boss_king/` before k2; they were pasted in chat only and are not saved.
15. Baked timings (k6, `src/late/BossKingPoses.luau`) as proposed defaults, 2026-11-11: lead-ins `gates_in`, `enuma_in`, `shields_in` 0.75 s each; `idle` 4.0 s; `gates` 4.4 s (Dodge window 0 to 1.6 s, volleys 1.6 to 3.6 s, cost at 1.6 s); `enuma` 5.6 s (charge = Dodge window 0 to 3.0 s, beam 3.0 to 5.0 s, Ea shown 0 to 5.6 s); `shields` 2.6 s (`Fortified` at 2.2 s); cycle idle, gates_in, gates, idle, idle, enuma_in, enuma, idle, idle, shields_in, shields, idle = 38.85 s. Answered, owner 2026-11-11 (relayed): baked timings stand as proposed defaults.
16. The key-frame pre-approval (design doc 4.37 Third boss, "his key frames") was applied to both Sidekick attacks (`side_king` and `side_mage`): confirm, or the `side_mage` attack goes back to a key-frame review. (Asked 2026-11-11; the orchestrator is asking the owner directly as well.) Answered, owner 2026-11-11 (relayed): the pre-approval covers both Sidekick attacks.
17. Vault atmosphere (`src/shared/BiomeEnvironment.luau` `VAULT` profile, **proposed**, 2026-11-11): ClockTime 0, Ambient 7A6A5A, OutdoorAmbient 5E5044, warm colour grade, no sun; torches range 70 / brightness 3.5; warm glow on the gold heap. The first pass was too dark and was replaced. Proposed default taken in the Studio verify; change any. (Superseded 2026-11-12 by item 10: the vault is retired.)
18. He does not hover (`BossArenaConfig` vault `HoverY` 0, `BobStuds` 0; **proposed**, 2026-11-11). Proposed default taken in the Studio verify; change any. (Superseded 2026-11-12 by item 10: he hovers.)
19. Gates projectiles (**proposed**, 2026-11-11): weapon shapes (sword, spear, cleaver, 13 to 19 studs long, spinning, gold trail) with thinner gold beams; shot flight 0.3 s (was 0.22). Proposed default taken in the Studio verify; change any.
20. Fortified notice (**proposed**, 2026-11-11): a red `FortifiedNotice` label under the boss bar, in the Warning's place, for 4 s. Proposed default taken in the Studio verify; change any.
21. Dodge openers (**proposed**, 2026-11-11): the `gates_start` / `enuma_start` schedule events are not Dodge moments; the bar opens only at `gates` / `enuma` (none for `shields`). Proposed default taken in the Studio verify; change any.
22. For information, measured in the 2026-11-11 Studio verify: vault PartCount 1,135 of the 1,150 cap; frame time in a volley median 16.6 ms, p90 17.5 ms, worst 19.3 ms (Studio). (The vault is retired 2026-11-12, item 10.)
23. Dodge bar hide (**proposed**, 2026-11-11 Studio verify): when a player drops out of the fight (exhausted, waiting) mid-prompt the bar hides at once, as it does while the golem stands, instead of playing the 0.3 s close (design doc 4.37 Dodge bar). Shared with Big Raga and the Elf Mage. Keep the snap, or play the close in both places?
Answered by the owner 2026-11-11 on the review page (https://claude.ai/artifact/6r7jJr5ykcdaAD574PHVH5): items 2 and 13 as marked above; models `boss_king` (2,872 tris, Ea massive, angular armor), `side_king` (2,422 tris) and `side_mage` (3,148 tris) approved; all the digital art (key Dodge icon, `Fortified` icon, portraits and heads, 5 Relics and chest, Bosses card) approved; upload allowed for the three models and all the Golden King art. Items 1, 3-12 and 14 stay open.

## 2026-11-11 power-ups: proposed defaults (design doc 4.44, POWERUP_SPEC)
- Rules-audit question, answered with the recommended option on the owner's standing word ("auto approve by recommended", 2026-11-11), change it if wrong: the Speed boost is also the exception to the 4.18 loading budget (budget stays at `MAX_CRUISE`; `RunHold` still catches a boosted runner because holds are not distance look-ahead; a late biome switch during the 2 s is accepted). Alternative: raise the 4.18 budget to 1.2 x `MAX_CRUISE`.
- Display constants, proposed: pickup pop 1.4x over 0.25 s, rim 16 pieces, glow light range 14, HUD badge 26 px. Stamina ring colour is the stamina bar's Full blue (60, 150, 255), the same as the HUD's blue number.
- Known: `SpeedLeft` pauses during a `RunHold` but `PowerSpeedUntil` does not, so the badge can empty while the server boost is still owed after the hold (code `shortcut:` in RaceService).
- Regular track runs only: none in boss arenas or duels.
- Rolled per player at each track start, fresh every run (a loss reset rerolls).
- Spots between 10% and 90% of the track, at least 300 studs apart; type 50/50 Speed / Stamina.
- A second Speed during a boost resets the timer to 2 s (no stacking); the boost carries across a tag-in.
- Risk (recomputed 2026-11-12 for x1.2 / 2 s): a Secret at 800 boosted to 960 studs/s covers 1,920 studs in 2 s; check the `RunHold` on Tracks 6-10 (4.25) still catches it.
- Ring size 12 studs, 6 over the rail; turn speed one turn per 4 s and glow breath 1.6 s (owner 2026-11-11 picked turning and glowing, no ground ring).

## 2026-11-12 boss-anim-rework: open items (design doc 4.37 "Animation rework")
1. Pilot move: Enuma Elish **proposed** (it shows the rig, the charge, the hit and the beam in one move). Another move first?
2. Uploads: the jointed `boss_king` and `boss_mage` meshes need the upload word per batch. Drawn impact frames (2 to 3 images per signature hit) are optional and need their own word.
3. Vault part cap: the king's elbows and knees add 4 parts to a room at 1,135 of about 1,150. Reported after the build; over the cap needs a ruling (raise the cap, or merge vault dressing). (Superseded 2026-11-12 by item 10: his own arena has its own part budget.)
4. The clips show the king's Enuma Elish shirtless with red markings and his Gates cast with hands in his pockets, in a jacket. The model stays in full golden armor (evidence file, 2026-11-11 choice) unless the owner asks otherwise; only the staging is taken.
5. The clips show a honeycomb barrier and tentacle attacks. Neither is one of her moves; not built.
6. Pose data will grow with the extra joints (`BossMagePoses` is 511 KB). Sizes reported at each bake; no cap is written.
7. PR #13 (hotfix `BossVfx.Start`) is open and not in main; this branch starts from main without it. Merge it first, or this branch merges main again after it lands.
8. Owner 2026-11-12: 10 key frames per move before in-betweens; the whole arena flashes or shakes on boss hits; runners' auras and trails are decreased during events. Recorded in 4.37 and the spec. Proposed amounts, change any: aura particles 0.25 x, trails 0.35 x opacity, and the 2026-11-06 event boost (2.5 x aura scale, trails 1.5 x longer) removed. If the boost should stay and only brightness drop, say so.
9. Arena-wide flashes are capped at 3 full flashes per second and are off under REDUCED EFFECTS (photosensitive players). Proposed.
10. Owner 2026-11-12: the Golden King gets his own arena from the concept image (open-air sunset stadium, glazed gate, winged lion statues, treasure mound), larger than the colosseum; he keeps his size, hovers and gets stronger effects. Recorded in 4.37 and the spec. Proposed, change any: ring inner radius 110 and wall 250 (about 1.5 x the colosseum; a lap grows from about 620 to about 870 studs, so laps take longer at the same cap); hover 12 studs over the mound, bob 1.5 studs; part target about 1,200. This retires the vault the owner approved on 2026-11-11 and its lighting item 17, and replaces item 18 ("he does not hover").
11. The banner emblem and the statues are drawn in-house from the concept's idea (a gold winged emblem; winged lions with crowned heads). The concept image itself is look-only and is not shipped.
12. A longer lap changes how often a runner passes the same spot but not stamina or damage rules. If lap time should stay as in the colosseum, the cap would rise with the radius instead: say so.
13. Rules audit 2026-11-12, needs the owner: does a move's 2 s strike window count inside that move's 10 key frames (as written now, **proposed**), or does each window get its own 10? It matters for `lightning`, `barrage` and `gates`; the pilot move (Enuma Elish) is not affected.
14. Rules audit 2026-11-12, needs the owner: is 10 key frames per move the rule for future bosses too? The `/new-boss` skill still says 3 to 5; today the 10 is written only for the Elf Mage, the Stone Golem and the Golden King.
15. A field-of-view punch on hits was dropped from the rework: the event's FOV is locked (owner 2026-11-06). Say so if a short FOV kick on boss hits is wanted as an exception.
16. Owner 2026-11-12 on the Enuma Elish key frames: the Gates portals a bit bigger and better looking than plain yellow glowing circles; Ea's white wind lines swirl and spin. Recorded in the spec ("Animation rework"). Proposed: portals 1.25 x. Portal design drafts are shown before any upload. The owner has not yet said whether the 10 key poses and the jointed model themselves are approved.
Answered by the owner 2026-11-12 on the review page (https://claude.ai/artifact/5ZJxJCKo8XGcDMzXdqbJ7Z), "everything looks good, go for sun wheel for Babylon circles and inside for 8th decision": model, Enuma Elish keys, wind swirl, arena look and camera approved; FOV 60 in his arena taken as approved with the camera (read by the orchestrator from "everything looks good"; say so if the FOV should stay 100); laps longer at the same cap (item 12); portal C; item 13: windows count inside the 10. Still open: item 14 (10 keys for future bosses), item 15 (an FOV kick on hits: none).
17. The jointed Elf Mage is 4,148 triangles against the 3,000 budget (**proposed**); the shipped 6-part model was already 3,352. Most of the rise is her tails cut into 3 segments each (about 260 each); 2 segments would save about 270. Built and keyed as is under the night's pre-approval; the budget, or a trim, is the owner's call.
18. His arena in game (a8): the top arcade's round arches are chamfered stand-ins (round needs a mesh upload), and engine materials stand in for the draft's stone, glazed brick and paving textures (needs image uploads). In-game captures look flatter and more orange than the Blender renders. At the Enuma Elish raise, Ea reaches through the HP bar from the lane camera. Say which of these to fix and give the upload word for the textures and arch mesh.
19. Enuma Elish beam sweep (a5c): the beam now turns with his baked hip turn (spec "Pose-tied effects"). From the approved keys the hip yaw runs 180 at 3.0 s, -70 at 3.9 s, 72 at 4.85 s, 0 at 5.6 s, so the beam covers about 250 degrees of the ring (estimate from the keys, not measured), while design doc 4.37 says the beam and cyclone "sweeps the whole arena". Gameplay is unchanged (the server hits everyone). Choose: re-key the beam keys so his hips turn a full circle, add the old even turn on top of his hips, or accept the hip turn.
Answered by the owner 2026-11-12, morning ("approved all but one"): items 13, 17, 18, 19 and the overnight review: approved as built (read by the orchestrator as: mage budget accepted at 4,148, beam keeps his hip turn, hover and arena stay as built, uploads allowed for the jointed king and mage meshes and portal C). The one change: barrage circles spawn slower, one by one, all before the beams fire, a bit bigger. Still open: item 14 (10 keys for future bosses), item 15 (FOV kick on hits), arena textures (none drawn as image files yet; the arena keeps engine materials, `arena_ids_listed` stays red until a texture is made and uploaded).
Answered by the owner 2026-11-12 ("questions: your recommendation"): item 14, yes, 10 key frames per move for every future boss (design doc 4.37, `/new-boss` skill updated); item 15, no FOV kick on hits, the event FOV lock stays.
20. Owner 2026-11-12: boss effects have no reduced version; the Effects toggle and Roblox Reduced Motion wipe boss VFX completely. Taken by the orchestrator: gameplay telegraphs (strike marks, Dodge bar, rhythm circles, HP bars, status icons) stay visible in both modes, because hiding them would hide what to dodge. Say if those should go too.

## 2026-11-13 boss-vfx-360
21. Owner rule "Blender renders are the final look": the 2026-11-13 changes (Zoltraak lasers with black mist, the 360 degree portal wall, the 360 degree Enuma sweep) were approved from schematic mock-ups (https://claude.ai/artifact/6LT1q5EMEAPvXo63p3QQP7), not Blender renders. Built in game first; the barrage, gates and enuma Blender sheets are not re-rendered. Choose: re-render those sheets to match, or let the game captures stand as the new target. Item 19 (hip-only sweep) is superseded by design doc 4.37 "Boss effects after playing".
Answered by the owner 2026-11-13 (later): item 21, re-render the barrage, gates and enuma sheets in Blender and approve them before the game is changed (design doc 4.37 "Boss effects after playing").

## 2026-11-19 team-dojo: Team Select night-dojo drafts (review https://claude.ai/artifact/HxHn7rXzL3VSMb7hyADaCJ)
Blocks: d3 (rules and build). Summon is preserved (owner 2026-11-19).
1. Pick draft A (reference 1:1), B (reference + brief: carousel, paper plates, rule altars) or C (A + carousel, gear section, swap preview, rarity chips); plate main or alt and fixes (lantern orange, bluer windows, hall detail).
2. Altars: the reference's dark-wood, gold two-tier altars replace 4.45's pink top / cyan rim / sakura emblem?
3. Relic and Sidekick icons: reference squares or 4.45's diamond and circle?
4. "Team 1" dropdown and pencil: 4.45 says one team, no rename. Decoration, add renaming, or drop?
5. Lv. and Power: no such stats; drafts show cruise. Keep cruise, or a level system as its own feature?
6. Team Bonus: only 4.8's series/preset stamina and cruise. The brief's damage, HP, drop-rate, pity bonuses would be new economy rules.
7. Carousel (picked member rotates to the centre) or fixed order as in the reference?
Answered by the owner 2026-11-20 (approved the Studio captures https://claude.ai/artifact/16AdtJyLjWfV8AUwD2mo4D): item 1, the reference layout (draft A, Makimono) with the Summon parchment scroll look; item 2, the reference's dark lacquer two-tier altars with gold trim and gold-orange rings; item 3, square relic and Sidekick icons as drawn; item 7, the approved captures show the reference's fixed order (slot 1 centre); what the ‹ › arrows do stays open. Items 4, 5 and 6 stay open (design doc 4.45 "Team Select night dojo"); the plaza Team altar's look is a new open question.

## 2026-11-23 w2-cast: World 2 cast drafts
Answered by the owner 2026-11-23 ("approved", from the contact sheets): items 1, 3 and 4 as shown. Still open: names and rarities, 2 (publishing) and 5.
1. Approve, change or drop each of the 42 drafts (sheets `assets/characters_avatar/review/world2_*.png`, list `docs/WORLD2_CAST.md`).
2. Licensing: every draft is an unlicensed reference. Two subagents declined to draw recognisable characters (One Punch; Saw Man and Solo); the orchestrator drew those 14 as private drafts. Publishing waits on your decision; section 5 records that you accept the takedown risk.
3. `dan_hex` Jijo: human form (built) or the Evil Eye form?
4. Are Sidekicks exempt from the block-body rule (`side_acrobat` has slim limbs), and are foot claws allowed on `solo_ant`?
5. `Model.block` in `tools/blender/build_boss_event.py` can turn a block inside out (false mauve shading in portraits). Fix it in the shared file? That would change already approved Sidekicks. New Sidekicks use `tools/blender/sidekick_solid.py` or their own box instead.

## 2026-11-24 w2-cast in game: rules audit of 7c12537 (FAIL), merge blocked on these
Answered by the owner in session 2026-11-24: 1 approved; 2 exactly 9e18 allowed ("at most"); 3 and 4 approved; 5 names and ids final; 6 uploads were meant; 7 use the fixed versions (uploaded, 2 models and 4 images); 8 poses approved. Open: 9 (measure odds resolution).
1. Draft rule, not in the design doc: "A server loads only its own world's character and Sidekick models at start, plus those every world shows; another world's model loads when a player in the server owns it or a rig wears it." Approve as a 4.47 rule?
2. Conflict: 4.47 says "Eternal odds stay under 9e18"; WORLD2_SPEC, CHARACTER_GACHA_SPEC and the code give `punch_void` exactly 9e18. Which holds?
3. Eternal is missing from BAG_AND_AUTOSELL_SPEC Prices (25,000 proposed), the TEAM_AND_STAMINA_SPEC rarity tables (32 s proposed) and the CHARACTER_GACHA_SPEC Rarity row. Approve the numbers?
4. Structural rules not in your words: full cruise for World 2 characters in World 1; starters exempt from x0.1; no Secrets in World 2; shared pity; per-world Index; Daily Day 7 cap at Legendary in World 2 (nothing once all are owned). Approve or change?
5. Names: Yunho, Bange, Ferne, Airah, Solara, Katanah, One Punch, S-Class, Ajin Guild, presets. Ids: `kaiju_`, `punch_`, `solo_`, `saw_katana`, `solo_goliath` are title or character words; ids are permanent after the first real save.
6. Were the 127 uploads what you meant? Their only basis is "until everything is ingame ... I preapprive all decisions".
7. `side_lucky` and `side_acrobat`: use the fixed normals (f822beb)? Needs 2 models and 4 images uploaded.
8. Sidekick attack slices: approve?
9. SUSPECTED, not measured: odds near 1 in 9e18 (and World 1's 5e18) may be finer than Random:NextNumber resolves. A chained-draw fix is on local branch orch/world2/rare-odds-proposal (e64e6b2), not on the merge branch. Measure in Studio first, then decide, World 1 included.

## 2026-11-24 world2-awakening-rewards: review of f25567c and 743d6d8 (open, proposed defaults in place)
Nothing here is decided; the game runs the proposed default named in each item until the owner answers.
1. World 2 Money step: x2 per track (placeholder in place) or x1? Simulation from zero Money, no boosts, at World 2
   Track 1: all 39 World 1 upgrades in 2 wins; rebirth 6 in 1 win, 8 in 7, 10 in 102, 12 in 1,619. At World 2 Track
   10: rebirth 12 in 4 wins, 15 in 203.
2. Awakening stars give no cruise past the 800 cap (the stars join the speed multi before `MAX_CRUISE`; an Eternal at
   rebirth 5 is already past 800, so 31 Copies buy it stamina only; the Backpack says "cruise at max"). Keep, or let
   stars pass the cap?
3. Stars raise boss damage through cruise (boss damage reads the team's cruise). Keep, or leave boss damage out?
4. Upgrade gates read World 2's own `BestTrack`, so tier 3+ upgrade tiles relock in World 2 until its tracks are
   beaten. Keep, or gate on the best of both worlds?
5. Slot 4 has no aura or trail: `MarketConfig.SLOTS` = 3 in the shared save. Add a fourth slot in World 2, or keep 3?
   (Moot 2026-11-26: the owner removed the fourth team slot, design doc 4.47.)
6. `LastBossTeam` is shared; a World 2 team of 4 saved there loses its fourth member in World 1. Keep, or save it per
   world? (Moot 2026-11-26: World 2's team is 3, design doc 4.47.)
7. 11 World 2 hero landmarks fit nowhere on their own ground at the approved scale (largest fitting scale in
   brackets): HQ 0.75, ChainTower 0.20, HeroHQ none, Crater 0.40, School 0.60, OldWoodHouse 0.60, GiantCorpse 0.50,
   DefenseHQ 0.90, Town 0.60, RuinedCastle 0.90, IslandVolcano 0.30. Shrink them, drop them, or widen the junction
   gaps (5,000-stud gaps clear all but push the farthest road out to 27,144 studs)?
8. Confirm the 7 hero moves in `tools/blender/world2/hero_moves.json` (Railgun 2,410 and LairTower 5,620 studs are
   large).

## 2026-11-24 World 2 test coverage gaps (open work, none of it is done)
In the World 2 place the server harness reports these as SKIP with a reason, counted apart from pass and fail
(`TestConfig.World1Only`, `TestConfig.World1TrackTests`). A SKIP is missing coverage, not a pass. Goal `w2-game` says
"the track tests and environment scenarios are green in the World 2 mode": that is not met while these stand.
1. Track tests: `ServerTest/TrackTests` holds the briefs of World 1's ten tracks only. World 2's ten tracks have no
   briefs. A brief states the owner's limits per track (length, width, radius, grade), so they need the owner's numbers
   or approval of numbers taken from `docs/WORLD2_SPEC.md`. Covered today: `runner` runs all ten World 2 tracks,
   `world_layout` places them.
2. `environment`: every check names one of World 1's ten biomes. World 2's biomes are checked offline only
   (`tools/lune/biome_harness.luau`, WORLD=2); there is no Studio scenario for them.
3. `roll_anim`: no longer skipped (e9d7cfad, 2026-11-24): the scenario follows the place's cast. Offline only so far
   (World 1 77/77, World 2 77/77); its Studio run in both places is still owed.
4. Narrowed to World 1 inside scenarios that still run in World 2: `npc` holds enemy names to World 1's cast (World 2's
   enemies are still proposed); `weather` expects event-only characters in World 1 only (World 2 has none specified).
5. `assets_ip`: now in `TestConfig.World1Only` (2026-11-30, audit PERF-15). It checks World 1's ten theme modules
   only, and World 2 ships only `Speedway` and `Snow` of them (`globIgnorePaths` in `world2.project.json`). World 2's
   ledgers are not checked in Studio; no World 2 scenario yet.

## 2026-11-24 roll_anim in World 2: emphasized roll across worlds (open; the game runs the rule as written)
1. Design doc 4.40 says a roll gets the big popup when it is undiscovered and at least 100 times rarer than the
   "3rd-rarest discovered character", with no world named, and 4.47 keeps discoveries shared. So
   `GachaConfig.IsEmphasized` counts World 1 discoveries in World 2: a player who owns three World 1 Secrets (1 in
   1.6e16 and rarer) has a bar of at least 1 in 1.6e18 there, and only Eternals can get the big popup in World 2. Keep,
   or count only the current world's discoveries in each world? Blocks nothing; the tests hold the rule as written.
2. In the World 2 report the checks `service_roll_new_secret_emphasized` and the auto-roll pause run on the place's
   rarest character, an Eternal (hold 5 s, 4.47), under their old names. Rename them, or leave?

## 2026-11-25 Track 1 and 6 swap, dead kaiju rework (swap layouts of round 7 approved by the owner 2026-11-25, HQ left out for now; kaiju items open; nothing in the ledger or uploaded)
1. Elven RuinedCastle on Track 1: no legal spot at the approved scale 1.5 so far; it fits at 0.52. Default: not built at
   1.5's rule. Keep it at 0.52, or leave it out? (Audit of cb6d716e: 0.52 without a ruling is a FAIL.)
2. Elven hill Town: no legal spot on Track 1 either (it had none on Track 6). Accept?
3. Devil Hunter HQ on Track 6 fits at scale 1.0 but its box overlaps 11 other-track props. Part of the overlap question.
4. Kaiju site fill: 169 of 185 added props overlap other tracks' draft props (counted before the swap); the kaiju's own
   box overlaps 19 and 25. Cut to the clear ones (about 16, apron bare again) or keep them?
   Answered by the owner 2026-11-25: cut to the clear props; round 5 of the kaiju approved.
5. Kaiju references: `build/world2/refs/KaijuBase` is only on the Mac, the linked wiki refuses automated access; no
   image comparison is done.
6. Kaiju rework, rules audit of 55f74eed (NEEDS OWNER): all 8 frozen SweeperVans moved along the road to stand by the new
   sites. Are the vans part of the reopened site, and do the new spots stand? (Approved round 5 shows them moved, but the
   move was not pointed out to the owner.)
7. The kaiju's own box overlaps 17 and 24 other-track props (against cb6d716e), most of them Track 6's. Leave them, or
   reopen those layouts to remove them?
8. Swap round 2 (39311940), rules audit: "approved turn" is not defined for a re-laid layout. Default: the old draft's turn
   rules. Do more statues (3, was 2) and army Ranks (7, was 4) on Track 1 stand? Two HQs on Track 6 overlap 9 and 3
   other-track props (item 3's "11" is replaced): both, the second only, or neither?
9. Kaiju vans (item 6): 5 of 8 can return to their frozen spots (bb93b6c4 scratch test); 3 would stand inside the kaiju.
   Kaiju overlaps with exempt props counted: 21 and 28 (item 7's 17 and 24 left them out).
10. Swap round 3 (c45275d7): close-up model counts on Track 6's longer road (2.95 times Track 1's): Mansion 95 (48), Apaato
    60 (35), Konbini 65 (16), Retro 2 (1). Accept? Second HQ is now out; the one HQ overlaps 9 other-track props (item 8).
    Track 1 options rendered, not exported: castle at 0.52; statues and Ranks turned to the runner (6 Ranks).
    FarWood and RoofTile are not built on either track. Review page: https://claude.ai/artifact/Ng3id1ML1KNxWoYP1xoZ4E
11. Swap round 4 (2d0d07a9; scores T1 7, T6 7; rules audit: no violations): the four Ranks overlap 6, 1, 1 and 2 (agent-1's
    count; the audit's table lists 1 for the last) other-track props. The finish Rank at (364, 399) stands about 13 studs
    from Track 2's RuinB and nearer Track 2's road than Track 1's. Keep it, or leave it out (the finish goes emptier)?
    Item 8's Rank and statue counts are back to the old 4 and 2; its second HQ is out.
12. Scenery overlap across tracks (the open overlap question, now seen in renders with all ten tracks drawn, 5747dda6
    track01_ElvenPlains/context and track06_DevilTokyo/context): other tracks' scenery fills Track 1's views, and the
    old layouts intersected too. agent-1's mesh test, props of ours touching another track's: old slot 1 154 of 338,
    old slot 6 240 of 652; round 5 Track 1 21 of 255, Track 6 95 of 746 (Track 6 lost 88 props for it). The finish Rank of
    item 11 was inside Track 2's RuinB and is removed. A rule for which track owns which ground is needed first.
    Ruled by the owner 2026-11-25: nearest road owns the ground (WORLD2_SPEC "Ground ownership"); full count first.
13. Ground ownership, details the ruling does not give: the plaza's ground; centre or whole footprint of a prop; heroes
    that fit no spot under the rule (leave out, shrink or move far). Asked with the full count.
14. Swap round 5 (5747dda6) scored T1 6, T6 6 (bar 7) on its own scenery; round 6 waits for the ownership count.
15. Audit of round 5 (NEEDS OWNER, no hard violation): Mound 4 to 0, LowBlock 3 to 1 and item 10's counts are stale (now 63, 49, 57); moved props keep their old turn; the 5% / 15% overlap limits are in no doc. Harness exit 1 on the 10 known unplaced heroes only (ROAD 47/10, TRANSFORM 10684/0, PIN 11/0, 154 warnings), run twice independently.
16. Ground count (docs/proposals/world2_ground_count): (a) base centre moves 12% of props and leaves 107 touching pairs; (b) any footprint point 17% and 0 pairs, but T1 would lose 40 to 65% of its own views. Recommend (a), props touching a neighbour fixed one by one. Which?
17. T6 HQ, T5 Railgun, T7 Nest, T8 LairTower stand on another track's ground and have no legal spot under the rule (all approved heroes). Keep them as exceptions, or leave them out? T4 Hospital would move 1987 studs. Until ruled, round 6 leaves HQ where it is.
18. Kaiju fill after the swap (docs/proposals/kaiju_dry_run): the re-cut keeps 12 props, 9 of them round 5 candidates the swap frees; only 3 of the committed 10 survive. Do freed props come back (12), or may the fill only shrink (3)? The 8 committed site renders match neither. Kaiju overlaps now 25 and 28.

## 2026-11-25 Spawn drafts: world gate, Summon altar, markets and merchants (renders only; nothing in game)
1. Gate: blind re-score B 7.8 (recommended), A 7.0, C 6.8, current 4.3 (bar 7). Pick one? Any pick moves the floating label, B and C need a non-disc touch part, and each needs a locked and an open mesh.
2. Gate spawn view: the Index board and a sky-loop post cover about the right half of every gate, today's included. Move one, or accept? The 1.3x option touches no neighbour but overhangs the floor corner by 6 to 7.4 studs and does not fix it.
3. The approved Rift Shrine rift is a spiral disc; the gate drafts dropped a spiral for design doc section 5. Keep the rift as is?
4. Altar (blind scores A 7.6, B 6.4, C 6.1): all three read poorly from the spawn because the Saitamo pedestal (11.6, 12.5) and a sky-loop post stand on the sightline. Move the pedestal, or accept? A is in a revision round.
5. A reviewer says the orange and black runner model used as a scale dummy (repo model, not the altar) has a red swirl on its back close to a known ninja series emblem. Check it against design doc section 5.
6. Markets and merchants (blind scores A dojo 7.3, B rift shrine 7.5, today's 3.5): which direction, and in which world? WORLD2_SPEC says World 2's services are unchanged from World 1, so B there needs a rule. Merchants at the stalls are new figures and need a design doc line before code. Likeness fixes from the review are in a revision round.
7. Stalls are small from the spawn at today's sizes. Allow bigger ones? The sky-loop leg also hides the Index's middle.
8. Altar A after its revision (f76bf1b5): blind 7.3, spawn view 5 (6.5 with the statue moved 8 studs, rendered as an option). Pick A, and move the statue?
9. Two altar reviewers flag the models in the renders, not the altar: the Mythic in the pictures (side_general) has a moderate likeness to a known ninja series armoured giant, and the dummy runner a red spiral. Check both against design doc section 5.
10. Drafts final state: gate B 7.8, altar A 7.3, markets B 7.25 and A 6.9 blind (A before its last fix pass). On adoption: the stall neon lines, wall screens and the SIDEKICKS header must be re-placed. The altar renders show a World 2 Mythic in a World 1 plaza as a display stand-in. The leaf_hero red swirl is its documented changed mark (CHARACTER_ART_REFERENCES.md:9); the modelled shape was not checked against it. Renders: assets/plaza_draft2/{gate,altar,markets}.
11. Answered by the owner 2026-11-25: gate B, gate A as the boss gate, altar B in World 1 and A in World 2, markets B in both, roster models as merchants. Still open: where the boss gate stands and whether entering it joins the event (proposed: the Bosses panel's Go); which character at which stall; moving the statue or the Index board (items 2, 4, 8).
12. Answered by the owner 2026-11-25: boss gate next to the Summon altar, opens the Bosses popup, closed without an active event; the statue and the Index board may move. Waiting: three boss gate spots and the new layout, as renders.
13. Merchants (drafts, orch/world2/w2-merchants): proposed Shop Nammi, Potions Sakara, Market Rengoko, Index Frierin, Sensei Kakashe, the same in both worlds. Frierin is a World 2 character: use her in World 1, or Gohon? Kakashe is at 0.75 scale under the 6.2 header limit: raise the header, or Pikolo? The headband and sleeve swirls are the models' approved marks; merchants would show them constantly. First review below bar (pose, polish, spawn view), revision running.
14. Merchants revised (8290f897, https://claude.ai/artifact: "Merchant Cast Review", private): blind Shop 7.75, Market 8.4, Potions 6.9, Index 5.9, Sensei 5.5 (the last two mostly from sightlines). Reviewer would use Orihima at Potions, Gohon at Index, Kakashe at full size (header up 1.9) or Pikolo. Small clip fixes to the approved stalls (lectern, shards, rings, lanterns) need the owner's OK.
15. Boss gate (90f825ff): blind 7.9. Spots S1, S2, S3 and S4, layouts minimal and fuller: private page "Spawn Layout Proposals". Reviewer and lead: S4 with the fuller layout; it moves the Team altar and three sky-loop posts. Altars B and A: blind 7.6 each before B's last polish pass (012abf93).
16. Audit of altar-b, boss-gate and merchants (no violations, drafts only). Before adoption: approve the revised look of altar B (petals, Mythic 17.5 studs, label moved); S3 is 95 studs from the altar so it does not fit "next to"; S2 and the fuller layout move ring pieces the base rule keeps; merchants must count as models "every world shows" (4.47 loads only a world's own models). Layout images carry no "proposed" caption.
17. Answered by the owner 2026-11-25: merchant cast as drafted; Gojio at the boss gate as an E-prompt guide. Still open: the boss gate spot and layout, altar B's revised look, the small stall fixes, Kakashe's header, the guide's dialogue text.
18. Owner 2026-11-25 "approved all continue the merge": recorded as S4 + fuller layout, revised altar B, stall fixes, and swap and kaiju to proceed when they pass their checks. Not answered: uploads and place saves (boss models, new assets), Kakashe's header, Frierin in World 1 (kept as drafted), ground rule (a)/(b) and the four no-spot heroes, kaiju fill 12 or 3, vans.
19. agent-3's blind scores at 1a3e5795: altar B unlocked 8, locked 7; merchants 7 in both worlds (Index keeper 6); layouts before 5, minimal 6, fuller 8. Remaining faults are with agent-1's build plan. Section 5 asks: the headband swirls and the arm tattoo on the merchants must be confirmed as approved marks.
20. Plaza build (feature/alex/plaza-build 08733df2, 74 pass / 53 red offline, not merged): blocked on uploads (8 gate and altar assets, stalls, Index and Sensei dais, SkyLoop) and place saves. Owner to rule: the gate's left pillar on the join view and the statue over RACE START come from the approved spots (88% and 94% visible now): move either, or accept? Also Kakashe's size and header, the altar Mythic's size (7 in game, 17.5 / 25 in the drafts), cyber accents on set B roofs, merchant models under 4.47.
21. Boss guide (feature/alex/boss-guide 1bfdc8a1, off until the gate is built): approve the six lines in docs/BOSS_GUIDE_SPEC.md; below rebirth 1 shorten the talk or keep it; leave Money and Gems out of the rewards line; a kanji in its title. Render of the popup not made yet.
22. Swap round 6 (017accdb): blind T1 game 7, context 5; T6 game 7, context 7. Audit: no violations, NEEDS OWNER 9. Office towers on Track 6 fell to 0 without notice (back in round 7). HQ stands inside two T7/T9 props (item 17). Finish Rank not readable from the finish view. T1 context stays 5 because neighbours' props stand in its views (ground rule (a)/(b)).
23. Boss gate and guide audit (42566847: 4 small violations, fixing; nothing merged). Ship the Parts stand-in gate publicly before the real mesh is uploaded, and without Gojio? Until answered the gate gets an off switch. The loop posts still stand at 45/100/315 (mesh upload needed). Guide: 5% "of that phase's HP" is proposed.

## 2026-11-25 `plaza_build` in the full suite (answered, owner 2026-11-25 "yes to all": (c), done on feature/alex/boss-guide-b)
- 23 of its 149 checks fail in Studio by design: 22 wait for the uploads and unbuilt pieces, 1 (the sensei's dummy) for the merchants. It is in the always-on list,
  so the full suite stays red until then. Options: (a) keep it, red until the uploads; (b) the whole scenario on demand until
  then, which also takes its guards (stall spots and prompts, the gate switch) out of the full suite; (c) split it: the guards
  stay always on, the waiting checks go on demand as `plaza_build_pending`. Recommended: (c).
24. Swap round 7 (ab8457cf, not merged): blind T1 game 7, context 5; T6 7 and 7; harness only the known 10; audit no violations, NEEDS OWNER: HQ exception, see the renders ("Track Swap Round 7", private page), base centre or footprint, counts. cross_track no longer checks that Cottage and RuinWall hide a landmark. T1 finish Rank left out.
25. World 2 scenery (feature/alex/w2-visual-bugs 3a402d6a, not merged): white-mesh fix (code only, +56% per channel on textureless meshes; previewed in Studio, T7_white_preview.jpg and T8_white_preview.jpg: buildings and arches lighter, darkest props still near black); grass fix (code only, a brown strip of 2 to 4 studs beside walls); colour-export fix (branch feature/alex/w2-color-export, needs re-export and upload of up to 115 meshes). Merge the white fix? Grass strip ok? Lift the re-export hold?
26. Owner 2026-11-25 "yes to all" answers items 22 to 25 and the round 7 questions: see the change log. Not covered: publishing a place; vans; kaiju fill 12 or 3; altar Mythic size; Frierin loading in World 1; the join-view and RACE START nudges.
27. Colour test 2026-11-25: 3 re-exported test meshes (Model ids 102407104862477, 75494404082733, 102218522034315, test names, not used in game) beside the old ones and the approved colours in Studio: the new ones match, the old are near black (assets/world2_draft/audit/lighting_2026-11-25/color_test.jpg). The World 2 re-export hold is lifted by the owner's condition; the ROBLOX_OPEN_CLOUD_KEY in the Mac's zshrc is stale, ANIMERUN_OPEN_CLOUD_KEY works.
28. Plaza exports (feature/alex/plaza-export 209f065e, audited: no violations). Owner: closed boss gate has two additions not in the approved draft (dark rim behind the door joint; gold plate, studs and point on the back of the seal): keep, or export the draft exactly? ("Closed Boss Gate Details", private page.) The other 13 pieces are not held; upload tool gets a key filter first.
29. Answered by the owner in agent panes 2026-11-25 (verified from the pane text): altar Mythic 17.5 / 25, header over the crest, closed gate the approved draft, smaller Kakashe, Frierin may load in World 1, accents stay (agent-1's five questions); Gojio does not talk below rebirth 1 (items 18, 20, 21, 26 updated by this).
30. Answered ("lit landmarj approved", 2026-11-25: option 1; renders to the owner before merge). agent-3's blind score of swap round 8 (b6ae408f, merged): T1 game 7, T1 context 5, T6 game 7, T6 context 6 (below the bar of 7). With the HQ out (owner, "for now") Track 6 has no lit landmark: 01 and 04 end on other tracks' dark shapes. Options: another lit landmark at the 01 bend and the finish, built from pieces the track already has; or accept.
31. Answered ("keep colours, drop the limit", 2026-11-25, after the Studio pictures). The locked Mythic's approved colours (owner "prposed approved", 2026-11-25) were approved on a wrong contrast figure. Measured against the draft surfaces behind it (proposed limit 2.5): World 1 lotus (74, 66, 92) fails on 4 of 7 surfaces, about 55% of the view, worst 1.51; World 2 roof stage (132, 120, 152) passes on the dark disc (65.7%, 3.66) and fails on 4 of 5 smaller surfaces (gold ring 1.15), worst 1.03. Options: keep the colours and drop or lower the limit; keep the limit and choose new colours; judge only against the main surface. Studio pictures of both altars come first (`plaza_build_pending` altar_locked_reads waits on this). The old colour (24, 22, 30) had more contrast but no readable shape.
32. Answered ("drop two vans, keep the rubble under the fill, ok", 2026-11-25, in agent-2's session). Track 5 kaiju, game export (proposal feature/alex/kaiju-export 57a291cb, not merged): (a) two game vans touch the kaiju at site 1: row 226 at (-884.3, -787.4), 18.6% of it under the body, and row 228 at (-898.2, -746.7), touching it slightly; the other five touch nothing. Move those two, drop them, or keep them. (b) The 12 fill props stand over frozen Rubble rows (10 rows at 43% to 95% under a prop, more by less; corrected by agent-2) and one frozen Apartment (row 154) intersects a fill Apartment; the round 5 renders already showed this. Keep, or drop the rubble under the fill. (c) 4 Rubble rows standing inside the bodies are dropped by the export (more than half their vertices under a body).
33. Answered ("Four tracks", 2026-11-25). World 2 skies: no World 2 track has a sky of its own; every track shows Roblox's default sky, so Hell's Gate (Track 10, card "The red sky of Hell") shows a blue sky (agent-1, from code, 2026-11-25; feature/alex/w2-bugs2). Proposed: in-house gradient skyboxes made from each approved draft's sky colours, Track 10 first, then 3 DemonCastle, 9 GoldenCity, 7 AntIsland; blue-sky day tracks and night tracks keep the default. Needs your word, then upload and review. Track 10's layout and meshes stay frozen.
34. Answered ("0 to 4 is fine", 2026-11-25). Brown strip round slabs (orch/world2/w2-visual2, offline only): your "brown strip of 2 to 4 studs" named the road. Round finish slabs, the plaza and the effects floor the strip now reaches at most 4 studs, but because terrain is drawn in 4-stud blocks it is 0 to 4 studs depending on where a slab edge falls (some slabs get 0 to 1 stud of brown). Accept 0 to 4 there, or must it be at least 2 (that would push some sides past 4)?
35. Answered ("keep the overlap is ok", 2026-11-26). Track 6 against the new kaiju: the kaiju's boxes overlap Track 6 props (19 at site 1, 20 at site 2; "shown, not ruled on"). The game keeps Track 6's committed layout, so in game those Track 6 buildings and the kaiju stand into each other. Re-running Track 6's layout tool against the new kaiju would take out or move about 30 Track 6 props near the two sites, around (-950..-720, 700..910) and (-960..-780, -1010..-870), and move two Offices (765 -> 746 placements). Options: re-run Track 6 against the kaiju (renders first), or keep the overlaps.
36. Open (owner 2026-11-26): World 2 tracks re-laid much wider, about 600 studs road to road (owner pick), straight allowed, little to no overlap. Which layout option (agent-1 proposal, pending) and its rule entry for WORLD_REDESIGN_SPEC section 3 ("spirals outward", placeholder) and WORLD2_SPEC (spacing choice overruled). Rendering faults to fix: ground/grass/z-fighting, other tracks visible, dark props.
37. Answered (owner 2026-11-26, "Approve 1-4", item 2, design log fe810a44: a hero with no spot at its approved scale stands at the largest scale that fits its own ground; placed at 3.45 ahead of the 0.62 camera). Asked by agent-3, 2026-11-26, World 2 re-fit round 2. Track 8 MonsterDen's LairTower (the white tentacle tower, the centre of the approved 0.62 view; at its approved scale 4.2 about 798 x 788 x 798 studs, in a band about 330 wide each side of the road) has no spot on its own ground that passes every game rule on the wide layout, so it is not placed. Options: a smaller scale that fits its band (renders first), or leave it out.
38. Answered (owner 2026-11-26, "Approve 1-4", item 2, design log fe810a44: the largest size that fits; placed at radius 210, about 400 studs ahead of the 0.9 camera, before the finish (at radius 500 beyond the finish no run camera could see it)). Asked by agent-3, 2026-11-26, World 2 re-fit round 2. Track 10 HellGate's Abyss (the black dome beyond the finish, sized "as big as the loop allows", 800 to 2,600 radius) was never in the game Draft: on the approved and the wide layout alike it meets another road at every allowed radius and the export drops it. Options: allow a smaller floor than 800 or a flatter dome that fits its own ground (renders first), or leave it out.
39. Withdrawn (2026-11-27, agent-2 Studio pictures): the plaza placement already turns its pieces back for the import (SkyLoop at yaw 180), so in game they face as drafted; nothing to decide. Was: the 14 spawn pieces went through the same Open Cloud GLB import that turns meshes 180 degrees about Y (SkyLoop measured by agent-2), so in game they face the other way from their Blender drafts. You approved them as seen in Studio, so they are unchanged (World 2 track props are now corrected in placement, WORLD2_SPEC "Blender first"). Keep the plaza as seen, or turn it to match the drafts?

## 2026-11-29 full-audit: items that need your rule (audit of main a1e72285)
- D-09: when a save is newer than this server's build (for example the two places published at different times), the player plays read-only and nothing tells them. Should they see a notice, and what should it say? (`PlayerData.luau:288-292`)
  Answered 2026-11-30: a notice shown for the whole read-only session (wording proposed), recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Read-only session".
- D-10: when the save store cannot be opened at all, the player is flagged DataFailed but keeps playing unsaved, while a failed load kicks. Should this case kick too? (`PlayerData.luau:187-191`)
  Answered 2026-11-30: kick like a failed load (`PlayerData.FAIL_KICK`), recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "No save store".
- S-05: Dodge and Osu presses in the boss event accept the client's own time stamp, so a script can dodge perfectly and late presses count. The spec accepts client timing today. Keep it, or judge timing on the server? (`BossEventService.luau:890, 938`)
  Answered 2026-11-30: judge Dodge presses and rhythm clicks on the server's arrival time with a latency allowance (proposed), recorded in docs/BOSS_EVENT_SPEC.md "Dodge bar" (Trust).
- S-09: DuelWins can be traded by forfeiting on purpose. Fixing it changes a DUEL_SPEC rule. Keep as is, or stop forfeits from counting? (`DuelService.luau`)
  Answered 2026-11-30: a forfeit before the release ends the duel with no win, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.49 (DUEL_SPEC is not in the repo).
- `docs/SAVE_SPEC.md` and `docs/LEADERBOARD_SPEC.md` are cited by the code but do not exist. Should I write them from the code as it is, for you to approve?
  Answered 2026-11-30: write them from the code for review (follow-up task), recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Missing specs".

## 2026-11-29 full-audit: rules contradictions, rules with no code, and behaviour with no rule
From docs/audit/2026-11-29/rules.md (each item has both sides quoted with file:line). For each: which side is right, or the rule to write.
- CORE-05: Gameplay and economy tables cite 24 spec files that are not in the repo
  Answered 2026-11-30: write the missing specs from the code for review; the citations stay (follow-up task), recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Missing specs".
- CORE-09: Design doc cites a cruise cap and a damping function that do not exist
  Answered 2026-11-30: the code is right: `MAX_CRUISE` is the only cap, no damping, no `MAX_CRUISE_TOTAL_MULTI`, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.5 and 4.8, docs/TEAM_AND_STAMINA_SPEC.md "Runner categories" and "Series and preset bonus", docs/CHARACTER_GACHA_SPEC.md catalog table.
- CORE-10: Design doc says the chain loops to Track 1 and also to the checkpoint
  Answered 2026-11-30: the run loops to the checkpoint track, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 3 (track chain row).
- ECON-01: Daily login streak stays on Day 7: an unbroken streak gets the guaranteed rarest unowned character every day from day 7 on
  Answered 2026-11-30: after Day 7 the streak starts again at Day 1, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.46 "Daily rewards".
- ECON-03: Every track win gives a free potion; no rule lists track wins as a potion source
  Answered 2026-11-30: keep the tier I potion per track win and write it as a rule, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.7 "Potion sources".
- ECON-05: Potions are sold for Money in the Market ($5,000 / $10,000 / $20,000); the design doc's source list does not include it
  Answered 2026-11-30: keep Market potions for Money at $5,000 / $10,000 / $20,000 (proposed), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.7 "Potion sources".
- ECON-06: A restricted player is prompted for luck potions through Gift; neither client nor server checks the policy there
  Answered 2026-11-30: refuse paid-luck gifts from or to a restricted player, recorded in docs/MONETIZATION_SPEC.md "Restricted players".
- ECON-09: RELIC_SPEC quotes `BagConfig.SELL_PRICE` Common as 5; BAG_AND_AUTOSELL_SPEC and the code say 2
  Answered 2026-11-30: RELIC_SPEC follows the code: Common 2 (still proposed), recorded in docs/RELIC_SPEC.md "Selling".
- ECON-10: Inventory branch: the design doc marks 50 per tier as proposed, the spec and the code mark it owner
  Answered 2026-11-30: 50 per tier is the owner's fixed value, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.41.
- ECON-13: Duels and weather ship with numbers that have no rule in this repo: the specs the code cites are absent
  Answered 2026-11-30: duel and weather numbers are the shipped values, to be written into DUEL_SPEC and WEATHER_EVENTS_SPEC from the code for review, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.49.
- ECON-14: TEAM_AND_STAMINA_SPEC says the Stamina pack has ProductId 0; the config has a live id
  Answered 2026-11-30: the live ProductId is right, recorded in docs/TEAM_AND_STAMINA_SPEC.md "Stamina potion".
- SIDE-03: Relic Common sell price: RELIC_SPEC says 5, code pays 2 (BAG spec says 2)
  Answered 2026-11-30: Common 2 as the code pays (still proposed), recorded in docs/RELIC_SPEC.md "Selling".
- SIDE-05: SIDEKICK_SPEC contradicts itself and section 6 on "exactly 100%"
  Answered 2026-11-30: section 6 wins: Details sums to exactly 100%, recorded in docs/SIDEKICK_SPEC.md (galaxy screen line).
- BOSS-04: Phase 2 adds 2:06 to the event timer in the spec and code; the design doc says 2 minutes
  Answered 2026-11-30: the code is right: the 6 s scream plus 2 fresh minutes, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.37 (event timing and Phase 2).
- BOSS-05: BOSS_EVENT_SPEC gives the Golden King's locked FOV as 60 in one place and 80 in another
  Answered 2026-11-30: 80 in the Golden King's arena, recorded in docs/BOSS_EVENT_SPEC.md "Run rules" (Camera).
- BOSS-06: Design doc says the popup gives 3 minutes to teleport; spec and code close the invite popup after 3 seconds
  Answered 2026-11-30: the invite shows 3 s and teleporting stays open 3 minutes, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.37 (first timing bullet).
- W2-01: Boss events in World 2: a carried World 1 team hits weaker and runs at x0.1, while the rule says boss events run "unchanged"
  Answered 2026-11-30: boss events ignore the x0.1 carry (full cruise for damage and laps), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.47 "Boss events in World 2".
- W2-02: An arrival that may not enter World 2 plays there unfrozen until the arrival check decides, and keeps what it earned
  Answered 2026-11-30: an undecided arrival is frozen and earns nothing, recorded in docs/WORLD2_SPEC.md "Travel" (Undecided arrival).
- W2-05: WORLD2_CAST.md still says the cast is drafts with no game code and every name, rarity and id proposed; the design doc and the code have it in game with names and ids final
  Answered 2026-11-30: the cast is in game with final names and ids, recorded in docs/WORLD2_CAST.md header.
- W2-06: "A per-world cruise table" (design doc) has no code: one rarity table serves both worlds, with a x0.1 carry factor
  Answered 2026-11-30: one rarity table plus the per-world carry factor, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.47 "Speed".
- W2-07: Design doc 4.47 calls the Eternal cruise 780 both "proposed" and owner-approved; the code comments say "proposed" for all four Eternal numbers
  Answered 2026-11-30: the Eternal numbers are fixed (owner-approved 2026-11-24); code comments to be corrected, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.47 "Speed" and "Cast in game".

## 2026-11-29 full-audit: code differs from a fixed rule (kind a)
The rule is fixed, but the code may carry a later decision of yours that never reached the doc. A red test asserting the doc is written for each; no code changes until you say the doc or the code is right. (CORE-01, mid-run Equip, is fixed as exploit S-02.)
- CORE-02: Night Race makes the Track 10 enemy faster than the cruise cap
  Answered 2026-11-30: the cap holds: after weather an enemy is capped at `MAX_CRUISE - 1` (799, proposed), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.49 "Night Race cap".
- CORE-11: Save version and field list in section 7 differ from the save code
  Answered 2026-11-30: the save code is right (VERSION 19, `Cars`, no `Speed`), recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Save".
- ECON-02: Night Race multiplies NPC speed by 1.25: the Track 10 enemy runs at 974 studs/s, above MAX_CRUISE (800)
  Answered 2026-11-30: same as CORE-02: capped at `MAX_CRUISE - 1` (799, proposed), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.49 "Night Race cap".
- ECON-04: Potion numbers: design doc x1.5 for 15 minutes (Stamina) and x1.25 (Speed); code has 3 tiers x1.25 / x1.5 / x2 lasting 60 s
  Answered 2026-11-30: the code is right: tiers x1.25 / x1.5 / x2 for 60 s (placeholders), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.7 "Potion tiers" and 4.13, docs/TEAM_AND_STAMINA_SPEC.md "Stamina potion".
- SIDE-01: The rotation's Mythic never rotates: 4 listed Mythics (2 per world) can never be summoned
  Answered 2026-11-30: the code is right: the featured Mythic fills every slot, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.36 "Summon pool rotation" and docs/SIDEKICK_SPEC.md "Rotation".
- BOSS-03: A death (or avatar reset) takes the player out of the event; the design doc allows only the leave option
  Answered 2026-11-30: the code is right: a death or reset counts as the leave option, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.37 (leave bullet) and docs/BOSS_EVENT_SPEC.md "Flow".

## 2026-11-29 full-audit: security items that need your rule
- S-03: during a boss event a player can move their best Sidekick and Relic onto each team slot just before that slot hits (test: slot 2's hit goes from 6.25 to 36.66). No rule covers gear changes mid-event. Lock gear for the event, or allow it?
  Answered 2026-11-30: lock Sidekick and Relic equips once the event team locks, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.37 "Gear in an event".
- S-10: a player who leaves before teleporting closes takes 7,500 off both the boss's HP and the damage total, but the damage they did stays (BOSS_EVENT_SPEC, proposed). Keep it, or give back their own damage instead?
  Answered 2026-11-30: a leaver before 3:00 takes back their own damage, recorded in docs/BOSS_EVENT_SPEC.md "Flow" (1:00-3:00 row).
- S-14: a paid gift receipt that arrives late cannot be matched to its prompt (a receipt carries only ProductId and PurchaseId). Pick a design: one pending gift per buyer at a time, or refund-by-grant to the buyer?
  Answered 2026-11-30: one unresolved gift per product per buyer (the 2026-11-29 D-05 design), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.13 (`/newplayer` gift line).

## 2026-11-29 full-audit: UI items that need your rule
- Day 7 (also ECON-01): the design doc says "Daily rewards: 7 days; claimed days get a seal; today glows vermilion" and says nothing about after Day 7. Today an unbroken streak pays Day 7 (World 2: rarest unowned character up to Legendary) every day from then on. Should the streak loop back to Day 1 after Day 7, stay on Day 7, or something else?
  Answered 2026-11-30: loop back to Day 1 after Day 7, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.46 "Daily rewards".
- U05: closing the duel track picker sends no cancel, so the other player sees "PLAYER IS BUSY" for 15 s and later a stray toast. The existing test expects closing to send nothing. Should closing the picker cancel the duel?
  Answered 2026-11-30: closing the picker cancels the request, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.49.
- U15: the Backpack copies badge — should it count total owned or spares only?
  Answered 2026-11-30: total owned (spares + 1), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.22.
- U23: no rule on how roll odds are written (for example "1 in 50,000" or "0.002%"). Which format?
  Answered 2026-11-30: a percentage through one shared formatter at Details' precision, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 6 "Odds format".

## 2026-11-29 full-audit: World 2 ids that keep words of the real names (CORE-04)
34 World 2 ids start with or contain a word of the real source name (character ids `kaiju_*`, `punch_*`, `solo_*`, `saw_*`, `dan_granny`; series ids `kaiju`, `punch`, `solo`, `saw`). Design doc section 5 keeps real names out of ids, and renaming a saved id is forbidden without you. Keep them, or rename them with a save migration?
  Answered 2026-11-30: keep the ids, no rename and no migration, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 5 "World 2 ids kept".

## 2026-11-29 full-audit: duel busy state (S-08)
While player A picks a track for a duel against B, B shows as "Busy" to everyone else, so repeated requests can keep B busy, or spam invites. Existing duel tests expect "busy for both players" while picking, and docs/DUEL_SPEC.md (cited by the code) is not in the repo. Should a player being picked against stay free for other invites until the duel is sent, or stay busy as today?
  Answered 2026-11-30: B stays free until the invite is sent, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.49.

## 2026-11-29 full-audit: from the rules audit of the security fixes
- Admin equips mid-run: TEAM_AND_STAMINA_SPEC.md:211-213 says the single equip "(Index, roll toast, /kami)" is "Disabled during a run", while design doc 4.13 (line 188-190) gives /kami no run limit, and `/equip` is in no doc. The fix refuses the player's Equip mid-run and leaves /kami and /equip working mid-run, as before. Should the admin commands also be refused mid-run?
  Answered 2026-11-30: `/kami` and `/equip` keep working mid-run (admin test tools); only the player's own equip is refused, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.13 and docs/TEAM_AND_STAMINA_SPEC.md "Team editor".
- Gift spec: the only gift rules are design doc lines 193 and 341 ("a paid gift is not lost or paid twice"). The fix adds a `Released` flag in the GiftRoutes_v1 store (a closed, unpaid prompt lets the buyer start a new gift and a late receipt still routes). Should a gift spec be written (pending, Released, the 600 s timeout, receipts) for you to approve? (Joins the missing-spec question above.)
  Answered 2026-11-30: write `docs/GIFT_SPEC.md` from the code for review (follow-up task), recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Missing specs".

## 2026-11-29 full-audit: performance budgets to approve (all proposed; tests in orch/full-audit/fa-perf)
Today's value in brackets. Approve, change or drop each:
- Route lookup scaling ratio ≤ 3 and a partial lookup ≤ 2 ms for 200 calls [4.63; 11.3 ms]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- Late track build yields at least once per 200 props, no stall over 0.1 s [0 yields; 3-22 s stretches offline]. Design doc 4.25 says late tracks build "one per frame": does that mean a whole track in one frame, or one track at a time with yields inside?
  Answered 2026-11-30: approved budget; "one per frame" means one track at a time with yields inside, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.25 and section 7 "Performance budgets".
- Terrain: no chunks past the skirt [225 World 1, 36 World 2]; no step over 0.05 s; whole build ≤ 45 s (BIOME_ENVIRONMENT_SPEC:145)
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets" and docs/BIOME_ENVIRONMENT_SPEC.md 3 "Budget".
- No one-part Model wrappers [up to 4,169 per track]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- CanTouch only on WinPads [479-4,463 per track]; no shadows from flat road slabs [112-1,405]; ≤ 3,500 shadow casters within 1,024 studs [4,980 World 1]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- Lights ≤ 24 within 256 studs, ≤ 128 within 1,024 [73 / 482 World 1]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- World 2 edge haze ≤ 3 layers under REDUCED EFFECTS [9]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- Streaming hook cost ≤ 1.5x plus 1 ms; a far runner posed ≤ 2 times [every frame today]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- Race route ≤ 1 + n/256 instances per client [8,549]
  Answered 2026-11-30: approved budget, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".
- Runner particles ≤ 400 (WORLD2_SPEC:519) [585]; idle duel tick ≤ 16 KB [~935 KB]; theme payload ≤ 64 KB [961 / 185 KB]
  Answered 2026-11-30: approved budgets, recorded in docs/GAME_DESIGN_REQUIREMENTS.md section 7 "Performance budgets".

## 2026-11-29 full-audit: from the test-suite work
- The Money stat point (+10% Money per point, pinned as 1.2 at 2 points in the new test) is in no doc. Write the rule, or tell me the right value?
  Answered 2026-11-30: write the rule at the shipped +10% per point (placeholder), recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.14 "Money stat point".
- Relic Common sell price: RELIC_SPEC.md:60 says 5, the code pays 2 (the 2026-11-20 change to 2 was for characters). Same as SIDE-03 / ECON-09 above; the new literal test `sell_price_literal_Common` stays red until you rule.
  Answered 2026-11-30: Common 2 as the code pays (still proposed), recorded in docs/RELIC_SPEC.md "Selling".
- Paid boss spawn refusal text: BOSS_EVENT_SPEC.md:203 only says a restricted player sees "an error"; the new UI test pins today's sentence "Paid spawns are not available on your account". Keep that exact wording as the rule?
  Answered 2026-11-30: keep "Paid spawns are not available on your account" as the exact wording, recorded in docs/BOSS_EVENT_SPEC.md "Paid spawn".

## 2026-11-29 full-audit: new save bookkeeping field (blocks landing the saved-data fixes, orch/full-audit/fa-data 676613cb)
The fix for stale-server overwrites (D-03) adds a top-level saved field `SessionSeq` and a `Lock.Seq` key; save VERSION stays 19. It is additive: old saves read it as 0, old-build servers keep it. Design doc section 7 (line 1067) is the only list of save fields and is stale (it says VERSION 1 and does not list `Lock`). Bumping VERSION would make old-build servers go read-only during a rollout. Which do you want: (a) record `SessionSeq` / `Lock.Seq` in section 7 with no VERSION bump, (b) the same with a VERSION bump, or (c) rule that lock bookkeeping is not a "saved field"? I recommend (a). Section 7 also needs refreshing to today's VERSION and fields either way.
  Answered 2026-11-29: option (a), recorded in design doc section 7.

## 2026-11-29 full-audit: gift routing fix needs your pick (orch/full-audit/fa-gift fe05fe8c; ties to S-14 above)
A Roblox receipt names only the product, so to make a late receipt reach the right person (D-05) the fix keeps unresolved gifts in an `Open` list and refuses a NEW gift of the same product to a DIFFERENT recipient with the existing message "Finish your pending gift first". Same product to the same recipient still works. Downside: if the old prompt is lost and never reports closing, that buyer cannot gift that product to someone else until the entry expires (RECEIPT_DAYS, 90 days). Accept this ("one unresolved gift per product per buyer"), shorten the expiry, or choose another design? Branch held until you rule.
  Answered 2026-11-29: accept, recorded in design doc line 193.

## 2026-11-29 blender-redo: the approval page's decisions (https://claude.ai/artifact/CaPY2cgKpvXSxBTGN5P5ss)
Owner's line 2026-11-29: "portals: tidal3, gyro, gyre3 / closed gyre2; arena A3; spawn L5; budgets yes", plus four follow-ups. Recorded in design doc 4.37, 4.43, 4.48 and the change log; specs BOSS_EVENT_SPEC, WORLD_REDESIGN_SPEC 4.3, PORTAL_MOTION_SPEC.
1. Portals: pick per portal.
   Answered 2026-11-29: World Portal `tidal3`, Race Start `gyro`, Boss Gate `gyre3` (open and change).
2. Portals: Boss Gate closed look (A gyre3 shudder, B gyre2 bare, C gyre floating thorns).
   Answered 2026-11-29: B, `gyre2` bare ("closed gyre2").
3. Portals: plaza effect budget, per landmark or whole plaza.
   Answered 2026-11-29 ("budgets yes"): whole plaza, at most 81 moving pieces and 16 emitters. Still open: the per-landmark 40 / 14 / 400, 30 Hz and 300-stud numbers stay proposed.
4. Portals: Reduced Motion, slow drift or fully still.
   Answered 2026-11-29: "Slow drift", at most about 2 studs/s, no pulses, flashes or embers.
5. Portals: Race Start ring, ready/go beat tied to nothing or to the local player's run start.
   Answered 2026-11-29 in part: `gyro` replaces the scanning ring. Still open: what the beat is tied to.
6. Portals: swinging gate doors (open mesh re-uploaded in parts) or today's instant swap.
   Answered 2026-11-29: "Swinging doors".
7. Portals: dark thorns weak at 150 studs, accept or brighten.
   Not answered.
8. Arena: A3 or B3.
   Answered 2026-11-29: A3.
9. Arena: mesh budget in place of the 1,250-part cap.
   Answered 2026-11-29 ("budgets yes"): 160,000 mesh triangles and 300 placed pieces. The test-writing agent changes `KING_ARENA_PARTS_MAX`.
10. Arena: lighting rule for B3.
    Answered 2026-11-29: not needed (A3 picked).
11. Arena: new pieces (crowd cards, eight towers, royal box).
    Answered 2026-11-29: accepted with A3, with the crest and canopy and the low-contrast lane inlays.
12. Arena: does the halo follow the Effects toggle and Reduced Motion.
    Answered 2026-11-29: "follow the toggle": REDUCED EFFECTS turns off the halo and the portal emitters; the moving pieces stay. Still open: the halo's fade timing and trigger.
13. Arena: lane inlays against strike marks (untested).
    Answered 2026-11-29 in part: the inlays are approved with A3. The contrast check against the strike marks has not been run.
14. Spawn: layout.
    Answered 2026-11-29: L5 Balcony Prow.
15. Spawn: may the World Portal move.
    Answered 2026-11-29: yes, by L5, to (-40, 110).
16. Spawn: may the terrace change shape.
    Answered 2026-11-29: yes, by L5 (the deck).
17. Spawn: how many slots, and the sealed lotus bud for an empty one.
    Answered 2026-11-29: L5's four slots, all built as sealed lotus buds.
18. Spawn: does the Saitamo pedestal come back.
    Answered 2026-11-29: "stays hidden" (`PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE = false`).
19. Spawn: turn the Boss Gate about 5 degrees to L3's spot.
    Not answered; the Boss Gate stays at S4.

## 2026-11-30 blender-redo: Elf Mage arena lights under REDUCED EFFECTS
You ruled "arena glow follows REDUCED EFFECTS". The draft calls glow the unlit glow pieces and baked light pools. Her arena also has 9 real lights (8 torches and a pool spot). Built for now with the narrower reading: glow pieces and pools turn off, the real lights stay on (they still dim with her strike). Should REDUCED EFFECTS also switch the real lights off?
  Answered 2026-11-30: yes, with REDUCED EFFECTS on her 9 real lights are off too, recorded in docs/GAME_DESIGN_REQUIREMENTS.md change log 2026-11-30 and 4.37 "Her colosseum, C".

## 2026-11-30: Exact big Money and Gems design (needs owner approval before any save change)
Design: `docs/BIG_MONEY_DESIGN.md` on branch `orch/full-audit/fa-bigmoney` (0d39cb1b). Exact base-10^7 values in memory, saved as extra text fields `MoneyExact` / `GemsExact` next to the old numbers (additive, no version bump). Prototype is behind `BigMoney.LIVE = false`; offline bigmoney 25/0, bigmoney_service 45/0, LIVE forced on 126/0. Question: approve the format so the flag can be turned on and checked in Studio?
  Answered 2026-11-30 (owner): the format is approved and `BigMoney.LIVE` is on, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.41 "Huge balances", section 7 and the change log.

## 2026-11-30 Mage arena C: banner and motif images (rules-auditor, needs owner)
- `Image_motif` and `Image_banner` (uploaded and Approved, ids in `tools/blender/arena/mage_c_assets.json`, not signed) draw the
  pale onion-head ornament round an eye that `docs/char_evidence/boss_mage.md` "Room look" takes from the owner's references of
  the show's fight room (episodes 24-26; 1085d787 redrew it closer). Design doc 5 bans show symbols in world art; 4.37 approves
  "an inlaid motif" and "a violet tapestry of the motif". No rule says whether a show's background ornament is a show symbol.
  No logo, kanji or text in either. Until the owner rules they stay `Asset = 0` (untextured fallback). Options: (a) sign them
  as they are; (b) redraw the ornament further from the reference, re-upload both.
  Answered, owner 2026-11-30: "Use them as they are" (a). Both signed `2026-11-30 owner`, ids in the table, no re-upload;
  recorded in design doc 4.37 (her colosseum C).

## 2026-11-30 full-audit: exact big Money, what a sale reports (orch/full-audit/fa-bigmoney)
- Proposed by the lead (design doc 4.41, BIG_MONEY_DESIGN "Where it stands"): every payout reports and counts what was
  actually paid, not its price. At the 1e30 cap an auto-sold roll's `SoldFor` is $0 (or the room left), a Relic sale
  returns what was paid, and MONEY EARNED adds only what was paid; with exact Money off, past 2^53 MONEY EARNED adds the
  rounded rise. Below the cap nothing changes. Built and tested on the branch; please approve or reject.
- Answered 2026-11-30 (owner): "Count only what's paid". Roll results, MONEY EARNED and the Backpack sale dialog and
  mass-sell bar show the real payout, $0 at the cap. Recorded in design doc 4.41.

## 2026-11-30 fa-bigmoney: sale preview in the rollback mode (nothing blocked)
With exact Money on (the shipped setting), the Backpack sale preview is exact. Only with exact Money switched off (rollback), past 2^53 below the cap, the preview shows the list price while the sale pays the nearest storable amount. Recorded as a proposed exception in BAG_AND_AUTOSELL_SPEC. Should the rollback mode also preview the rounded payout? (Recommended: no; it is a fallback mode only.)

## 2026-11-30 full-audit: boss rejoin before 3:00, and a sale $1 under the cap (rules-auditor, needs owner)
1. Boss rejoin (BOSS_EVENT_SPEC 1:00-3:00 row; rules audit BOSS-01 found no rejoin rule). The spec says "a joiner adds
   7,500 to both max and current HP". fa-rules' BOSS-01 fix (already on this branch before the merge) closes a heal
   exploit: a rejoin gives back only what the same player's leave took. With S-10 (a leave gives back the leaver's own
   damage) merged from fa-duelboss (987ebfb4), the branch now does: a rejoin adds 7,500 to max HP and undoes exactly the
   current-HP change of that player's leave (which lowers HP if the leave raised it), never below 1 and never a defeat;
   the rejoiner's earlier boss damage still counts as their own in a later leave's S-10 sum, but their reward damage
   (the 5% share) restarts at 0. Pinned by BossEventTests `leave_rejoin_combined`. Recommended: (a) approve as built
   and write it into the 1:00-3:00 row. Other options: (b) a rejoin is a plain join (+7,500 to both; the heal exploit
   reopens); (c) as (a), and the rejoiner's earlier damage also counts toward their reward share.
2. A sale with exact Money on, $1 under the cap (design doc 4.41 "Huge balances"). "With exact Money on, every sale below
   the cap pays exactly" and "at the cap ... pays whatever fits" disagree for a balance less than one price under the
   cap. The code (fa-bigmoney) pays what fits ($1 for a $2 Common) and stops at the cap; RulesAuditTests `bag_sale_huge`
   pins that. Recommended: (a) a sale that would cross the cap pays what fits, as built (the cap never breaks).

## 2026-11-30 fa-specs: questions found while writing specs from code
Found while writing the 25 specs from the code (CORE-05, 1b9e80da). Code gaps against rulings already made are not
listed here; those fixes are landing on other branches. Each item names its spec and the code it is about.
- Admin mid-run equip (ADMIN_COMMANDS_SPEC; `src/server/GachaService.luau:613-624`): mid-run `/kami` and `/equip` set only `EquippedCharacter` and never write `Team` slot 1, but TEAM_AND_STAMINA_SPEC "Team editor" says they "also equip on slot 1". Must they write slot 1? Recommended: yes, write slot 1, and keep the run's cruise snapshot as it is.
- Enemy corner slowing (NPC_RACER_SPEC; `src/shared/NpcRacer.luau:16-18`, `:50-53`): enemies slow in tight curves, but NPC_RIVAL_SPEC says they "run the whole track at their speed". Keep the corner limit? Recommended: keep it and fix the NPC_RIVAL_SPEC wording (the race result uses the enemy's known time either way).
- Loss order (NPC_RACER_SPEC; `src/server/RaceService.luau:532-540`, `src/client/NpcRacerView.client.luau:399-414`): the code resets at once and shows the loser screen as an overlay afterwards; NPC_RIVAL_SPEC says the loss "plays out to the finish" first. Recommended: the code order, and fix the NPC_RIVAL_SPEC wording.
- Unused test option (NPC_RACER_SPEC; `src/server/RaceService.luau:170`): `options.LoseScreenSeconds` is never read. Recommended: remove it.
- Best Roll pedestal source (LEADERBOARD_SPEC; `src/server/LeaderboardService.luau:89-97`, `:202-206`): DD 4.16 says "the server's best roll". The pedestal shows the rarest character any player ever owned in any server, including characters granted without a roll. Which reading?
- Pedestal store write (LEADERBOARD_SPEC; `src/server/Main.server.luau:385`, `src/server/LeaderboardService.luau:264-293`): DD 4.16 says "Board data stores are left untouched", but `LB_RarestCar_v1` is still written to feed the pedestal. Recommended: allow writing the one store the pedestal needs.
- Market pill letter (HUD_LAYOUT_SPEC; `src/client/HudChrome.client.luau:257`): DD 4.40 says "Its key letter M stays". The M key works, but no letter is drawn on the pill, as on Daily. Should the pill show the M?
- Counters going down (HUD_LAYOUT_SPEC; `src/shared/HudFormat.luau:116-118`): DD 4.20 says counters "count up / down over ~0.3 s". The code counts up but snaps down. Recommended: count down too, as the DD says.
- Dim on every panel (HUD_LAYOUT_SPEC; `src/client/HudChrome.client.luau:598`, `src/client/ItemMenu.luau:85-88`): DD 4.42 says "every panel and popup without exception". The dim is off on the full-screen Summon page, and ItemMenu uses its own 45% scrim. Recommended: exempt the full-screen Summon page, and move ItemMenu to `PanelDim`.
- Tablet HUD shrink (HUD_LAYOUT_SPEC; `src/client/HudChrome.client.luau:512-518`): DD 4.27 says "Phone and tablet HUDs shrink", but the code shrinks only at viewport height 500 or less. Is that the rule?
- Quest detail card on phones (QUESTS_SPEC; `src/client/BoostDailyUi.client.luau:348`): the card is hidden on phones, against DD 4.42 "Same footprint and proportions as the Index". Allowed?
- Unknown ids in equipped lists (SAVE_SPEC; `src/server/GachaService.luau:1014`, `src/shared/MarketConfig.luau:135-136`): `Team` and `SlotItems` drop ids this build does not know, so a rollback unequips them (ownership stays). Does DD 7 "Unknown ids are kept" cover equipped lists? Recommended: yes, keep them in the save and skip them only at use.
- `OfflineAt` (SAVE_SPEC, OFFLINE_DOUBLE_SPEC; `src/server/PlayerData.luau:588`): written on every save and read nowhere, since the offline double is retired. DD 7 lists it. Recommended: keep it (harmless) until a save cleanup.
- Released gift (GIFT_SPEC; `src/server/GiftService.luau:175`, `:186`, `:267-283`): a `Released` pending gift is replaced without joining `Open`, so a late receipt could reach a new gift's recipient. This goes against DD 4.13 "A receipt always reaches the recipient chosen". Recommended: a `Released` gift joins `Open`, like a timed-out one.
- MONETIZATION_SPEC header (SHOP_PURCHASES_SPEC, GAMEPASS_SHOP_SPEC; `docs/MONETIZATION_SPEC.md:4`): it still says it "Replaces `GAMEPASS_SHOP_SPEC` and `SHOP_PURCHASES_SPEC`". Recommended: change it to name them as child specs, with MONETIZATION_SPEC winning on overlap.
- Pack sizes (SHOP_PURCHASES_SPEC; `src/server/ServerTest/ShopPurchaseTests.luau:18-23`): pack 5 and bundle 10 have no ruling, but the test calls them "fixed". The Stamina pack is not pinned. Fixed or proposed?
- Offline double leftovers (OFFLINE_DOUBLE_SPEC; `src/shared/MonetizationConfig.luau:141-143`, `src/server/ShopService.luau:171-175`): the comment says to create a 19 R$ product; if an id were set, the Robux would be taken and nothing granted. Recommended: change the comment to "retired, do not put on sale" (or remove the entry).
- `PaidRandomRestricted` owner (GAMEPASS_SHOP_SPEC; `src/server/ShopService.luau:277-288`, `:394-398`, `src/server/PassService.luau:72-107`): both ShopService and PassService write it, and a failed read in ShopService keeps the player restricted until rejoin. MONETIZATION_SPEC names only PassService. Recommended: PassService alone writes it, with its retry.
- Upgrade branches not in the DD (UPGRADE_TREE_SPEC; `src/shared/UpgradeConfig.luau:2`, `:10`): Luck, Roll Speed, Turbo, Walkspeed, `BASE_PRICE` 150, the weights and the tier gate have owner dates only in code comments. Recommended: record them in the DD as they ship.
- Change log "waiting on the owner" (UPGRADE_TREE_SPEC, REBIRTH_SPEC; DD change log line 1346): it lists the "Speed III BestTrack 2 gate", "early tier prices" and the "rebirth luck table" as waiting, while DD 4.14 calls the luck table "unchanged". Recommended: keep the shipped values and close those entries.
- Roll Speed III-V (UPGRADE_TREE_SPEC; `src/shared/UpgradeTree.luau:166`): they cost Money but do nothing, because the 2 s floor (DD 4.39) is reached after tier II. Meant? Recommended: re-spread the tiers so each one counts, or remove III-V.
- Rebirth refusals (REBIRTH_SPEC; `src/server/RebirthService.luau:64-69`): refusing a rebirth while Auto is on or after a failed load has no DD rule. Recommended: write both as rules (shipped).
- `POINTS_PER_REBIRTH` marker (REBIRTH_SPEC; `src/shared/RebirthConfig.luau:19`): the code calls it a placeholder; DD 4.14 fixes "+1 stat point". Recommended: fix the comment.
- Checkpoint bonus on the exhaustion share (CHECKPOINT_SPEC; `src/server/RaceService.luau:678`): the bonus also multiplies the exhaustion payout, and no DD rule covers it (WORLD2_SPEC:224 assumes it). Recommended: write it as a rule (shipped).
- CanTouch scope (RENDERING_SPEC; `src/server/RunnerService.luau:610-622`, `src/server/WorldTravel.luau:411-420`): spawn pads and world gates need touch but are not WinPads. Recommended: the DD 7 "CanTouch only on WinPads" rule covers track parts only.
- Dressing lights in the budget (BIOME_DRESSING_SPEC; `src/shared/BiomeDressing.luau:249-255`, `:591-597`, `:743`): landmark glows, gate lights and up to 48 lamps per World 2 track are not counted against the 24 / 256 budget. Recommended: count them, under the same budget.
- Baked-mesh path (BIOME_DRESSING_SPEC; `src/client/BiomeMeshes.client.luau`, `src/shared/BiomeMeshCodec.luau`): it is unused but still sent to every client (T-21). Keep it or remove it?
- Two turbo counters (SPAWN_AND_ROLLS_SPEC; `src/shared/GachaConfig.luau:104-111`, `src/server/UpgradeService.luau:156-170`): `IsTurbo` counts by `Rolls`, while live rolls use `TurboCount`. Recommended: `TurboCount` is the rule; make `IsTurbo` use it.
- Panel art and gifting scope (PANEL_ART_GIFTING_SPEC; `src/server/ServerTest/RunnerEffectTests.luau:2-4`): the name covers only runner auras and trails. Market art lives in DD 4.46 and gifting in GIFT_SPEC. Confirm, or rename the citation?
- "???" on undiscovered cards (CAR_EXPANSION_SPEC; `src/client/RollToast/Ui/RacerComponents.luau:346`): an undiscovered Index card shows "???" as its name, which DD 4.22 does not list. Recommended: allow it (it reveals nothing).
- Speed probe method (WORLDS_SPEC; `src/server/ServerTest/SpeedProbeTests.luau:2-5`): "minus 10 %, kept within 700 .. 800" is only in code comments. Write it into DD 4.13, or keep it a dev note?
- Stale comments (several specs): `src/server/GachaService.luau:376-377` "x5" (DD x30); `src/shared/NpcConfig.luau:15`; `src/server/ServerTest/RaceProgressTests.luau:2-3` ("private", VERSION 11); `src/shared/Characters/ds_water.luau:3`, `jk_night.luau:3`, `sea_gold.luau:3` and `docs/CHARACTER_GACHA_SPEC.md:24` ("rolled only while" the weather runs; DD says not rollable); `src/shared/UpgradeConfig.luau:109`; `src/client/UiTest/UiSpec.luau:70` (0.92); `src/shared/VfxArea.luau:21`; `src/client/VfxShowcase.client.luau:14`; the `src/server/RunnerService.luau:5-8` Auto Race header; `ShopPurchaseTests.luau:644` `shop_save_version_10`. Recommended: fix the wording in one cleanup commit (no behaviour change).

## 2026-11-30 fa-docs2: join camera and the first-join Reveal
- Which goes first on a first join (GAME_DESIGN_REQUIREMENTS 4.12 "Join camera" vs 4.24 "Reveal"; `docs/CAMERA_SPEC.md:15`): 4.12 says "on joining either world the camera starts behind the player facing Race Start", and 4.24 says "on a player's first join, a skippable camera sweep of about 5 s ... down to the spawn". Neither says which goes first. The code skips the join camera while the Reveal plays, and the Reveal ends at the same view (`src/client/JoinCamera.client.luau:7-8`, `:55`). Recommended: write the Reveal-first order ("on a first join the Reveal (4.24) plays first") into 4.12 and CAMERA_SPEC.

## 2026-11-30 fa-econ2: character odds precision
- Two precisions in one formatter (DD 6 "Odds format", U23; `docs/HUD_LAYOUT_SPEC.md` Open; `src/shared/OddsFormat.luau:69-78`, `src/client/RollOptions.luau:288`): the character roll Details now writes odds through `OddsFormat.Significant` (3 significant digits however small, today's text), while Sidekick surfaces use `OddsFormat.Text` (4 decimals). Sidekick precision on characters would show rare characters (odds down to ~1e-19 %) as "0.00%". Does one module with two precisions meet "one shared formatter at Details' precision"? Recommended: yes, each list keeps its own Details' precision, and every surface that lists the same outcome uses the same function.
- Character list sum (same files; `src/shared/GachaConfig.luau:103-121`): `OddsPercents` gives row 1 the remainder so the numbers sum to 100, but the shown text rounds row 1 again to 3 significant digits, so the shown list may not add up to exactly 100% (DD 6 "a list is rounded so it sums to exactly 100%"). Not checked by a run. Recommended: show row 1's remainder at the precision of the smallest row, or round the list by largest remainder at its own precision.

## 2026-11-30 hub layout H1: readings taken under the owner's pre-approval (design doc 4.43 "Hub layout H1")
Superseded 2026-11-30 by the owner's Sakura Dojo Hub (design doc 4.43 "Sakura Dojo Hub"): the layout below is replaced,
so these readings are closed; the readings that still matter are answered there.
Taken as recommended so the work could go on while the owner slept; each can be changed.
- "The outline of the spawn location (which is just a square)": read as the paved plaza floor's outline (the visible square the player spawns on), inset 5 studs and round the Great Sakura's tree pit. The SpawnLocation itself is a 12-stud square hidden under the round spawn disc, too small for a loop. On the west side the strip runs about 6 studs from Track 1's road and passes under the Race Start torii. Recommended: keep the floor outline.
- The pedestal row on the deck's right now stands between the spawn and the World Portal, and its buds hide about a fifth of the portal's lower-left from the join camera. L5 said "the left side stays open to the gates". Recommended: keep the row where the owner fixed it (2026-11-29). Alternative: mirror the bastions to the left.
- "Group makret, shop, index, etc": Best Roll and the Sensei stay where they are (the Sensei is the checkpoint NPC by Race Start). Recommended: keep. Alternative: move Best Roll into the cluster.
- The cluster is behind the spawn (Market anchor, unchanged), so no stall is in the join view. Recommended: keep (paths stay clear and the right side has no room left).
- Design doc 4.24 drafts plaza changes in Blender for the owner first. This change only moves and removes approved, uploaded pieces and adds a flat strip, so the owner's message is taken as the approval; the lead's Studio screenshots stand in for the draft. Recommended: accept.
- (Added after the lead's Studio check, 2026-11-30.) World 2: the Boss Gate guide Gojio's name tag is cut off at the left edge of the join view. Turning the join camera 8 degrees left loses part of the World Portal (93/121), and mirroring the guide's offset puts the tag on the TEAM header. Options: (a) leave it (recommended: the guide is found by walking up to the gate); (b) hide the tag at the join (MaxDistance 90); (c) move the guide. The Boss Gate does not move.
- (Same check.) The World Portal moved again to (-70.51, 2.70) and its slab ring from radius 22.5 to 20.3 so its shards stay over the floor with a player near: there is no spot on the right that keeps the full slab ring inside the floor and the portal whole in the join view. Recommended: keep. Alternative: shorten the deck's bastion row, which would let the portal sit further east.

## 2026-12-01 Sakura Dojo Hub: World Portal clearance to the red carpet (design doc 4.43 "Sakura Dojo Hub", WORLD_REDESIGN_SPEC 4.5)
Superseded 2026-12-02 by the owner's remodel draft 3 (design doc 4.43 "Sakura Dojo Hub" item 12): the World Portal moves
ahead-left beside the Boss Gate, far from the red carpet, so this question is moot.
- The World Portal stands 3.45 studs from the red carpet (was a proposed 5 from the path in hub layout H1, WORLD_REDESIGN_SPEC 4.4). Option A keeps it clear of roads by 3.5 and whole in the join view. Recommended: accept.

## 2026-12-02 Sakura Dojo Hub remodel draft 3 (Blender drafts only, design doc 4.24; nothing in game changes)
Owner, verbatim: "populate the terrain with roads and pavement, it looks too barren and flat. Move the world gate towrads the
gate altar area (but away from it), draft this for me. Spawn altar should ghave gates around it and lobby terrain all over
should just in general be more aesthetic and detailed. Show me a full blender remodel". Answers the same day: World Portal
"Draft both, I'll pick"; roads "Stone paths between pieces".
- World Portal spot: candidate A beside the Boss Gate (ahead-left) or B beside the Summon altar court (behind-right). Either one
  changes design doc 4.43 "Hub layout H1" ("the world gate on the right"); the pick is recorded there with its date.
- Gates round the Summon altar court, stone paths and richer terrain: approve the draft 3 renders before any modelling for Studio.
- Answered 2026-12-02 (owner, review page https://claude.ai/artifact/7aXB7MLAtkv9Dx4dGUBk2j), verbatim: "go with A, approved all,
  just make sure there is a road path to World Gate as well". Candidate A (ahead-left beside the Boss Gate, out of the join view)
  with its own paved road from the spawn plaza; paths, gardens and altar gates approved as drawn. Recorded in design doc 4.43
  "Sakura Dojo Hub" item 12 and WORLD_REDESIGN_SPEC 4.5 "Remodel draft 3".

## 2026-12-02 altar gate wall vs runner lane (design doc 4.43 "Sakura Dojo Hub" items 10 and 12, WORLD_REDESIGN_SPEC 4.5 "Remodel draft 3")
The runner lane (item 10, round the whole lobby) crosses the new gate ring behind the Summon altar court. The approved draft
drew the wall with 9-wide gaps at court bearings 130 and 230, which the lane's strip does not fit through. Lead's fix
(2026-12-02, **proposed**, built): the wall, coping, neon line and red rail are open wherever the lane's centre comes within
3.5 studs of the wall's centreline, at bearings 124.7-149.5 and 199.8-250.0 (they take in the 130 and 230 gaps; the gaps at
55 and 305 stay); each opening ends with a lantern pier; the 090 and 270 ring trees moved off the lane to court-local
(67.9, -15.0) and (-65.3, -15.1); the wall drops to 1,790 triangles (10,445 per world placed). Facts:
`assets/hub_pieces/altar_gates/notes.md` "Runner lane openings".
- (A, recommended) Keep the lane openings as built.
- (B) Keep the drawn 9-wide gaps; the lane detours inside the wall (over the court walk).
- (C) The lane detours outside the ring.

**Answered 2026-12-02** (owner, verbatim: "keep the lane openings, finish end to end"): A. Recorded in the design doc 4.43 "Sakura Dojo Hub" item 12 and its change log, and WORLD_REDESIGN_SPEC 4.5 "Runner lane openings". No build change: the openings are already built.

## 2026-12-02 Boss Gate look below rebirth 2 (Studio run 3; design doc 4.43 item 9)
- `BossGateConfig.IsOpen` (`src/shared/BossGateConfig.luau:54`) shows the Boss Gate's open look from `HudFromRebirth` (rebirth 1); the
  UI test `ui_boss_gate` `below_rebirth_doors` expects closed doors at rebirth 1. The rules say the gate is "open to anybody" and
  its prompt denies players below rebirth 2, but not which look a rebirth-1 player sees. Options: A (recommended) keep the open
  look for everyone ("open to anybody") and change the test; B closed doors below rebirth 2.

**Answered 2026-12-02** (owner, verbatim: "boss gate open for everyone"): A, read as every rebirth including 0 (the look no longer checks rebirth; an event must still be running). Recorded in the design doc 4.43 "Sakura Dojo Hub" item 8 and the change log; `BossGateConfig.IsOpen` and the tests follow.

## 2026-12-02 Sakura Dojo Hub remodel draft 4 (design doc 4.43 "Sakura Dojo Hub" items 12 and 13)
Owner request, verbatim: "remove thesmall trees in between the okayers spawnpoint and thethe right and left merchant stallls so they hard visible, move the leaderaboards behind the character spawn point. should be to the right of the spawnaltar and along the paving of the road (closes off one of the roads). Replace Boss Gate location with world gate and then have boss gate shoft alll the way down to the left of the shop merchant. Remove as much visual clutter and detail, the detail of the roads are good but too muhc trees, can minimize them and make them smaller", then "only have bigger sakura trees on the very outside of the spawnlocation".
Lead's reading (being drafted in Blender, `assets/hub_draft4/`, for the owner's approval before rules or build): stalls clear of trees from the spawn; Leaderboards behind the spawn, right of the Summon altar court, across one paved road; the World Portal on the Boss terrace's spot; the Boss Gate in the far back-left past the Shop (candidates B1/B2); far fewer and smaller interior trees and decorations, paving kept, big sakura only on the plateau's rim and hillside.
- Asked on the review page https://claude.ai/artifact/EuagHVGUtRrTNkw77TRbvA ("Sakura Hub Draft 4"): Boss Gate B1 (behind the Shop, in line with the left row; the literal "left of the Shop" does not fit) or B2 (the nearest fit, turned 90 degrees); Leaderboards L1 or L2; the World Portal is whole in the join view on the Boss spot, where item 12 said out of it.

**Answered 2026-12-02** (owner, verbatim: "B1, L1, keep in view, approved"): B1, L1, the World Portal whole in the join view, the rest of the draft as drawn. The Leaderboards' lower half standing behind the Items stall from the spawn is accepted with L1. Recorded in the design doc 4.43 "Sakura Dojo Hub" item 13 and its change log, WORLD_REDESIGN_SPEC 4.5 "Remodel draft 4" and HUB_BUILD_CONTRACT "Remodel draft 4".
- Asked 2026-12-02 (found while writing the rules): item 9's ridge "dips behind the Boss Gate with peaks either side" and has "open gaps at Race Start and the terraces". Draft 4 keeps the ridge as drawn, so the dip now lies behind the World Portal and nothing in the ridge changes at B1's corner. Options: (a) keep the ridge as drawn (the dip behind the World Portal; the approved renders show this); (b) move the dip and a gap to behind the Boss Gate at B1. The rules record the ridge as drawn. **Answered 2026-12-02** (owner, verbatim: "a, keep the dip"): (a), the ridge as drawn, the dip behind the World Portal.
- Asked 2026-12-02 after the build (rules audit): the drafted Items to gate 270 path only clipped the boards' far end. Options: as built (path into the boards' middle, lawn beyond), slide the boards about 20 studs onto the old line, or the boards beside an open road. **Answered 2026-12-02** (owner): "As built".

## 2026-12-08 Team Select fonts: Nunito or the kit (UI fix pass; design doc 4.45, 4.46)
- The UI fix pass routes every panel and popup font through the kit (Permanent Marker, Kalam Bold, Titillium Web). The
  Team Select / Team Setup page (`Client/TeamUi`) is left on Nunito Heavy for now. Two records disagree:
  - Design doc 4.45 (Summon and Team Setup, P5): "Body text Titillium Web; headings and button labels Permanent Marker".
  - `UiSpec.Theme.GuiFontFamilies.RacerTeam` records that the night dojo was approved 2026-11-20 from the Studio draft
    `tools/studio/team_select_draft.luau`, whose header, crumb and nameplates are Nunito Heavy / Heavy Italic. Design doc
    4.46 also says the Team Select page "does not change".
- Question: does Team Select keep Nunito (recorded as an exception in 4.45), or move to the kit like the other pages?
  If it moves: headings and the slot numbers would take Permanent Marker, and body text Titillium Web Bold. Blocks
  nothing; `tools/lune/ui_theme_check` leaves TeamUi out of its font check until you rule.
- **Answered 2026-12-08** (owner, verbatim: "approve plinths as is, keep Nunito"): Team Select keeps Nunito. The lead
  records it in design doc 4.45; `tools/lune/ui_theme_check` leaves TeamUi out of the font check for good.

## 2026-12-08 UI fix pass: the owner's picks (design doc 4.42 "Panel size", GAMEPASS_SHOP_SPEC, GIFT_SPEC section 5)
Owner, 2026-12-08, verbatim: "start the fix pass too". Two questions asked the same day:
- Phone panel band. **Answered 2026-12-08** (owner, picked "Taller band on phones
  (Recommended)"): on phones (viewport height <= 500) the panel band reaches the top inset + 8 px and the screen
  bottom - 8 px, over the Race anchor and the TURBO bar (numbers **proposed**). Recorded in design doc 4.42 "Panel size"
  and the change log, `docs/UI_SCROLL_SPEC.md` "Phone band".
- Gift pills on Shop cards that cannot be gifted. **Answered 2026-12-08** (owner, picked "Remove the
  pills (Recommended)"): gamepass and Server Luck cards draw no Gift pill (their "no gifting" text stays); Gift stays on
  the potion packs and the bundle. Recorded in the design doc change log, GAMEPASS_SHOP_SPEC and GIFT_SPEC section 5.
  See the question below on Server Luck (answered 2026-12-08: included).

## 2026-12-08 UI fix pass: lead proposals (answered by the owner 2026-12-08; built, every value **proposed**)
**Answered 2026-12-08:** asked whether to merge PR #40 with these as built, the owner 2026-12-08, picked "Merge as built (Recommended)". So: run lane,
compact roll on phones and the Seconds move are approved; the green Rebirth fill stays off (vermilion when met, the current
rule); Server Luck is included in "Remove the pills"; the phone band may cover the weather icon and the active potion bottles.

The owner's only word on the fix pass was "start the fix pass too". While fixing, the lead answered these design
questions itself. They were lead proposals until the owner ruled on them (answered above, 2026-12-08):
- **Run lane** (`src/client/RaceProgressMap.luau:481-536`, HUD_LAYOUT_SPEC 5 "Run lane"): during a race the race map card
  moves from its authored spot to a lane on the right, 8 px under the World label (else the top-right pills), 8 px left
  of the right column, out of the centre third and 8 px above the Turbo bar; where the lane is smaller than the card it
  shrinks by UIScale, down to 0.4 of its size. Design doc 4.46 says HUD positions and sizes do not change ("Positions,
  sizes, key letters, badges and behaviour do not change"). Approve the move? Lead recommends: approve (the authored
  spot sat over the runner and the compact roll on phones).
- **Compact roll on phones** (`src/client/RollToast/init.client.luau:45-46` COMPACT_PHONE_BAND 0.3 and COMPACT_LANE_GAP 8,
  `fitCompact` `:1456-1476`, HUD_LAYOUT_SPEC 5): on phones (viewport height <= 500) the compact roll's bottom stays within
  the top 30 % of the screen (the figure shrinks to fit), and while the race map shows its right edge stays 8 px left of
  the card. Approve? Lead recommends: approve (it kept the roll off the runner).
- **Team-row stamina Seconds** (`src/client/TeamHud.client.luau:59-63` SECONDS_SPOT, `keepSecondsClear` `:677-700`,
  HUD_LAYOUT_SPEC 5): the number moves from its circle's bottom-left to its left middle (12 px out), with a per-frame lift
  of 2 px clear when the active circle's growth would bring it onto the Turbo bar or the Auto icon. Design doc 4.40 says
  the minibar's "Sizes, positions and behaviour unchanged". Approve? Lead recommends: approve (at the bottom-left the
  Turbo bar cut it on desktop and it sat on Auto's icon on phones).
- **Rebirth requirements fill** (`src/client/RollToast/RacerUiController.luau:546-554` `paintRebirthFill`, REBIRTH_SPEC
  "Requirements"): the fill turns Money green once the cost is met, vermilion while it fills. Approve? Lead recommends:
  approve (a full vermilion bar beside the REBIRTH button read as an error). Built behind `UiTheme.Rebirth.MetFillGreen`,
  **off by default** (fix-hud-5): until you approve, the met bar stays vermilion as the current rule says; approving
  flips the flag.
- **Gift pills on Server Luck** (`src/shared/MonetizationConfig.luau:175-178` `ShowsGift`): the pick "Remove the pills
  (Recommended)" was applied to the gamepass cards and also to the Server Luck cards. Confirm Server Luck was meant to be
  included? Lead recommends: yes (the Server Luck heading already says
  "Server-wide • no gifting", `src/client/ShopUi.client.luau:464`).
- **Phone band over the weather icon** (`src/client/UiTest/UiSpec.luau` `PhoneBand.Covers`, UI_SCROLL_SPEC "Phone band"):
  your pick "Taller band on phones (Recommended)" named the Race anchor and the TURBO bar. With the approved geometry
  (top inset + 8 to screen bottom - 8, 8 px clear of the Shop column) the panel also covers the 44 px weather icon
  button near the bottom right on phones (on 874x402 the panel spans about x 157-717, the icon x 690-734), and UiSpec
  says a panel may cover a read-out, "never a button". May the phone band cover the weather icon while a panel is open?
  Lead recommends: yes (the icon is unreachable only while a panel is open, and closing the panel shows it again); the
  alternative is a band 8 px clear of the icon, about 50 px narrower on phones. (The Money read-out was already
  coverable, UiSpec.AllowOverlap, 2026-10-08.)
  Same question for the **potion bottles** (`RacerProgression/PotionStatus`, 64x74 each, growing left from 192 px in
  from the right, 8 px off the bottom): on a 750x381 phone one active potion sits at about x 494-558, inside the band.
  While a panel is open on a phone, may it cover the active potion bottles too? Lead recommends: yes, same reason.
  Before the answer, neither was exempt for potions (the tests do not yet open a panel with a potion active on phones).

## 2026-12-09 analytics: a saved key for the onboarding funnel? (answered)
The onboarding funnel (design doc 7 "Analytics", `docs/ANALYTICS_SPEC.md` section 2) works without a new saved key. Each
step is sent when the save shows it is reached for the first time.

Players who started before analytics shipped can still reach a later step without the earlier ones. Most often this is
step 8, "First Ascension". Roblox then fills in steps 1-7 for them, so the later steps count players who were never new.

Recommended: none for now. Read the funnel against step 1, which counts brand new saves only.

Option: an additive `Onboarding` key, so steps go only to players whose step 1 was sent. That adds to the save list,
which is your rule (CORE-11), and it would share 4.52's VERSION 20 bump.

**Answered 2026-12-09:** the owner said "go ahead with recommended": no `Onboarding` key; read the funnel against step 1.

## 2026-12-09 theme-outline: may RacerUpgrades.luau take the shared outline token? (answered)
`docs/UPGRADE_TREE_SPEC.md:160` said that `src/client/Ui/RacerUpgrades.luau` (a "Generated once" file) is "DO NOT
EDIT". Its 28 UIStroke lines pasted `Color3.fromRGB(18, 22, 43)`, which is exactly `UiTheme.Outline`, so
`ui_theme_check` was red on them.

**Answered 2026-12-09:** the owner chose "Allow it (Recommended)". The 28 strokes use the identical shared token
(commit 941f0597), which `ui_theme_check` counts as 56 hits. The spec note now reads "no layout edits; colours come
from UiTheme, owner 2026-12-09".

## 2026-12-09 Ascension review (PR #42): the owner's picks (answered)
The owner said "go ahead with recommended" on the review page (https://claude.ai/artifact/NDr8Eteaw2pfcMeqCqrFVD):
1. Fourth board: commission the art (a wider plinth and a fourth board mesh). `HIGHEST ASCENSION` stays `Placed = false`, no stand-in sign. The art drafts are still to be made and approved.
2. Rank titles and glow colours (ASCENSION_SPEC 9.4): approved as listed.
3. Ascend during Auto race: still refused ("Stop Auto before ascending"), as Rebirth is.
4. Confirm card: it spells out that the rebirth Luck and speed bonus restart at level 0 (wording **proposed**).
5. Analytics before launch: no saved key (see the analytics entry above).
6. **Still open:** what Ascension points buy (extra Bag space, trails, other) and their costs. Points are saved and shown until then.
Not on the page, still **proposed**: `/wipe` also resets `RebirthBest`, `Ascension` and `AscensionPoints` (a wipe is a full test reset).

## 2026-12-16 rec7: relay spec review (docs/RELAY_SPEC.md); nothing else is blocked
- Approve docs/RELAY_SPEC.md before any relay code (design doc 4.57). Open: NPC pause during the hand-off flash; BestTrack/checkpoint credit for tracks won in another player's leg; Party API as a lobby source (changes 4.57's friends rule).
- Values taken as recommended while away, all **proposed**: star thresholds 5/15/40/100/250 and +5% Stamina per star; perks Bag +10 (1 pt, max 5) and trails 1/2/3 pts; event drop 1 in 400; Ghost default on; funnel steps 9-11.
- Stars (4.53) vs World 2 Awakening (4.47): should spending Copies on an Awakening lower the Copies star level? As built: yes (STARS_SPEC 2, open question).
- Ascension perks: buying a perk is allowed during an Auto race, and /wipe clears perks (both **proposed**, ASCENSION_SPEC 11.3).
- Event drops (4.55) run in both worlds as built; in World 2 the World 1 character has no Index tile and runs at x0.1 cruise. Keep both worlds, or World 1 only? (WEATHER_EVENTS_SPEC "Event drops", open question)
- Drop wording "<Name> dropped in <weather> weather!" and "1 in 400" in the popup and chat (lead ruling, **proposed**).
- Ghost: the NEW BEST toast still shows with the Ghost setting off (GHOST_RACE_SPEC, **proposed**).
- Run styles: the 3 PlazaSkyLoop display runners draw the series stride (not players, not NPC rivals). Should 4.56's "pose only" for NPCs cover them? As built: no (one-argument change if yes).
- 2026-12-16 relay (proposed, RELAY_SPEC 6): a player who presses Stop or dies mid-relay is out and is paid nothing for later wins. Should a stopped player still get the pad pay for tracks the others win after they leave?
- 2026-12-22 relay (PR #48 review, as built under the proposed reading above, RELAY_SPEC 6): when the player on the last leg presses Stop (or dies, or leaves), the relay ends with no team exhausted. Their leg ends "Stopped" (src/server/RaceService.luau:1158-1164), so RelayService's onLegOver (src/server/RelayService.luau:424-449) takes them out with a YOU'RE OUT `Result` and nothing more (dropRunning, :381-395), finds no later leg (startLeg), skips `PayShareAll` because the reason is not "Exhausted" (:444-446), and calls finish(relay, nil) (:447; finish :360-378). So nobody gets the exhausted share: not the stopper, and not the players who already ran (design doc 4.57: "The exhausted share goes to every player too"). The others get `Lost = false` with no `Failed`, which their card shows as RELAY COMPLETE (src/client/RelayRun.luau:273-276), the title RELAY_SPEC 8 gives to "the last team exhausted". The same happens when every later player is no longer ready. Solo runs match on pay: a solo Stop pays no exhausted share either (RaceService.luau:1046 pays it only on exhaustion). Is this intended? If not, choose: (a) the others get the exhausted share when the last leg stops; (b) their card says RELAY ENDED instead of RELAY COMPLETE; (c) both.
- 2026-12-16 relay (proposed, RELAY_SPEC 3): a won track's extras (Gems, win boost, event drop, Races quest, badges) go to the active leg's player only; pad pay goes to everyone.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): NPC pause and Party API were already answered in docs/RELAY_SPEC.md on 2026-12-16 (section 2 step 4: the NPC never pauses; section 4: the Party API is not used; design doc 4.57 (a), (c)). Nothing new.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): the defaults taken while away (star thresholds 5/15/40/100/250 and +5% Stamina per star; perks Bag +10 and trails 1/2/3 pts; event drop 1 in 400; Ghost default on; funnel steps 9-11; the drop wording; the NEW BEST toast with Ghost off; buying perks during Auto and /wipe clearing perks; the PlazaSkyLoop display runners keep the series stride) are approved as built and stay **proposed** (tunable). Lead's pick, delegated (confirmation). The display runners' stride is now written in CHARACTER_GACHA_SPEC "Series run styles"; no spec carried an "open question" label for the others.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): Stars vs Awakening: confirmed as built: spending Copies on an Awakening lowers the Copies star level (STARS_SPEC 2 and design doc 4.53 now say so). Lead's pick, delegated (confirmation).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): Event drops: World 1 only (the event characters are World 1's cast); a track won in World 2 drops nothing. Lead's pick, delegated. Written into design doc 4.55 and WEATHER_EVENTS_SPEC "Event drops" (Worlds). The server lane implements it.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): Stop or death mid-relay (2026-12-16 bullet): confirmed as built: a player who stops, dies or leaves mid-relay is out and gets no pay, pad pay included, for later wins (RELAY_SPEC 6). The won track's extras going to the active leg's player only, with pad pay to everyone, is confirmed too (RELAY_SPEC 3). Lead's pick, delegated (confirmation).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): Last leg out (2026-12-22 bullet): confirmed as built: when the last leg presses Stop, dies or leaves, the relay ends with no team exhausted, that leg ends "Stopped", no exhausted share is paid, and the others' card reads RELAY COMPLETE; none of (a), (b), (c). Written into RELAY_SPEC 6. Lead's pick, delegated (confirmation).

## Phone band over the team row (2026-12-21, agent 4, leftovers L5; docs/BUGS.md ui-short-window-contracts)
- At viewport height 500 or less an open panel's band reaches the screen bottom - 8 and covers the team row (three
  circles above the TURBO LUCK bar, `TeamHud`), whose `OpenTeam` button opens Team Setup. Studio `ui_hitboxes` fails
  on `RacerHud/Level/Team/OpenTeam` under the panel (World 1, 1271x406).
- Design doc 4.42 lets only the second column's Bosses and Team buttons go under panels; the phone band (owner
  2026-12-08, UI_SCROLL_SPEC "Phone band") names the Race anchor, TURBO bar, Money, weather icon and potion bottles,
  and every other overlap fails. So the product is outside the written rule.
- Pick one: (a) hide the team row while a panel is open on phones, as Auto / Upgrade do (4.27); (b) let the phone band
  cover it (add `RacerHud/Level/Team` to the phone Covers); (c) keep the band's bottom clear of the row on phones.
- ANSWERED 2026-12-21, owner: "option a, hide the team row while a panel is open". Written into design doc 4.27.

## Duel panels: DUEL_SPEC 3 vs design doc 4.42 (2026-12-21, agent 2, leftovers L10)
- DUEL_SPEC 3 (fixed): duel panels "sit centred, below the Race button and above the TURBO bar"; ui_layout enforces it.
  Design doc 4.42 "Panel size" puts every panel and popup in the shared band, which reaches above Race (and on phones
  over Race and TURBO). The two conflict.
- Built meanwhile (no rule change): DuelUi fits its panels into the DUEL_SPEC 3 area so text meets the 13 px floor.
- Question: should duel panels move into the shared band like every other panel (DUEL_SPEC 3 rewritten, its two
  ui_layout checks replaced by the band checks), or keep their own spot below Race and above TURBO?
- Measured (agent 2, L10, 5cd4e618): on desktop the DUEL_SPEC 3 area gives Body about 15.8 px at 1271x599 (passes
  13 px). On phones it is too short: at 874x402 the area is about 164 px tall and Body draws about 10.9 px, under the
  13 px floor (4.42), so phones break one rule or the other until you choose. The 8 px clearance below Race and above
  TURBO reuses the band GAP (implementation choice, no doc value).
- ANSWERED 2026-12-21, owner (lead's recommendation): duel panels move into the shared 4.42 band; DUEL_SPEC 3 rewritten.
- DONE 2026-12-21 (agent 2, leftovers L24): DUEL_SPEC 3 rewritten; DuelUi fits through PanelBand.Fit; ui_layout's
  duel checks are the band panels' (UiSpec.BandPanels).

## Block-built models after the normals fix (2026-12-21, agent 3, leftovers L12; BUGS sidekick-block-normals)
- tools/blender/build_boss_event.py built every chamfered block with a self-crossing ring, so faces twisted. Fixed in
  249dc5b3 (faces outward by construction, a build check fails on an inward face). Nothing in assets/ was rebuilt or
  uploaded, so the game looks the same today.
- The next build of any block-built model changes its approved look (141 of 272 parts change shading, same face counts):
  boss_raga, side_raga, side_ant, side_curse, side_dogs, side_fist, side_fox, side_knight, side_pig, side_reaper,
  side_reindeer. boss_golem (QUAD loft) likely has the same twist, not fixed.
- Question: re-render, review and re-upload these 11 (before/after sheet: assets/review/block_normals_2026-12-21/),
  and should boss_golem's loft be fixed the same way?
- ANSWERED 2026-12-21, owner (lead's recommendation): re-render, review sheet, re-upload the 11; fix boss_golem's loft the same way. Waits on the Blender MCP.

## Bag cap with the shared roster (2026-12-21, agent 4 sweep L18; BUGS ui-bagfull-fixture-shared-roster)
- The roster is shared across worlds (4.47): 90 characters, 47 World 1 (3 event-only) and 43 World 2. Each distinct
  character counts 1 toward the bag (cap 80), and BAG_AND_AUTOSELL_SPEC lets players sell spares only, never a last copy.
- So a collector owning more than 80 distinct characters, with no Inventory pass or upgrade, can never roll with Auto
  Sell off.
- Question: intended (buy Inventory or upgrade), or should the bag count only this world's cast, or should a
  character's first copy not count toward the cap?
- ANSWERED 2026-12-21, owner (lead's recommendation): the bag cap counts only the characters of this world's cast.

## Event-only character models (2026-12-21, agent 4 L15 audit)
- Regular characters may share a model (jk_patch wears foe_jk2). The Studio test `weather_variant_own_model_*`
  requires each event-only character (ds_water, jk_night, sea_gold) to use its own model; no spec line says so.
- Question: may an event-only character share another character's model?
- ANSWERED 2026-12-21, owner (lead's recommendation): no; each event-only character wears its own model (CHARACTER_GACHA_SPEC).

## Portrait outlines after the blob fix (2026-12-21, agent 1, leftovers L14; BUGS portrait-outline-blobs)
- render_portrait.py inked open gaps between close parts as outline (black blobs). Fixed: only background enclosed by
  the figure is inked. No portrait in assets/ was replaced and nothing was uploaded.
- Re-rendering would change 77 of 87 portraits (and their head cuts); sheet of the 8 biggest changes:
  assets/review/portrait_outline_2026-12-21/portrait_outline_before_after.png (README there lists every id).
- Question: re-render and re-upload the 77 portraits with the fix?
- ANSWERED 2026-12-21, owner (lead's recommendation): re-render and re-upload the 77. Waits on the Blender MCP.

## Phone Index columns: 4.46 "5 columns" vs the 13/14 px floors (2026-12-21, agent 2, leftovers L22)
- Design doc 4.46 (Per-GUI layouts): "Index ... Phone: same parts, 5 columns". The bullet's lead-in says the frames'
  numbers are placeholders; "5 columns" itself is not marked. Code has used 3 phone columns since 8807c71a (2026-11-10).
- At 874x402, 5 columns give about 74 px cards with 55 px of text width: 14 px odds ("1 in 2.5M" needs 63-70 px) and a
  13 px name (about 8 characters) do not fit, so 5 columns break the 4.42 text floors with today's card.
- Question: keep 3 phone columns (4.46 amended), 5 columns with shorter card text, or a different phone card?
- ANSWERED 2026-12-21, owner (lead's recommendation): keep 3 phone columns; 4.46 amended.

## Unwritten client behaviours pinned by new tests (2026-12-21, agent 3, leftovers L20c/L20d audits)
- The code does these, no spec writes them, and the new lune tests now hold them. Say if any should change; the matching
  check is dropped or changed then.
  1. A power-up ring or the Sidekick altar model farther than TURN_DISTANCE (250 studs, placeholder in code) holds still
     (powerup_view_test, sidekick_altar_view_test).
  2. Boss line: on refill the rigs and the held copy come back with a small puff each (BOSS_EVENT_SPEC says only "then all
     refill") (boss_line_run_test refill_small_puffs_rigs_and_held).
  3. Boss line: when a place opens the line closes up gradually (CLOSE_RATE 6/s, placeholder in code)
     (closes_up_gradually, closed_up_to_one_gap).
- Possible conflict: BOSS_EVENT_SPEC line 63 "fewer puffs under REDUCED EFFECTS" (BossTeamRig PUFFS_REDUCED) vs the
  2026-11-12 Effects-setting rule that boss effects are all or nothing. Does team smoke count as a boss effect?
- ANSWERED 2026-12-21, owner (lead's recommendation): all three written into the specs as they are; team smoke is a team effect, so fewer puffs under REDUCED EFFECTS stands.

## More unwritten client behaviours pinned by tests (2026-12-21, agent 3, leftovers L20e audit)
- RunnerEffectMotion: PANEL_ART_GIFTING_SPEC 2 names only "orbits, rings, volume emission" and rest under reduced motion;
  the mode paths (orbit, orbitZ, precess, box, ring), tagged Attachments only, and "no FxBase or no Parent: left alone"
  are code only (runner_effect_motion_test).
- BestRollView: LEADERBOARD_SPEC 3a has spin, bob and flap; turning about the CharacterMount with the server's placement
  read once, the bob's lowest point above the mount, the bob rate, wings flapping in opposite directions about
  PivotOffset, and no mount = no motion are code only (best_roll_view_test).
- Lead's recommendation: write them into those specs as they are (rates stay **proposed**). Say if any should change.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: written into PANEL_ART_GIFTING_SPEC 2 (RunnerEffectMotion modes, tagged Attachments only, no FxBase or no Parent left alone) and LEADERBOARD_SPEC 3a (BestRollView) as they are; rates **proposed**.

## Bag cap: characters with no world (2026-12-21, agent 4, leftovers L25)
- Built with the per-world bag cap: the three starter picks, the starter, Kami and ids the catalog no longer knows count
  in both worlds, as before; `punch_hero` (exclusive) is World 1, so it counts only there. Marked **proposed** in
  BAG_AND_AUTOSELL_SPEC "Space"; tests `bag_world` hold it. Say if any should count nowhere instead.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): confirmed as built: no-world characters (starter picks, starter, Kami) and unknown ids count in both worlds; `punch_hero` counts in World 1 only (BAG_AND_AUTOSELL_SPEC "Space", still **proposed**).

## BiomeAmbience behaviours pinned by its new test (2026-12-21, agent 3, leftovers L20f audit)
- Code only, now held by biome_ambience_test: a tagged non-Model is ignored; untagging stops motion; BasePivot wins over
  GetPivot; the bob is vertical only over the pivot's x/z; the rock is a roll about the pivot's Z; ReducedStill moves
  again once ReduceEffects is off; its parts return exactly to rest. Lead's recommendation: write them into
  BIOME_DRESSING_SPEC "Ambient motion" as they are.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: written into BIOME_DRESSING_SPEC "Ambient motion" as they are; rates **proposed**.

## World 2 dark props: re-export batch 11 (2026-12-21, dark-props-bake; BUGS w2-dark-props)
- The colour fix is in code and 100 of 112 World 2 meshes were re-exported 2026-11-26. 12 still use the 2026-11-23
  uploads with linear colours; 10 of them are placed and draw dark in game (AntIsland IslandVolcano; DevilTokyo HQ;
  ElvenPlains RuinedCastle, Town; HauntedTunnel Mountain, School, OldWoodHouse; KaijuBase DefenseHQ; RuinedCityZ HeroHQ,
  Crater). Steps: docs/W2_REEXPORT_PLAN.md batch 11 (bake, upload with your Open Cloud key, Studio compare, apply).
- Lead's recommendation: go. Question: upload batch 11?
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: go (bake, upload, Studio compare, apply; docs/W2_REEXPORT_PLAN.md batch 11). Waits on the Blender MCP and the upload path (ROBLOX_OPEN_CLOUD_KEY and ROBLOX_CREATOR_ID on the devbox).

## Biome specs disagree on mesh preloading (2026-12-21, biome-meshes-test audit)
- BIOME_ENVIRONMENT_SPEC 8 says BiomeMeshes preloads Mesh, Texture and Skybox rows; BIOME_DRESSING_SPEC "Assets" item 3
  and the code preload Texture and Skybox only. Lead's recommendation: amend BIOME_ENVIRONMENT_SPEC 8 to match the code.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: BIOME_ENVIRONMENT_SPEC 8 amended to the code (Texture and Skybox only).

## Nine more Sidekicks with the block chord fault (2026-12-21, block-rebuild; BUGS w2-sidekick-block-chords)
- side_acrobat, side_box, side_cat, side_dark, side_dragon, side_general, side_hound, side_lucky and side_shaman (built
  through sidekick_solid.solid_blocks) carry the same chord faces the golem had: a rebuild changes their shading (54
  parts, same faces and points). All 9 are uploaded today. Lead's recommendation: fix solid_blocks the same way, rebuild,
  review sheet, re-upload with the others. Question: include them?
- Upload status: the 76 portraits, the 12 rebuilt models and World 2 batch 11 are ready (manifests in
  assets/review/portrait_outline_2026-12-21/ and block_normals_2026-12-21/, docs/W2_REEXPORT_PLAN.md). Uploading needs
  ROBLOX_OPEN_CLOUD_KEY and ROBLOX_CREATOR_ID on the devbox (not set).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: include them: fix solid_blocks the same way, rebuild, review sheet, re-upload with the others. Waits on the Blender MCP (and the upload keys above).

## Specs that no longer match the code (2026-12-21, agent 2, leftovers L26)
- Best Roll (corrected 2026-12-21, L30): not a question. LEADERBOARD_SPEC 17/88/102 at (83.9, 3.1) was stale spec
  text: design doc 4.43 "Sakura Dojo Hub" item 1 moves the pedestal beside the Race Start gate opposite the Sensei, and its
  ring spot (DD 620) is marked replaced; WRS 4.5 / report.md draft 2 give (-42.0, 84.1), **proposed**, as the code has.
  L30 amended LEADERBOARD_SPEC, keeping the old value as "was".
- Sensei (still open): CHECKPOINT_SPEC 56-57 says world (-80.0, 57.9); CheckpointConfig:9-11 and HubLayout:22 say
  (-85.7, 40.0), from report.md draft 2 (approved with item 9). The design doc does not settle it: DD 620 still lists
  "Unchanged: ... the Sensei (-80.0, 57.9)" with no replacement note (the arrangement is fixed there), DD 627 "Kept: ...
  the Sensei", and WRS 116 "the gate pad and the Sensei stay", while item 1 says only "the Sensei stays beside the Race
  Start gate". Question: did the item 9 approval move the Sensei to (-85.7, 40.0)? If yes, DD 620/627, WRS 116/217 and
  CHECKPOINT_SPEC get replacement notes; if no, the code moves back to (-80.0, 57.9).
- Stale wording (lead's recommendation: amend the specs to the code, which was reviewed when it changed): LEADERBOARD_SPEC 41
  (boards start as three, not RarestCharacter alone), 40 and 67 (code gone); RENDERING_SPEC 146 (UiMotion reads only
  ReducedMotionEnabled), 157/191 (EdgeHaze now follows REDUCED EFFECTS, PERF-07), 108 (flicker every 4 on FLICKER_HZ);
  RACE_PROGRESS_MAP_SPEC 104; SPAWN_AND_ROLLS_SPEC 22 (FLOOR_REACH gone); WEATHER_EVENTS_SPEC 217 (open item resolved).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): Sensei: yes, the item 9 approval (assets/hub_draft/report.md draft 2) moved the Sensei to world (-85.7, 40.0) (**proposed**). Replacement notes ("was (-80.0, 57.9)") added in design doc 4.43 "Spawn showpiece" and the L5 "Kept" list, WORLD_REDESIGN_SPEC 4.2 "Unchanged" and the landmark table, and CHECKPOINT_SPEC 3. The code stays.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): stale wording, lead's recommendation (the code is right): LEADERBOARD_SPEC 1 (all four LIVE_BOARDS start) and 2 (the sign lines), RENDERING_SPEC (UiMotion, edge haze, flicker, Range), SPAWN_AND_ROLLS_SPEC (FLOOR_REACH gone), WEATHER_EVENTS_SPEC (stale sentence deleted) amended to the code. RACE_PROGRESS_MAP_SPEC 5 (the map's place on screen, old line 104) amended to the code's right-lane fit (same bullet, coordinator 2026-12-24).

## VFX showcase (admin /tp vfxarea) behaviours pinned by its new test (2026-12-21, agent 3, L20g audit)
- Does "within SHOW_RADIUS" (ADMIN_COMMANDS_SPEC 7) include the edge? Code uses <=; the test leaves the edge open.
  Lead's recommendation: yes, inclusive, as coded.
- Code only, now held by vfx_showcase_test: runners at HIP_HEIGHT; facing along the loop and moving the way they face;
  run cycle at the loop SPEED; the VfxShowcase folder and runners named for their item; no character = nothing built;
  a fresh build on return. Lead's recommendation: write them into ADMIN_COMMANDS_SPEC 7 as they are.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: "within SHOW_RADIUS" is inclusive (<=), as coded; the behaviours are written into ADMIN_COMMANDS_SPEC 7 as they are (numbers **proposed**).

## Boss Team HUD on phones (2026-12-21, agent 2, L32; docs/BUGS.md boss-prep-text-fits)
- Since the 13 px floor (design doc 4.42), at a phone's frame scale (about 0.63) the HUD's text no longer fits its boxes:
  the note needs 2 lines, taller than the room between the footer plate and the grid, and 2-line names would leave the
  slots' portraits about 34 px tall. Desktop is fixed (BOSS_EVENT_SPEC "Team HUD", proposed sizes). Which part gives
  way on phones: a shorter note (the spec quotes its words), a smaller grid (fewer rows visible), smaller portraits, or
  the note moved off the plate? Until answered, phones keep their old sizes and the text overflows its box (it never
  draws under 13 px).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's pick, delegated: the grid gives way: on phones the grid shows fewer rows (it scrolls), so the note keeps its words, and names and portraits keep their sizes, all at the 13 px floor. Written into BOSS_EVENT_SPEC "Team HUD" (sizes **proposed**). The UI lane implements it.

## Hub lawn vs "no grass on a slab" (2026-12-21, grass-regression; BUGS w2-grass-through-road)
- Since Studio run 4 (8d35df3a, 2026-12-02) the hub's lawn keeps Grass terrain under its Grass-coloured floor parts, so
  blades can rise through those parts, and the lawn runs to the paving's cover with no 2-4 stud strip measured. Your
  answer to q34 (2026-11-25, before the remodel) says the spawn plaza keeps a brown strip of 0 to 4 and "no grass on a
  slab"; design doc 4.43 item 13 (2026-12-02) puts grass between the paths. The offline harness GRASS check still holds
  the old plaza and stays red (2 points, 1,204 columns, both worlds); no road is affected. Grass under paving is fixed.
- Question: (a) keep the lawn as built (q34 no longer covers the hub's lawn; the harness then checks the paving only),
  or (b) Ground under the lawn's floor parts too (the lawn's colour comes from the parts only)? And should the 4-stud
  bound apply to the strip at the paving's edges?
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's pick, delegated: (a) keep the lawn as built. q34's "no grass on a slab" and the 0-4 stud strip cover the paving, not the hub lawn (design doc 4.43 item 13 keeps grass between the paths). No 0-4 stud strip is required where the lawn meets the paving (the lawn runs to the paving's cover, as built). The harness GRASS check covers the paving only (the tests lane changes it). Notes in design doc 4.43 "Sakura Dojo Hub" item 13 and BIOME_ENVIRONMENT_SPEC 2.2.

## Race progress map: drawn line and view span (2026-12-21, new-ui-race-map; RACE_PROGRESS_MAP_SPEC 3, Open item 2)
- Which line does the map draw? The code draws the road centre while YOU runs the right lane (`LANE_OFFSET` 10 studs),
  so YOU sits about 7-8 px beside the line and the colour split (spec 3 "split exactly at the player's progress") can
  be up to about 19 studs from YOU over a track. The test now holds the split at the player's progress on the drawn
  route. Lead's recommendation: keep the road centre (the look is still Open item 2) and say so in spec 3.
- View span: spec 3 says the view shows 260 studs from the centre to the top or bottom edge; the code (`ViewPoint`,
  `VIEW_SPAN` 260) shows 260 studs over the whole canvas height (130 centre to edge). One of the two needs correcting.
  Lead's recommendation: amend spec 3 to the code (the look was reviewed as built), unless the map should zoom out 2x.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: keep the road centre line; RACE_PROGRESS_MAP_SPEC 3 now says so, that YOU runs the right lane beside it, and that the split is at the player's progress on the drawn route. Spec 3's view span amended to the code: VIEW_SPAN 260 studs over the whole canvas height (130 centre to edge).

## Daily rewards: footer wording and phone layout (2026-12-21, new-ui-daily-gift; design doc 4.46, HUD spec 10)
- Footer line: the code shows "DAY n OF 7 · CLAIM TODAY'S REWARD!" or "· NEXT REWARD IN …" on the footer plate (4.42
  moved the count line there); no spec quotes it, so the test checks only that it is drawn. Lead's recommendation:
  write the code's wording into the spec as **proposed**.
- Phone layout: the phone branch of `ui_daily_cards` expects Day 7 below the grid and a different column layout, but
  `BoostDailyUi.placeDaily` keeps the desktop layout on phones (three columns, Day 7 as a fourth). No rule names a phone
  layout. World 1 Studio (1271x406) already fails `daily_phone_day7_below_grid`, so short desktop windows take the
  phone path too. Lead's recommendation: keep the desktop layout everywhere and retire the phone branch's two checks,
  unless phones should get the Day-7-below layout.
  Answered 2026-12-22: keep the desktop layout on phones, recorded in docs/GAME_DESIGN_REQUIREMENTS.md 4.46 "Daily
  rewards" and HUD spec 6. Obsolete checks for the test-writer to retire: `ui_daily_cards` `daily_live_columns` and
  `daily_phone_day7_below_grid`.
  Done (L47-T, 2887f8c0): `daily_phone_day7_below_grid` retired, replaced by `daily_desktop_featured_full_height`;
  `daily_live_columns` kept and re-pointed to expect the desktop columns on every window.
- The click `gift_account_bound_disabled` (UiSpec ~4449) still targets the VIP Gift button removed on 2026-12-08
  (GAMEPASS_SHOP_SPEC 2). Lead's recommendation: retire it (the no-pill checks in ui_gift_cards now hold the rule).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): `gift_account_bound_disabled`: retire that click (lead's recommendation; the tests lane does it). The footer line: lead's recommendation, the code's wording written as **proposed** into design doc 4.46 "Daily rewards" and HUD_LAYOUT_SPEC 6: "DAY n OF 7 · CLAIM TODAY'S REWARD!" before today's claim, "DAY n OF 7 · NEXT REWARD IN <h>h <mm>m" after it.

## Summon page small text boxes at the 13 px floor (2026-12-21, agent 2, L38; docs/BUGS.md summon-scroll-text-floor)
- The Summon page is drawn 1:1 to your reference image (design doc 4.45, owner 2026-11-19). Its texts now never draw
  under 13 px (4.42), but some boxes are shorter than one 13 px line at the page's scale: the rate rows' titles and
  counts (18 design px, 12 px at 1271 x 599), the tagline (20 = 13.3 px), and on a 874 x 402 phone (scale 0.447) any
  box under about 29 design px. There the text overflows its box. Grow those boxes (a small departure from the 1:1
  layout), shorten the texts, or accept the overflow? Until answered the boxes keep the reference sizes.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's pick, delegated: grow the boxes so each holds one 13 px line at the page's scale (a small departure from the 1:1 reference layout); texts unchanged. Written into design doc 4.45 "Summon 1:1 reference" and SIDEKICK_SPEC "Summon page". The UI lane implements it.

## Roll pause margin for long rolls (2026-12-22, agent 3, R5; docs/BUGS.md toast-idle-cut-by-next-roll; ROLL_ANIMATION_SPEC 16)
- Spec 16 says a longer roll "waits that much more before the next roll". The server waits exactly the roll's
  Duration (`ExtraPause`), with no margin. So on Legendary and rarer auto rolls the next result arrives while the
  current roll is still exiting. The client queues it, so nothing on screen is cut. But the client takes slightly
  longer than Duration: its waits overshoot, and a panel opening or a frame hitch adds more. Because of that,
  `ui_roll_anim` rolls_never_cut_an_animation goes red whenever it samples such a roll. Should `ExtraPause` add a
  small margin, for example 0.25 s (placeholder)? That would slow long rolls by the margin. The alternative is to
  keep the spec exact and have the test treat a queued result as not cut. Lead's recommendation: keep the spec, and
  fix the test through the test-writer, because the player sees no cut.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendation: keep spec 16 exact (no margin). ROLL_ANIMATION_SPEC now says the client queues a result that arrives during a roll's exit and a queued result is not a cut. The tests lane fixes `rolls_never_cut_an_animation`.

## Spec wording after the relay merge (2026-12-22, agent 1, L44; proposed clarifications, nothing changed)
- RACE_PROGRESS_MAP_SPEC 128, "The Start event carries only this player's best". During a relay, BestTime is nil
  (design doc 4.54: no ghost in a relay). Proposed: add "(nil during a relay)". Lead's recommendation: yes, wording
  only.
- DUEL_SPEC Open item PERF-14 still says DuelService.Tick "makes two tables every Heartbeat even with no duel". The
  code now returns early when there is no duel (DuelService.luau ~329-331, which cites PERF-14). Can the item be
  marked closed? Lead's recommendation: close it, citing those lines.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): lead's recommendations: RACE_PROGRESS_MAP_SPEC 7 adds "(nil during a relay)"; DUEL_SPEC PERF-14 closed, citing src/server/DuelService.luau:328-331.

## Spec text that disagrees with the code (2026-12-22, agent 1, L46 citation pass; nothing changed, owner decides)
- LEADERBOARD_SPEC:41 says LeaderboardService starts with "the RarestCharacter board alone" (and section 1 retires
  leaderboards). The code, Main.server.luau:481-488, starts all four LIVE_BOARDS (Sakura Dojo Hub item 2). Which
  one is right?
- RENDERING_SPEC:106 says Range 20; the code uses 40. RENDERING_SPEC:109 says one strip in 11 flickers; the code's
  FLICKER_EVERY is 4. Should the spec follow the code, or the code follow the spec?
- RENDERING_SPEC:156/190 say the edge haze always returns 9 layers. The code's Layers(reduced) now takes the
  ReduceEffects flag. Proposed: update the wording to match the code.
- WEATHER_EVENTS_SPEC:217 says the Characters/*.luau:3 comments wrongly claim these characters roll in their
  weather. Those comments now say "never rolled", so the sentence is stale. Proposed: delete it.
- Citations whose target code no longer exists: LEADERBOARD_SPEC:67 (the SIGN_* constants), SPAWN_AND_ROLLS_SPEC:22
  (FLOOR_REACH), RENDERING_SPEC:157/191 (EdgeHaze:51), UPGRADE_TREE_DESIGN:114 (edge colours, now in Look.Tile).
  Proposed: rewrite those sentences to describe the current code.
Lead's recommendation: where the code's look was reviewed as built (Range, flicker, haze), amend the spec to match
the code. The leaderboard question needs your call.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): leaderboards: the code is right: LeaderboardService starts all four LIVE_BOARDS (Sakura Dojo Hub item 2); LEADERBOARD_SPEC 1 fixed, with its stale section 2 lines (SIGN_* gone).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): RENDERING_SPEC follows the code: Range 40, one lit strip in FLICKER_EVERY 4, edge haze Layers(reduced) follows REDUCED EFFECTS (the Open item marked fixed), UiMotion's Roblox Reduced Motion read only from GuiService.ReducedMotionEnabled.
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): stale lines rewritten to the current code: WEATHER_EVENTS_SPEC Open (stale sentence deleted), SPAWN_AND_ROLLS_SPEC (FLOOR_REACH gone: the round plateau), UPGRADE_TREE_DESIGN (edge colours from Look.Tile), LEADERBOARD_SPEC 2 (SIGN_* gone).

## Relay: a guest's BestTrack jumps past uncleared tracks (2026-12-22, PR #48 merge review; design doc 4.57 (b))
- Under rule (b), a guest who wins a track beyond their own BestTrack during their leg moves BestTrack, and so their
  Checkpoint, straight to that track through `reachTrack`. Example: BestTrack 2, and they win Track 5. They get
  first-clear Gems for Track 5, but never for Tracks 3-4, because first-clear pays only for tracks higher than
  BestTrack. This follows the approved wording, but may not be what you expected. Options:
  (a) keep it as is;
  (b) pay the skipped tracks' first-clear Gems as well;
  (c) don't move a guest's BestTrack in a relay.
  Lead's recommendation: (b), if the Gem total is acceptable; otherwise (a).
- ANSWERED 2026-12-24, owner ("go ahead with your rulings to the questions"): option (b), the lead's recommendation: when a guest's BestTrack moves past tracks during their relay leg, they are also paid the first-clear Gems of every skipped track (the tracks above the old BestTrack up to the won one). Written into design doc 4.57 (b) and RELAY_SPEC 3.
