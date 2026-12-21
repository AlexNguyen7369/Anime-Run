# Block normals fix: before and after (2026-12-21)

For owner review. docs/BUGS.md sidekick-block-normals; tools/blender/build_boss_event.py (Model.block, Model._block_loft,
Model.add's convex check). The two sheets in the table's first rows were drawn before any rebuild. The rebuild (owner
approval 2026-12-21, orch/leftovers/block-rebuild) replaced the shipped renders and portraits under
assets/characters_avatar; `rebuild_before_after.png` is its final review sheet. Nothing has been uploaded: the lead
uploads from `UPLOAD_MANIFEST.md`.

| File | Model(s) | Layout | Fix |
| --- | --- | --- | --- |
| `block_normals_before_after.png` | boss_raga, side_raga, side_ant, side_curse, side_dogs, side_fist, side_fox, side_knight, side_pig, side_reaper, side_reindeer; boss_golem before only | one row per model; left the old ring order plus recalc_face_normals, right the BLOCK_RING fix; front and three quarter | 249dc5b3 |
| `rebuild_before_after.png` | the 11 above and boss_golem | one row per model; left the shipped renders before the rebuild (assets/characters_avatar/<id>/review), middle the rebuilt ones, right the drawn portrait before and after (side_* and boss_golem; boss_raga has none); front and three quarter | rebuild with the builder of 9df5b020 |
| `solid_blocks_before_after.png` | side_acrobat, side_box, side_cat, side_dark, side_dragon, side_general, side_hound, side_lucky, side_shaman (rows in that order) | one row per model; left pair (red bar) the builder they shipped with: the old crossed-ring loft re-wound by sidekick_solid's outward(); right pair (green bar) Model._block_loft; front and three quarter, same camera fit per view; drawn from a scratch build, the shipped files untouched | L28 (orch/leftovers/solid-blocks), 2026-12-21 |
| `boss_golem_before_after.png` | boss_golem | top row (red bar) the old QUAD loft with outward(), bottom row (green bar) the fix; front, three quarter, side; same camera fit per view, 1436 tris both | golem-loft, 2026-12-21 |

boss_golem: the old loft walked each ring's corner points out of order, so every block had chord faces cutting through
it (each facing out, so outward() and the old inward-face check passed them) and the true side faces were missing; the
chamfers stood out as fins. The fix lofts the same points with Model._block_loft: flat sides, same face counts, same
jitter. The chest cracks show a little less of their length after the fix (the plates lie on the jittered new faces).

Rebuild (2026-12-21): every model keeps its face count (boss_raga 7840, side_raga 6864, side_ant 3492, side_curse 5668,
side_dogs 12436, side_fist 4696, side_fox 3132, side_knight 3688, side_pig 2432, side_reaper 6200, side_reindeer 2384,
boss_golem 1436 tris) and the 11 keep every point: only face order, normals and the baked light values change (87 of the 130 part meshes;
OWNER_QUESTIONS' "141 of 272" counts differently). Atlases are unchanged. side_dogs' portrait and head came out byte-identical (its changed blocks are outside the
crop). boss_golem: some chest cracks now sit partly under the flat faces. The crack plates are laid on the jittered
block faces, and the fixed loft's faces differ, so the plates in 10 of 15 parts move a little and part of their length
dips below the surface. Its part boxes moved by up to 0.019 golem units (about 0.16 studs), so `src/late/BossMagePoses.luau`
was re-baked (GolemBind, GolemScale 8.4983 to 8.5078, the golem's track roots and a few
of its in-between rotations by 0.1 degree); her moves are unchanged.

solid_blocks Sidekicks (L28, 2026-12-21): the 9 Sidekicks built through `sidekick_solid.solid_blocks` already call the fixed
`Model.block`; their shipped files predate it. `solid_blocks` no longer re-winds faces (its `outward()` is gone): it keeps
Model.block's winding and asks Model.add for the convex check, so `build_boss_event.py -- check` now fails these 9 on the
old loft (9 of 9 red, about half of each block's faces caught) where outward() used to pass them. Built side by side,
before and after keep every tri and every point in order (side_acrobat 2920, side_box 3744, side_cat 1096, side_dark
4660, side_dragon 5860, side_general 2556, side_hound 8212, side_lucky 2128, side_shaman 2356 tris); 54 of 75 part meshes
change faces. Look for (as boss_golem's cracks): the true sides make each block fuller than the old chords did,
so plates laid on a block's old surface can sit partly under it. side_lucky shows it most: its red collar band and knot
shrink to a thin line and its brown head patch is smaller after the fix; a rebuild would need them lifted. Not rebuilt and not uploaded: that waits on the owner (OWNER_QUESTIONS "Nine more Sidekicks").
