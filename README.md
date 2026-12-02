# Warship Battle

A 3D electronic naval grid game built in Godot 4. Classic rules: a 10×10 grid and a 5-ship fleet (5/4/3/3/2). Players call shots, and pegs mark hits (red) and misses (white). It's played on a tabletop "electronic command unit", and every strike cuts to a cinematic ocean camera feed.

![Mid-battle on the tabletop command unit](docs/screenshots/tabletop.jpg)

| Strike cam | Incoming fire | Targeting |
|---|---|---|
| ![A cruiser is lost at dusk in the ocean cutaway](docs/screenshots/strike-cam.jpg) | ![An enemy hit on a battleship under overcast skies](docs/screenshots/incoming.jpg) | ![The target grid with sunk enemy ships marked](docs/screenshots/targeting.jpg) |

## Install

Download the latest build from the [Releases page](https://github.com/StevePearson-github/warship_battle/releases/latest). Every release has the same four files, with the version in the name.

**Windows**
- Download `WarshipBattle-<version>-windows.exe` and double-click it. It's a single stand-alone file with nothing to install.

**macOS** (Apple Silicon and Intel)
- Download `WarshipBattle-<version>-macos.zip`, unzip it, and run **Warship Battle.app** from anywhere. Drag it to Applications if you want to keep it.

**Android**
- Download `WarshipBattle-<version>-android.apk` on the phone and open it, allowing installs from unknown sources when prompted. New versions install over old ones.

The builds are not code-signed by a registered developer, so your OS warns you the first time:
- **Windows:** if SmartScreen says "Windows protected your PC", click **More info**, then **Run anyway**.
- **macOS:** if the app is blocked, open **System Settings ▸ Privacy & Security** and click **Open Anyway** next to Warship Battle (older macOS versions: right-click the app and choose **Open**). If it is still blocked, run `xattr -dr com.apple.quarantine "Warship Battle.app"` in Terminal from the folder that holds it.

To check a download, compare its SHA-256 with `SHA256SUMS.txt` from the same release. The version number is shown in the bottom-right corner of the main menu.

**Playing with others:** LAN play works straight away: one player hosts and the other joins from the same Wi-Fi or network, with no server needed. Online play across the internet needs a relay server; see [Run from source](#run-from-source) to host your own, then set **Settings ▸ Relay server** on every device.

Settings are saved per user: `~/Library/Application Support/Godot/app_userdata/Warship Battle` on macOS and `%APPDATA%\Godot\app_userdata\Warship Battle` on Windows.

## Run from source

Requires [Godot](https://godotengine.org) 4.7+ for the game, and Node 20+ or Docker for the relay server.

```sh
# game (Godot 4.7+)
godot --path game                 # or open game/project.godot in the editor

# relay server for online play
cd server && npm install && npm run build && npm start     # ws://0.0.0.0:8787, GET /health
# or: docker build -t warship-relay server && docker run -p 8787:8787 warship-relay
```

To play online, both players set **Settings ▸ Relay server** to the server URL (for example `ws://your-host:8787`; put it behind a TLS proxy and use `wss://` for internet play). LAN play needs no server: it uses UDP port 24681 for discovery and ENet on 24680.

## Modes

- **Quick Battle**: you against a Normal CPU.
- **Custom Match**: each seat can be a Human or a CPU (Easy/Normal/Hard).
  - Two humans gives pass-and-play with a privacy curtain between turns.
  - Two CPUs gives spectator mode, with 1×/2×/4× sim speed.
- **Play Online**: host a game and get a 4-character code, or join with a code. Your seat can be you or your CPU.
- **LAN**: host, or join a host found automatically (or by IP).

**Autopilot:** in any match, including online and LAN, you can hand your side to the computer and take it back at any time. Use **AUTO**, press **A**, or set Off/Easy/Normal/Hard in the pause menu. Your opponent's game is unaffected, and fair-play checks still apply.

## Controls

| Action | Mouse / keyboard | Touch |
|---|---|---|
| Place ship | Click grid, right-click / R / wheel to rotate, Space for random | Tap, then the ROTATE button |
| Move ship | Click a placed ship (or its button) | Same |
| Fire | Click a cell on the upper grid; or arrow keys + Enter | Tap a cell, then FIRE |
| Autopilot (CPU plays your side) | A (or the AUTO button; difficulty in the pause menu) | AUTO |
| Camera | Tab (or the VIEW button) | VIEW |
| Pause | Esc | ❚❚ |
| Fullscreen | F11 | n/a |

## Fair play online

The relay only forwards messages. Before the first shot, each client sends a SHA-256 commitment of its fleet plus a random salt. At game end both clients reveal their fleets, and each one replays every reported result against the revealed layout. A mismatch shows a "result disputed" warning on the results screen. See `game/core/commit_reveal.gd`.

## Layout

```
game/        Godot project
  core/      rules, board, shot results, knowledge, commit/reveal, settings (no rendering)
  ai/        Easy (random-ish), Normal (hunt/target + parity), Hard (probability density)
  seats/     Seat interface: LocalHumanSeat, AISeat, NetworkSeat
  match/     MatchController: turn loop over two seats; presenter is awaited per shot
  net/       NetTransport, RelayTransport (WebSocket), LanTransport (ENet), LanDiscovery, NetSession
  presentation/  Arena (tabletop), BoardView, OceanView (cut-away), FX, CameraDirector, AudioDirector, MatchPresenter
  ui/        main flow + menus, HUD, theme
  assets/    models (generated), shaders, textures, audio (generated)
  tests/     headless test runner + tests
  tools/     soak test, screenshot tools
art/         asset generators (sources of truth for generated assets)
  blender/   warships.py, case.py (blender -b -P ...), preview.py
  audio/     gen_audio.py (numpy/scipy synthesis + macOS `say` voice)
  textures/  gen_textures.py
server/      Node/TypeScript relay (rooms, resume tokens, rate limits) + vitest tests + Dockerfile
```

## Regenerating assets

```sh
blender -b -P art/blender/warships.py          # warship_*.glb + piece_*.glb
blender -b -P art/blender/case.py              # game_case.glb, peg.glb, missile.glb
python3 art/audio/gen_audio.py [sfx|music|voice]
python3 art/textures/gen_textures.py
```

All art and audio is generated procedurally by these scripts. There are no third-party assets.

## Releases

Tagged versions are built by CI and published as [GitHub Releases](https://github.com/StevePearson-github/warship_battle/releases). Each release has a Windows `.exe`, an Android `.apk`, a macOS `.zip` and `SHA256SUMS.txt`.

```sh
git checkout main && git pull
git tag v0.2.0 && git push origin v0.2.0      # CI builds and publishes the release
```

- **Tags:** must be `vX.Y.Z`, or `vX.Y.Z-suffix` such as `v0.3.0-rc.1`.
- **Version stamping:** the tag's version goes into the game (shown in the main menu) and into each platform's metadata. The build number is the CI run number, which always increases, so Android installs upgrade in place.
- **Build types:** tagged builds use release templates. Other CI runs produce debug builds, labelled after the latest release (for example `0.2.0+dev.45.abc1234`), as run artifacts that last 14 days.
- **Pre-release:** versions below 1.0 and suffixed versions are marked as pre-releases.
- **Testing:** use the [cross-device checklist](docs/TESTING.md) on each release.

## Building

Export presets for macOS, Windows and Android are in `game/export_presets.cfg`. Builds go to `build/`, which git ignores.

```sh
cd game
godot --headless --path . --export-debug macOS      # build/macos/WarshipBattle.zip (universal, ad-hoc signed)
godot --headless --path . --export-debug Windows    # build/windows/WarshipBattle.exe (x86_64, pck embedded)
godot --headless --path . --export-debug Android    # build/android/WarshipBattle.apk (arm64, debug-signed)
```

One-time setup:
- Godot 4.7.2 export templates, in `~/Library/Application Support/Godot/export_templates/4.7.2.stable/`.
- For Android, set Godot's editor settings to the Android SDK (`/opt/homebrew/share/android-commandlinetools`) and JDK 17 (Temurin).
- Android also needs a debug keystore at `~/Library/Application Support/Godot/keystores/debug.keystore`, with store password and key password `android` and alias `androiddebugkey`.

Install on Android with `adb install -r build/android/WarshipBattle.apk`, or copy the APK to the phone.

## Tests and verification

```sh
godot --headless --path game -s res://tests/run_tests.gd            # unit + loopback network tests
godot --headless --path game -s res://tools/soak.gd -- 250          # AI-vs-AI soak, win-rate ranking
cd server && npm test                                               # relay tests
```

Debug flags (after `--`) for scripted runs:
- `--autoplay`, `--quickplay`
- `--bot-human` (drives the human seat automatically)
- `--fast`
- `--exit-after-match`
- `--capture <dir> <secs>`
- `--host-relay` / `--join-relay CODE`
- `--host-lan` / `--join-lan IP`
- `--ai`

## License

The code is released under the [MIT License](LICENSE).
