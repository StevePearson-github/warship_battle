# Cross-device test checklist

Run this against a tagged release, so every device runs the same build. On each device, check that the version in the bottom-right corner of the main menu matches the release.

Record the release under test, then tick each box and note any problems in the issues table at the bottom.

**Release under test:** `v_____`, tested on ____-__-__

## Devices

| Device | OS / version | GPU | Graphics preset used |
|---|---|---|---|
| Mac |  |  |  |
| Windows PC |  |  |  |
| Android phone |  |  |  |

## 1. Single device (run on each)

| Check | Mac | Win | Android |
|---|---|---|---|
| Launches, music plays, the menu fits the screen (nothing clipped) | ☐ | ☐ | ☐ |
| Quick Battle: place by hand, rotate, random, then play to the end | ☐ | ☐ | ☐ |
| All 5 ship pieces visible on your board (including the submarine) | ☐ | ☐ | ☐ |
| Pause (Esc or ❚❚) freezes the game; Resume continues | ☐ | ☐ | ☐ |
| Autopilot: AUTO mid-turn hands over; AUTO again takes back | ☐ | ☐ | ☐ |
| CPU vs CPU (Custom Match): plays itself at 1×/2×/4× | ☐ | ☐ | ☐ |
| Settings: each graphics preset applies without a crash (skip Ultra on old GPUs) | ☐ | ☐ | ☐ |
| Touch only (Android): tap a cell, then FIRE; ROTATE and VIEW buttons | n/a | n/a | ☐ |

## 2. LAN (same Wi-Fi)

For each pair, run it twice so each device takes a turn as host. Mark "found" if the joiner saw the host in the list; otherwise join by IP and mark "IP".

| Host → Join | Connects (found / IP) | Full match, winners agree | No "result disputed" | Autopilot on both ends mid-match |
|---|---|---|---|---|
| Mac → Windows | ☐ | ☐ | ☐ | ☐ |
| Windows → Mac | ☐ | ☐ | ☐ | ☐ |
| Mac → Android | ☐ | ☐ | ☐ | ☐ |
| Android → Mac | ☐ | ☐ | ☐ | ☐ |
| Windows → Android | ☐ | ☐ | ☐ | ☐ |
| Android → Windows | ☐ | ☐ | ☐ | ☐ |

## 3. Online (relay)

Start the relay on the Mac with `cd server && npm start`. On every device, set **Settings ▸ Relay server** to `ws://<mac-ip>:8787`. Host on one device, then enter the room code on the other.

| Host → Join | Room code joins | Full match, winners agree | No "result disputed" |
|---|---|---|---|
| Mac → Windows | ☐ | ☐ | ☐ |
| Windows → Android | ☐ | ☐ | ☐ |
| Android → Mac | ☐ | ☐ | ☐ |

## 4. Network edge cases (any one pair)

| Check | Result |
|---|---|
| Pause on one end: the other end keeps playing, and the pause menu says so | ☐ |
| Drop Wi-Fi for about 10 s mid-match, then restore: the match continues (LAN and relay) | ☐ |
| Drop Wi-Fi for over 60 s: both ends end the match cleanly with a message | ☐ |
| Quit mid-match on one end: the other end returns to the menu with a message | ☐ |
| Rematch from the results screen works on both ends | ☐ |

## Issues found

| # | Devices / mode | What happened | Steps to reproduce |
|---|---|---|---|
| 1 |  |  |  |
