# Blender tools

Scripts here run in Blender, mostly headless: `blender -b --python <script> -- <args>`. A script's header says what
it builds and how to call it.

## Checks

`tools/blender/run_checks.sh` runs the headless Blender regression checks below and exits non-zero if any fails. With no `blender`
binary on the PATH it prints `[BLENDER_CHECKS] SKIP` and exits 0; set `BLENDER=/path/to/blender` to pick one. It is
not part of `tools/lune/offline_suite`, because Blender is not always present. Run it after changing
`portrait/render_portrait.py`, `build_boss_event.py` (`Model.block`, `Model.add`) or `world2/export_props.py` (`bake_glb`). Other scripts' `--check` modes
(arena and plaza exports) review build outputs and are not run here.

| Check | Script | What it guards |
| --- | --- | --- |
| `portrait_outline` | `portrait/test_outline.py` | `render_portrait.finish()` inks only pockets closed off from the border; an open gap between close parts stays transparent (docs/BUGS.md portrait-outline-blobs). |
| `boss_event_normals` | `build_boss_event.py -- check` | Every Sidekick and boss-event model builds with no convex solid facing inward (docs/BUGS.md sidekick-block-normals). |
| `w2_vertex_colours` | `world2/color_test.py` | `export_props.bake_glb` writes each kit colour's sRGB bytes to the GLB's `COLOR_0` (each byte within 2 of the hex value), not linear ones, which Roblox draws near-black (docs/BUGS.md w2-dark-props). |

Each check runs as `blender -b --factory-startup --python-exit-code 1 --python ...`, so an uncaught error fails it too.
A new check goes in the `run` list at the bottom of `run_checks.sh` and in this table.
