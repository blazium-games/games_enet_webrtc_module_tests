# Blazium Engine games_enet_webrtc Module Tests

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
