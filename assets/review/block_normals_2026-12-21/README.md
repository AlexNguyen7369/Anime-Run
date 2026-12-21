# Block normals fix: before and after (2026-12-21)

For owner review. docs/BUGS.md sidekick-block-normals; tools/blender/build_boss_event.py (Model.block, Model._block_loft,
Model.add's convex check). Nothing under assets/characters_avatar was rebuilt or replaced and nothing was uploaded;
rebuilding and re-uploading is a separate task.

| File | Model(s) | Layout | Fix |
| --- | --- | --- | --- |
| `block_normals_before_after.png` | boss_raga, side_raga, side_ant, side_curse, side_dogs, side_fist, side_fox, side_knight, side_pig, side_reaper, side_reindeer; boss_golem before only | one row per model; left the old ring order plus recalc_face_normals, right the BLOCK_RING fix; front and three quarter | 249dc5b3 |
| `boss_golem_before_after.png` | boss_golem | top row (red bar) the old QUAD loft with outward(), bottom row (green bar) the fix; front, three quarter, side; same camera fit per view, 1436 tris both | golem-loft, 2026-12-21 |

boss_golem: the old loft walked each ring's corner points out of order, so every block had chord faces cutting through
it (each facing out, so outward() and the old inward-face check passed them) and the true side faces were missing; the
chamfers stood out as fins. The fix lofts the same points with Model._block_loft: flat sides, same face counts, same
jitter. The chest cracks show a little less of their length after the fix (the plates lie on the jittered new faces).
