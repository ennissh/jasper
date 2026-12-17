# Jasper

**A home-grown Alexa replacement that doesn't suck: a "hey Jasper" podcast and audiobook player for kids' rooms.**

Jasper runs on a Raspberry Pi Zero 2 W in a 3D-printed case. It plays only the podcasts and audiobooks a parent approved. It confirms before playing anything and goes to sleep on school nights. Speech recognition and language understanding run on your own LAN server through Ollama, so nothing goes to the cloud.

See the **[architecture diagram](docs/architecture.html)**. Download it and open it in a browser; GitHub doesn't render HTML pages.

## Features (v1)

- **"Hey Jasper, play …"**: reads the match back and plays only after a **"yes"** (or the ▶ button).
- **List and search:** "list audiobooks", "list new podcasts", "search dragons", read 5 at a time.
- **Six physical buttons:** ▶ Play · ⏸ Pause (hold = stop) · ⏭ Next · ⟲ Restart · 🔉 / 🔊 Volume, plus a status light.
- **School-night blackout:** 9 pm–6 am Sun–Thu, 11 pm–6 am Fri–Sat (per-unit configurable), with a 5-minute warning, fade-out and saved position. It stays locked until the clock is verified.
- **Parent override:** `sudo jasper unlock --hours 24`.
- **Curated content:** podcasts from the RSS feeds you list, downloaded overnight to your NAS. Audiobooks from SMB folders you choose.
- **Private:** audio is never stored. Text transcripts are kept 7 days. Speech-to-text and the LLM run on Ollama on your LAN.
- **Self-updating:** only installs hardware-verified releases, and rolls back automatically.

## Hardware

Each unit uses a Pi Zero 2 W, 2× INMP441 I2S mics, a MAX98357A 3 W amp, a 40 mm speaker, six 24 mm arcade buttons, an RGB LED and a PLA wedge case. See **[BUILD.md](BUILD.md)** for the parts list, printing, wiring, assembly and network setup.

## Quick start

1. Do the one-time home setup ([BUILD.md §7](BUILD.md#7-one-time-home-setup-do-once-not-per-unit)): UniFi rules, the NAS `jasper` user, and the Ollama models on mindseye.
2. Print and assemble a unit ([BUILD.md §2–3, §8](BUILD.md)).
3. Flash **Raspberry Pi OS Lite (64-bit)** with SSH key login and the kids' Wi-Fi.
4. On the Pi:
   ```bash
   curl -fsSLO https://github.com/ennissh/jasper/releases/latest/download/install.sh
   less install.sh
   sudo bash install.sh
   ```

## Commands

| Command | What it does |
|---|---|
| `jasper status` | Current state, schedule, override, next change, version |
| `sudo jasper unlock --hours N` | Override the blackout (default 24, max 72) |
| `sudo jasper lock` | End an override |
| `sudo jasper config check` | Validate `/etc/jasper/jasper.yaml` (shows the bad line) |
| `sudo jasper reload` | Apply config changes |
| `jasper log` | Last 7 days of transcripts and decisions |
| `sudo jasper hwtest` | Hardware self-test |

## Configuration

`/etc/jasper/jasper.yaml` (per unit) and `/etc/jasper/secrets.env` (root-only). See [`config/jasper.example.yaml`](config/jasper.example.yaml) and [PLAN.md Appendix A](PLAN.md#appendix-a--jasperyaml-schema-sketch).

## Development

- Python 3.13, asyncio, ruff, mypy --strict, pytest (≥ 85 % coverage).
- All hardware and network access sits behind fakes, so `pytest` runs anywhere.
- CI covers lint, types, tests, recorded-audio end-to-end tests, `install.sh` under arm64 emulation and the case render. A bench Pi runs real-hardware tests before any release is marked hardware-verified.
- Read [CLAUDE.md](CLAUDE.md) and [PLAN.md](PLAN.md) before contributing.

```bash
python3.13 -m venv .venv && . .venv/bin/activate
pip install -e '.[dev]'
pytest
```

## License

MIT
