# Blazium Engine games_enet_webrtc Module Tests

<p align="center"><img src=".github/readme/card.png" width="100%" alt="ENet over WebRTC module tests for Blazium Engine"></p>

**ENet over WebRTC:** Runs a Blazium lobby session that carries ENet traffic over WebRTC data channels, with a signalling client.

Main classes: `WebRTCEnetSession`, `SignalClient`.

## Watch it run

<a href="https://github.com/blazium-games/blazium-assets/blob/main/Marketing/Videos/modules/module-games-enet-webrtc-walkthrough.mp4"><img src=".github/readme/results.png" width="100%" alt="The ENet over WebRTC tests running on Blazium 0.9.83"></a>

Recorded on 2026-12-19 with the released Blazium 0.9.83 editor for Windows (Godot 4.8 line): **The smoke test reported errors.** [Watch the walkthrough](https://github.com/blazium-games/blazium-assets/blob/main/Marketing/Videos/modules/module-games-enet-webrtc-walkthrough.mp4) (23 s). It shows the test files, the code of one test and the real run, with nothing typed by hand.

> **Known issue:** The module is off by default, so on the released 0.9.83 editor `run_tests.gd` stops at parse time because `SignalClient` is not declared. Build Blazium with `module_games_enet_webrtc_enabled=yes` to run these tests.

Run the same tests yourself from this folder. The [Blazium CLI](https://blazium.app/download/cli) downloads the exact editor version and gives you its path, so you test on the same build as the recording:

```bash
blazium-cli install 0.9.83
"$(blazium-cli editors path 0.9.83)" --headless --path . -s run_tests.gd
```

In PowerShell:

```powershell
blazium-cli install 0.9.83
& (blazium-cli editors path 0.9.83) --headless --path . -s run_tests.gd
```

To try another build, install it by version number (`blazium-cli install <version>`) and pass that number to `editors path`. `blazium-cli editors` lists what you have installed.

This repository contains tests and an example project that validate the
`games_enet_webrtc` module in the [Blazium Engine](https://github.com/blazium-games/blazium).

Companion services:

- [blazium-signal](https://github.com/blazium-games/blazium-signal)
- [blazium-turn](https://github.com/blazium-games/blazium-turn)

## Requirements

- A Blazium editor built with `module_games_enet_webrtc_enabled=yes` (default).
- Optional live loop: a local [blazium-signal](https://github.com/blazium-games/blazium-signal) in open mode.

Set `BLAZIUM_BIN` to the editor executable, or put `blazium` on `PATH`.

## Running the Tests

Class presence only (no signal server):

```bash
blazium --headless --path . -s run_tests.gd
```

Live tests (requires signal on `ws://127.0.0.1:8080`):

```text
go run ./cmd/signal
```

Run that from a checkout of [blazium-signal](https://github.com/blazium-games/blazium-signal), then:

```text
set SIGNAL_LIVE=1
blazium --headless --path . -s run_tests.gd
```

Or use the helper scripts (they set `SIGNAL_LIVE=1`):

```text
powershell -File scripts/run_module_tests.ps1
# or
./scripts/run_module_tests.sh
```

Live coverage includes room create/join, fake addresses `10.66.0.1` / `10.66.0.2`, tags, kick/seal/password/hidden rooms, HTTP health/readyz/metrics/ICE/rooms, ENet over the WSS relay (`set_force_relay(true)` — no webrtc-native required), star topology, and error cases.

## Docker

Clone the three repositories as siblings, then start signal and TURN from this folder:

```text
parent/
  blazium-signal/
  blazium-turn/
  games_enet_webrtc_module_tests/
```

```text
docker compose up --build
powershell -File scripts/run_module_tests.ps1
```

## Interactive scene

Open the project in the Blazium editor and use Host / Join / List / Leave on the main scene.

## License

MIT — see [LICENSE](LICENSE).
