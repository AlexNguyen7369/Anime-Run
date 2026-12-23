# UI feedback spec (design doc 4.33)

Owner rule, 2026-11-04. Every timing, volume, pitch and cue pairing below is a **placeholder**. The cue pairing per moment
lives in `docs/UI_AUDIT.md` (SFX audit; after the bank lands: `docs/AUDIO_SPEC.md` 4) and in the `UiFeedback` table, which must agree.

## 1. Sounds
- **Superseded 2026-12-23 (owner, design doc 4.58):** the sounds below move into one uncapped audio bank
  (`src/shared/AudioBank.luau`, `ServerStorage/AudioBank`), with variants, jitter, voices and ducking. `docs/AUDIO_SPEC.md`
  sections 1-4 rule. The bank landed 2026-12-23: this section is retired history only (ImpactSounds,
  UiSounds and the `HudPressSound` pin are gone; the press tick is `UiPress`).
- `ServerStorage/ImpactSounds`: 5 `Sound`s, slots Tap, Thunk, Crack, Boom, Slash. They ship as Rojo models under
  `assets/sfx/ImpactSounds`, so nothing depends on saving the place. The owner swaps one by editing its id there.
- A server script copies the folder to `ReplicatedStorage/ImpactSounds` at start. Clients only read that copy.
- Extras, at most 4: Chime, Whoosh, Coin, Denied. Same folder and same copy.
- Every sound is free on the Creator Store, about 2 s at most (proposed; measured 2026-11-04 by `TimeLength`: Thunk 0.375, Tap 0.501, Whoosh 0.577, Boom 0.859, Crack 0.864, Coin 0.874, Denied 1.250, Slash 1.323, Chime 1.431), with no official show audio (design doc 5). The UI sound
  ledger is the `Assets` table in `src/shared/UiSounds.luau`: slot, id, creator, name.
- Measured 2026-11-04 (`PlaybackLoudness` peak, which ignores `Sound.Volume`): Crack 826, Slash 499, Boom 467, Tap 341, Thunk 333, Whoosh 98, Coin 81, Denied 58, Chime 11. Cue volumes make up for it: Crack x0.6, Whoosh x2, Coin and Denied x3, Chime x5, from the audit's first values. Nobody has heard them yet.
- `HudPressSound` stays as it is (`RacerMotion`, harness pin): the base tick on every button.

## 2. Cues
- **Superseded in part 2026-12-23 (design doc 4.58):** a cue may own several Sounds (variants and voices,
  `docs/AUDIO_SPEC.md` 3); the group, mute and call-site rules below still hold. The press tick becomes bank key `UiPress`.
- `Client/UiFeedback`: one table, cue name to motion and sound. Call sites use `UiFeedback.Play(cue, gui)`. A moment never
  plays a sound or an impact preset any other way.
- One `Sound` per cue, under `SoundService` in SoundGroup `UiSfx`. Volume is set once at creation; the SOUND toggle silences the
  `UiSfx` group (Volume 0, restored on unmute) and never writes `Sound.Volume` (`Client/SoundMute`, lead 2026-11-30). Pitch may change per play. World Sounds carry `SoundService.WorldSfx` or
  another group so the mute reaches them (BIOME_ENVIRONMENT_SPEC section 6, lead 2026-11-30).
- Each cue plays at most once per 0.05 s (proposed). No hover sound.
- Reduced motion: motion lands at once, sound still plays. SOUND off: every cue is silent.

## 3. Motion presets (in `Client/UiMotion`, design doc 4.20)
- `Slam`: from scale 1.5 to 1 with Back easing, under 0.2 s (proposed).
- `Impact`: Pop, Shake, one flash and one ring from the gui. A roll land leaves out the Shake: Legendary and Mythic shake once, on the figure.
- `Burst`: radial shards and anime speed lines from a point. Never in the roll (ROLL_ANIMATION_SPEC bans speed streaks), nor over a running roll or another open panel (DEFEATED skips it then). It may play over the panel the moment happens in: Daily, Quest, Rebirth, Duel win (owner 2026-11-04).
- `Fly`: coin pieces travel to the counter for a gain and from it for a spend; whatever they reach then pops. The counter is
  Money (the checkpoint bonus too) (owner 2026-11-10: no run bank, pay at each checkpoint). The number itself counts as in 4.20.
- `Fill`: a bar tween, 0.2 s (proposed). The text beside it updates at once.
- Overlay pieces live in one pooled ScreenGui `UiFx`: never `Active`, at most 24 pieces (proposed), Frames with UICorner and
  UIGradient, no new art. Nothing is left behind after a preset ends.
- Under reduced motion these presets show nothing extra and end at rest.

## 4. Limits carried over
Design doc 4.20, 4.27, 4.28; ROLL_ANIMATION_SPEC. Harness values stay: hover 1.035, press 0.97, no hover strokes.

## 5. Page transition (owner 2026-11-17, design doc 4.45; owner reference: summon sheet panel 10)
- `Client/UiTransition`: one reused ScreenGui above the pages. A soft pink wash (frame `Paper`) fades in over 0.22 s
  with up to 22 large plaza petal images drifting and turning through it, holds 0.12 s, and clears over 0.3 s.
  `PanelSwitch` switches the page at `UiTransition.COVER` (full cover), on open and on close. Reduced motion: a 0.15 s
  fade, no petals; the page switches at once. A second call while one runs is ignored. Timings **proposed**.
- Faster pages (owner approved the audit fixes 2026-11-20; replaces 0.22 s above): the wash covers the screen at 0.15 s, so a
  page shows 0.15 s after the press; a closing page hides at once under the full wash (no 0.12 s close fade there).
- Hover 0.12 s, press 0.1 s, panel entrance 0.3 s, tooltip 0.2 s (**proposed**, inside 4.20's ranges).
