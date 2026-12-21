# Anime Run

A Roblox idle running simulator. Players roll anime characters (real characters with tweaked names), run a team of
three with stamina against track enemies, and grow through rebirths, Ascension, Sidekicks, Relics and boss events.
It is forked from Idle Vehicle Simulator, with the cars replaced by runners.

The game has two places in one universe:

| Place | Rojo project | Name |
|---|---|---|
| World 1 | `default.project.json` | `AnimeRun` |
| World 2 | `world2.project.json` | `AnimeRunWorld2` |

## Rules first

- `docs/GAME_DESIGN_REQUIREMENTS.md` is the top rule. The feature specs (`docs/*_SPEC.md`) never contradict it.
- Values marked **placeholder**, **proposed** or **open question** are tunable. Everything else is fixed, and only the
  owner changes it (dated in the design doc's change log).
- A new feature is written into the design doc and its spec before any code.
- Open decisions for the owner: `docs/OWNER_QUESTIONS.md`. Known bugs: `docs/BUGS.md`. Task board: `docs/BOARD.md`.
- Session state: `handoff.md` (read it first) and `current_progress.md` (updated after every commit).

## Layout

| Path | What |
|---|---|
| `src/server` | Server scripts and services. The server decides every number. |
| `src/client` | Client UI and views; the client only displays. |
| `src/shared` | Modules both sides use: configs, catalogs, biome themes. |
| `src/first` | The loading screen, which runs before everything else. |
| `src/late` | Data loaded after start: boss arenas and poses. |
| `src/server/ServerTest` | Server test scenarios (Studio harness, most also run offline). |
| `src/client/UiTest` | UI test scenarios (Studio only). |
| `tools/lune` | Offline checks and the offline test suite. |
| `tools/blender` | Blender build, bake, export and check scripts (see `tools/blender/README.md`). |
| `assets` | Source art, models and review sheets. |
| `docs` | Design doc, feature specs, audits and plans. |

## Toolchain

Rojo 7.7, Lune 0.10, StyLua and Selene. Code is `.luau` with tabs and `--!nonstrict`.

```sh
rojo serve default.project.json --port 34881   # World 1
rojo serve world2.project.json --port 34882    # World 2
stylua src
selene src
```

## Tests

Offline, from the repo root:

```sh
lune run tools/lune/offline_suite 1   # World 1
lune run tools/lune/offline_suite 2   # World 2
```

- The suite runs every green server scenario against a pinned floor of passed checks. It also runs StyLua, Selene and
  the standalone checks (`ui_theme_check`, `analytics_check`, `sound_group_check`, `reply_format_check` and others).
- A red is a finding to fix, never a floor to lower. Every scenario not run offline is in `EXCLUDED` with its reason.
- Run one world at a time on a busy machine: the hub scenarios time out under heavy load and pass alone.
- One scenario: `lune run tools/lune/server_scenarios <1|2> Scenarios.<name>`. Some need `FRAMES=1` or
  `SIGNALS=deferred` (see the scenario's row in `offline_suite.luau`).
- `lune run tools/lune/registration_check` lists scenarios and client scripts that no test covers.
- `tools/blender/run_checks.sh` runs the Blender regression checks (it skips when Blender is not installed).

In Studio (Play mode), on the server:

- Server scenarios: set the ReplicatedStorage attribute `ServerTestOnly` to a comma list (or nil for all), then toggle
  `ServerTestRun`. The result is in the `ServerTestResult` attribute and `[SERVERTEST]` log lines.
- UI scenarios: set the ReplicatedStorage attribute `UiTestScenario` to a scenario name. Results print as `[UITEST]`
  lines on the client. Setting `UiTestRun` runs them all.
- Tests run on an isolated save (`SaveIsolated`), never on a real player's data.

## Branches and merging

- Work happens on feature branches (`feature/alex/<name>`) and task branches (`orch/<goal>/<task>`).
- Nothing is committed to `main` directly. A change reaches `main` only through a pull request that a fresh reviewer
  approved and the owner approves.
- Commit messages end with the co-author trailer; after each commit, `current_progress.md` gets its entry.
