# Camera Spec

Rule source: `docs/GAME_DESIGN_REQUIREMENTS.md` section 4.12 (owner request 2026-10-31).

## 1. Track camera
- When: the local player is racing (`AutoRacing`), the camera follows the visible runner (WORLD_REDESIGN_SPEC 2), the
  runner is moving (`RunSpeed` > 0 on a route) and the camera is the default `Custom` camera.
- What: each frame the camera yaw turns toward the runner's travel direction (the path tangent the runner faces,
  `PathDriver.PoseAt`), by an exponential lerp: `yaw += wrap(target - yaw) x (1 - exp(-RATE x dt))`. The camera
  rotates about its focus, so the player's zoom distance is kept.
- `RATE = 4` per second (placeholder). Pitch: the player's own (no forced pitch, placeholder). Distance: the player's
  own zoom (no forced distance, placeholder).
- The player may drag the yaw; it eases back to the travel direction.
- Stopped runner, held duel start, race end, respawn: nothing is forced; the regular camera carries on from where it is.
- Join (owner 2026-11-30): on joining either world the camera starts behind the player facing Race Start; respawns keep the
  regular camera. `SpawnArea.JOIN_CAMERA` (Back 12.5, Up 5, Head 7.0 since 2026-12-01 (owner, option A, design doc 4.43 "Sakura Dojo Hub" item 9: keeps the World Portal whole at its new spot; that spot replaced 2026-12-02 by item 12: the World Portal stands ahead-left, out of the join view, so the join view no longer has to show it whole; Head 7.0 is not changed by that; replaced again 2026-12-02 by item 13 (owner, "keep in view"): the World Portal stands on the Boss Gate's old spot, world (-13.88, 111.14), whole in the join view at Head 7.0, `docs/WORLD_REDESIGN_SPEC.md` 4.5 "Remodel draft 4"), was 5.5, before that 4.5 until the hub layout H1 of 2026-11-30 moved the World Portal to the right, `docs/WORLD_REDESIGN_SPEC.md` 4.4: studs behind the walk spawn along the path, over its
  root, and the look-at point over the terrace top) **proposed**. Code: `Client/JoinCamera`, `SpawnArea.JoinCamera`. The join
  frame is re-tuned at the Sakura Dojo Hub's Blender draft (design doc 4.43 "Sakura Dojo Hub"; `docs/WORLD_REDESIGN_SPEC.md` 4.5): the pagoda gate,
  the terraces and the carpet replace the torii, the path and the deck; the rule (behind the player, facing Race Start) stays.
- Outside races: the regular camera (placeholder). No runner moves outside a race; the avatar walks freely.
- TOP-DOWN VIEW on: top-down wins while both are on (it owns the camera as `Scriptable`).
- Code: `Client/RunnerView` render step (before the default camera), no second camera controller.

## 2. Setting
- Settings row TRACK CAMERA, ON / OFF pill like the other rows, below TOP-DOWN VIEW; the panel grows one row.
- Stored as the LocalPlayer attribute `TrackCamera`, session-local like `TopDownView` and `ReduceEffects` (not saved).
  Unset = ON (default ON, placeholder).
