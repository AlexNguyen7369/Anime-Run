# Upload manifest: block-built models rebuilt after the normals fix (2026-12-21)

Owner approved re-render and re-upload of the 11 block-built models, and boss_golem's loft fix, on 2026-12-21
(docs/OWNER_QUESTIONS.md "Block-built models after the normals fix"). Rebuilt on orch/leftovers/block-rebuild with the
builder as merged in 9df5b020 (Model.block / Model._block_loft). Nothing here has been uploaded. The lead uploads.

The GLBs are in `build/` (git-ignored), so they exist only in the worktree that built them:
`/home/dev/AnimeRun/orch/block-rebuild/build/avatar_glb/`. Run the uploads from that worktree, or rebuild them first (see
"Rebuild" below). Same face counts as the shipped models; points unchanged except boss_golem's crack plates (README).

## Models (Model assets, `tools/blender/upload_avatar.py`)

`upload_avatar.py` skips every id already in `tools/blender/avatar_assets.json`. Delete the id's line from that ledger
first, or the run uploads nothing. Then run `python3 tools/blender/upload_avatar.py <ids>` (`--dry-run` first). It writes
the new id to the ledger and regenerates `src/shared/SidekickArt.luau` (`Model` for side_*, `BossModel` for boss_*).

| Model | File | Tris | Current asset id (avatar_assets.json) | Made by | Upload step |
| --- | --- | --- | --- | --- | --- |
| boss_raga | build/avatar_glb/boss_raga.glb | 7840 | 130269423973743 | `bake_boss_raga.py -- --blend assets/characters_avatar/boss_raga/boss_raga.blend glb` | remove ledger id, `upload_avatar.py boss_raga` |
| side_raga | build/avatar_glb/side_raga.glb | 6864 | 92755491005178 | `build_boss_event.py -- export side_raga` | remove ledger id, `upload_avatar.py side_raga` |
| side_ant | build/avatar_glb/side_ant.glb | 3492 | 133573733933407 | `build_boss_event.py -- export side_ant` | remove ledger id, `upload_avatar.py side_ant` |
| side_curse | build/avatar_glb/side_curse.glb | 5668 | 71760230623472 | `build_boss_event.py -- export side_curse` | remove ledger id, `upload_avatar.py side_curse` |
| side_dogs | build/avatar_glb/side_dogs.glb | 12436 | 73542226925997 | `build_boss_event.py -- export side_dogs` | remove ledger id, `upload_avatar.py side_dogs` |
| side_fist | build/avatar_glb/side_fist.glb | 4696 | 78050884886654 | `build_boss_event.py -- export side_fist` | remove ledger id, `upload_avatar.py side_fist` |
| side_fox | build/avatar_glb/side_fox.glb | 3132 | 113303813111447 | `build_boss_event.py -- export side_fox` | remove ledger id, `upload_avatar.py side_fox` |
| side_knight | build/avatar_glb/side_knight.glb | 3688 | 125460333842793 | `build_boss_event.py -- export side_knight` | remove ledger id, `upload_avatar.py side_knight` |
| side_pig | build/avatar_glb/side_pig.glb | 2432 | 113726774220707 | `build_boss_event.py -- export side_pig` | remove ledger id, `upload_avatar.py side_pig` |
| side_reaper | build/avatar_glb/side_reaper.glb | 6200 | 106063543554272 | `build_boss_event.py -- export side_reaper` | remove ledger id, `upload_avatar.py side_reaper` |
| side_reindeer | build/avatar_glb/side_reindeer.glb | 2384 | 137436861669985 | `build_boss_event.py -- export side_reindeer` | remove ledger id, `upload_avatar.py side_reindeer` |
| boss_golem | build/avatar_glb/boss_golem.glb | 1436 | 112976086043908 | `bake_boss_mage.py -- glb` (golem step) | remove ledger id, `upload_avatar.py boss_golem`. Ship it with the re-baked `src/late/BossMagePoses.luau` (GolemBind), see README |

## Portraits and heads (Decal assets, `tools/blender/portrait/upload_portraits.py`)

`upload_portraits.py` keeps content hashes in `tools/blender/portrait_assets.json` and re-uploads only changed images. Run
`python3 tools/blender/portrait/upload_portraits.py --dry-run <ids>`, then without `--dry-run`. It updates the ledger and
`src/shared/SidekickArt.luau` (`Portrait`, `Head`).

| Model | Files | Current Image / HeadImage id (portrait_assets.json) | Upload step |
| --- | --- | --- | --- |
| side_raga | assets/characters_avatar/side_raga/portrait.png, head.png | 131167879450036 / 98971820948073 | `upload_portraits.py side_raga` |
| side_ant | assets/characters_avatar/side_ant/portrait.png, head.png | 87188552266607 / 129297026179030 | `upload_portraits.py side_ant` |
| side_curse | assets/characters_avatar/side_curse/portrait.png, head.png | 119448828185312 / 128276356237669 | `upload_portraits.py side_curse` |
| side_dogs | assets/characters_avatar/side_dogs/portrait.png, head.png (byte-identical: the changed blocks are outside the crop) | 79265029206445 / 78978754411546 | none (hash unchanged, the script skips it) |
| side_fist | assets/characters_avatar/side_fist/portrait.png, head.png | 138034309515759 / 81021369965657 | `upload_portraits.py side_fist` |
| side_fox | assets/characters_avatar/side_fox/portrait.png, head.png | 123904858057635 / 137910633630283 | `upload_portraits.py side_fox` |
| side_knight | assets/characters_avatar/side_knight/portrait.png, head.png | 130776132014249 / 98545701958767 | `upload_portraits.py side_knight` |
| side_pig | assets/characters_avatar/side_pig/portrait.png, head.png | 82819132372989 / 99115655639762 | `upload_portraits.py side_pig` |
| side_reaper | assets/characters_avatar/side_reaper/portrait.png, head.png | 102084768380267 / 138696525022667 | `upload_portraits.py side_reaper` |
| side_reindeer | assets/characters_avatar/side_reindeer/portrait.png, head.png | 138487188877516 / 76284391914798 | `upload_portraits.py side_reindeer` |
| boss_raga | (no portrait) | none recorded | none |
| boss_golem | assets/characters_avatar/boss_golem/portrait.png, head.png | none recorded (never uploaded, not used in game) | none |

## Rebuild (if build/ is gone)

From the worktree root, each Blender run through `orch/bin/blender-job`:

1. `blender -b --factory-startup --python tools/blender/build_boss_event.py -- build boss_raga boss_golem side_raga side_ant side_curse side_dogs side_fist side_fox side_knight side_pig side_reaper side_reindeer`
2. `blender -b --factory-startup --python tools/blender/build_boss_event.py -- export side_raga side_ant side_curse side_dogs side_fist side_fox side_knight side_pig side_reaper side_reindeer`
3. `blender -b --factory-startup --python tools/blender/bake_boss_raga.py -- --blend assets/characters_avatar/boss_raga/boss_raga.blend glb`
4. `blender -b --factory-startup --python tools/blender/build_boss_mage.py -- jointed`, then `blender -b --factory-startup --python tools/blender/bake_boss_mage.py -- glb` (writes boss_golem.glb and boss_mage_jointed.glb; only the golem's is uploaded here)

## Held back from feature/alex/leftovers (lead, 2026-12-21)
- `src/late/BossMagePoses.luau` (re-baked GolemBind, GOLEM_SCALE, GOLEM_ANCHOR and golem in-betweens) is NOT merged:
  it only fits the rebuilt golem GLB. Merge it in the same change as the golem GLB upload:
  `git checkout 1348bbfc -- src/late/BossMagePoses.luau` (branch orch/leftovers/block-rebuild).
