# Warship Battle: notes for Claude

A 3D electronic naval grid game (classic 10×10 rules) in **Godot 4.7 / GDScript**, with a Node/TypeScript relay server. Targets are macOS, Windows and Android. See `README.md` for modes, controls and layout.

## Git workflow (mandatory)

- **Never commit or push directly to `main` (or `master`).** The initial import was the only direct push.
- All work goes on a feature branch (`feature/<short-name>`, `fix/<short-name>`) and reaches `main` through a pull request on GitHub (`StevePearson-github/warship_battle`, private).
- Don't merge PRs yourself unless Steve explicitly asks. Don't force-push shared branches.
- Commit only when Steve asks. Never commit logs, builds (`build/`), `.godot/`, or secrets/keystores.

## Commands

```sh
godot --path game                                              # run the game
godot --headless --path game -s res://tests/run_tests.gd       # unit/integration tests (must pass)
godot --headless --path game -s res://tools/soak.gd -- 250     # AI-vs-AI soak
cd server && npm test                                          # relay server tests
godot --headless --path game --export-debug "macOS|Windows|Android"   # builds -> build/
```

Debug flags (after `--`):
- `--autoplay`, `--quickplay`
- `--bot-human`
- `--fast`
- `--bench <secs>`, which prints avg fps and worst frame time then quits (add `--resolution 3024x1898` before the `--` for realistic numbers)
- `--exit-after-match`
- `--capture <dir> <secs>`, which saves screenshots for visual checks
- `--host-lan` / `--join-lan IP`
- `--host-relay` / `--join-relay CODE`

## Architecture essentials

- **Logic is separate from presentation.**
  - `core/`, `ai/`, `seats/` and `match/` have no rendering and run headless.
  - `MatchController` drives two `Seat`s (LocalHuman, AI, Network), and awaits `presenter.play_shot()` after each shot.
- **Network play needs no trusted server.**
  - The relay and LAN only forward messages.
  - Fairness comes from commit/reveal (`core/commit_reveal.gd`) plus an audit at match end.
  - Protocol changes must stay compatible on both ends and keep `NetTransport.PROTOCOL_VERSION` in sync.
- **Autopilot** lives in `LocalHumanSeat` (`set_autopilot`). It's invisible to the controller and to network peers.
- **Generated assets.**
  - The scripts in `art/` (Blender, audio, textures) are the source of truth. Regenerate assets from them; don't hand-edit the GLB/WAV output.

## Gotchas learned the hard way

- **Pause:**
  - Gameplay nodes are `PROCESS_MODE_PAUSABLE`; the app root, menus and networking are `ALWAYS`.
  - Gameplay timers must use `get_tree().create_timer(t, false)`. The default `true` keeps running while paused.
- **HUD anchoring:**
  - Position edge-anchored controls with `UITheme.pin(control, preset, offset)`.
  - Setting `.position` on a right- or bottom-anchored control pushes it off-screen.
- **Blender pieces:**
  - Call `C.apply_transform(obj)` after joining parts, before any vertex edits. Otherwise the object keeps the first part's origin; this once put the submarine piece 1.2 m under the table.
  - `tests/test_assets.gd` guards against this.
- **Seat signals:** an answer emitted before the seat starts awaiting it is lost. Use `call_deferred` when answering synchronously.
- **Verify visual changes:** after any visual or HUD change, capture screenshots with `--capture` and look at them, not just the tests.
- **macOS stops rendering covered windows.**
  - If the game window is hidden behind others, captures repeat a stale frame and FPS readings drop to 0.
  - That isn't a game bug. Check that frames differ before trusting a capture or a benchmark.
- **Graphics quality:**
  - Ultra can hang old GPUs; Steve's GTX 960 PC hard-froze on it.
  - A quality-presets rework is pending.
