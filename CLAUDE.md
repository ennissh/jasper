# CLAUDE.md — Jasper

Guidance for Claude Code working in this repository. Read this file, then `PLAN.md` (milestones and acceptance criteria), `BUILD.md` (hardware, wiring, install flow) and `docs/architecture.html` (system diagram) before writing code.

## What Jasper is

Jasper is a self-contained "hey Jasper" voice player for kids' bedrooms. It runs on a **Raspberry Pi Zero 2 W (512 MB RAM)** and plays only parent-approved podcasts and audiobooks. It enforces a school-night blackout that a kid can't bypass. There is **no hub and no Docker**. Each unit runs on its own and reaches only:
- **Ollama on `mindseye`** (LAN, `:11434`): speech-to-text with a Gemma 4 audio model, plus an LLM fallback that turns odd phrasings into intent JSON.
- **An SMB share on the NAS**: audiobooks (read-only) and a podcast download folder (read/write).
- **The internet**, only for RSS downloads, NTP and GitHub releases.

The owner (Shawn) installs a unit by flashing Raspberry Pi OS Lite 64-bit and running `install.sh`. Everything else must be built, tested in GitHub Actions and released by you.

## Agreed design — do not change without asking

These were settled in a design review. If something here turns out to be infeasible, stop and report with evidence; don't quietly substitute.

1. **Wake word on device:** openWakeWord with a custom "hey Jasper" model. "hey_jarvis" is the dev fallback. A training script runs on mindseye.
2. **Speech-to-text:** after the wake word, record until silence or 6 s, then send the WAV to Ollama (Gemma 4 audio model, set in config). Never store audio on disk. Hold it in memory only.
3. **Understanding:** deterministic grammar plus fuzzy title matching first. The Ollama LLM is a fallback that must return **structured JSON validated against a schema**. Its text is never spoken directly. **v1 is commands only:** no open Q&A, trivia or Wikipedia.
4. **Confirmation:** before anything plays, Jasper reads back the match ("…Is this what you want to play?"). Only a clear "yes" or the ▶ button starts playback. "No" offers the next 2 matches. 8 s of silence cancels.
5. **Commands:** play <title>, list audiobooks/podcasts (5 at a time, "Want more?"), search <keyword> (titles, authors, series, show names, episode titles; numbered, "Say a number to play"), plus the playback verbs pause, stop, next, restart and volume.
6. **Buttons (GPIO, BCM):**
   - ▶ Play = 5 (also confirms)
   - ⏸ Pause/Stop = 6 (tap = pause; hold 2 s = stop and save position)
   - ⏭ Next = 17
   - ⟲ Restart = 22
   - 🔉 Vol− = 23
   - 🔊 Vol+ = 24 (never above the profile's volume cap)

   Plus an RGB status LED (R 12, G 13, B 26) showing: idle, listening, thinking, waiting-for-time and asleep.
7. **Audio hardware:** the `googlevoicehat-soundcard` overlay with 2× INMP441 I2S mics and a MAX98357A amp (I2S on GPIO 18/19/20/21).
8. **Spoken replies:** Piper TTS on the device. Fixed prompts are pre-rendered at install. Titles are synthesized live.
9. **Playback:** mpv controlled over JSON IPC, streaming from the SMB automount with about 60 s of cache. Positions are saved for resume.
10. **Schedule:**
    - Blackout 21:00–06:00 on Sun–Thu nights and 23:00–06:00 on Fri–Sat nights, as a shared default with per-unit overrides.
    - A 5-minute warning, then fade, stop and save the position.
    - During blackout: one "Jasper's asleep until 6 am" reply (then ignore the wake word for 10 min), all buttons inactive, and the LED shows asleep.
11. **Time gate:** no RTC. On start, do nothing (no listening, playback or buttons) until chrony reports a synchronized clock. Sources: the UDM Pro first, then `pool.ntp.org`. Retry every 30 s forever. **Fail closed.**
12. **Override:**
    - `jasper unlock --hours N` (default 24, max 72), `jasper lock` and `jasper status`
    - root over SSH only
    - persisted, so it survives a reboot
13. **Config:**
    - `/etc/jasper/jasper.yaml` per unit: feeds, SMB paths, schedule, volume, models and the Ollama URL
    - `/etc/jasper/secrets.env` (root:root 0600) holds the SMB password
    - `jasper config check` points to the exact bad line; `jasper reload` applies changes without a reboot
14. **Podcasts:**
    - Each unit downloads its own feeds into the shared SMB folder: write to `.part`, then atomic rename, skipping existing episodes.
    - A systemd timer runs inside 02:00–05:00 with a per-unit offset derived from the hostname.
    - No episode limits or keyword blocklists in v1.
15. **Privacy:** audio is never written to disk. Text transcripts and decisions are kept 7 days in `state.db`, viewable with `jasper log`.
16. **Updates:**
    - `jasper-update.timer` runs at 03:00 and installs only releases tagged as **hardware-verified**.
    - It health-checks after install and rolls back automatically on failure.
17. **OS and runtime:**
    - Raspberry Pi OS Lite 64-bit (Debian Trixie), using the **system Python 3.13** in a venv at `/opt/jasper/venv`
    - systemd units; runs as a dedicated `jasper` user
    - no Docker anywhere

## Hard constraints

- **Memory budget:** the whole Jasper process tree must stay under **~300 MB RSS** during playback with the wake word active, measured on a real Pi Zero 2 W. Load models once. No torch on the device.
- **Startup:** from service start to "listening", ≤ 20 s once time is synced.
- **Latency target:** from the end of speech to the start of the read-back, ≤ 3 s typical over the LAN.
- **The unit must keep working when mindseye is down:** buttons, playback, schedule and the time gate all still work. Voice returns the pre-rendered "I can't reach my brain right now."
- **Security:**
  - Never use `shell=True`; never `eval` model output.
  - Validate every LLM response against a JSON schema and treat it as untrusted.
  - Secrets come only from `secrets.env`, never from git, logs or `jasper status` output.
  - The `jasper` service user can't read `secrets.env`. A root-owned mount unit uses the credentials file.
  - SSH hardening is out of scope for code, but `install.sh` must not weaken it.
- **Kid-proofing:** nothing a kid can do with voice or buttons may change the schedule, config, volume cap or content list.

## Repository layout (target)

```
install.sh                    # the only thing Shawn runs on a Pi
pyproject.toml                # package "jasper", console script "jasper"
src/jasper/
  app.py                      # asyncio main, wiring, state machine
  config.py  schema/          # pydantic models + JSON schema, line-accurate errors
  timegate.py                 # chrony sync gate (fail closed)
  schedule.py                # blackout + override logic (pure, injectable clock)
  audio/  capture.py  wake.py  vad.py  playback.py (mpv IPC)  tts.py (Piper)
  speech/ stt.py (Ollama audio)  intent.py (grammar + fuzzy)  llm.py (fallback, schema)
  dialog/ confirm.py  listing.py  search.py
  library/ index.py (SMB scan, metadata)  positions.py
  hw/ buttons.py  led.py      # gpiozero, with fakes for tests
  podcasts/ fetcher.py
  update/ updater.py
  state.py                    # SQLite: positions, overrides, transcripts (7-day TTL)
  cli.py                      # status/unlock/lock/config check/reload/log/hwtest
systemd/                      # jasper.service, jasper-podcasts.{service,timer}, jasper-update.{service,timer}, mount units
config/jasper.example.yaml  config/secrets.example.env
tests/ unit/  integration/  fixtures/audio/  install/  hil/
tools/wakeword/train.sh       # run on mindseye, outputs models/hey_jasper.onnx
hardware/case/                # OpenSCAD + STLs (already done)
docs/architecture.html  BUILD.md  PLAN.md
.github/workflows/ ci.yml  hil.yml  release.yml
```

## Engineering rules

- **Python 3.13**, `asyncio`, type hints everywhere. **ruff** (lint + format) and **mypy --strict** on `src/`.
- **Every hardware or network boundary sits behind an interface with a fake:** clock, chrony, GPIO, ALSA capture, wake detector, Ollama, mpv, Piper and the filesystem/SMB. All business logic is pure and unit-tested with fakes. No test may need real hardware or the network unless it is marked `hil` or `network`.
- **Time is injected.** Never call `datetime.now()` outside the clock adapter. The schedule tests must cover DST transitions, midnight, the Thu→Fri and Sat→Sun boundaries, overrides that cross blackout edges, and reboot persistence.
- **Ollama tests** use recorded fixtures (`tests/fixtures/ollama/*.json`) plus a fake HTTP server. Also cover malformed, slow and failing responses.
- **End-to-end tests** feed WAV fixtures (`tests/fixtures/audio/`: "hey jarvis/jasper, play …", "yes", "no", silence, noise) through capture → wake → VAD → STT (faked) → intent → confirm → player (faked).
- **Coverage gate: ≥ 85 %** line coverage on `src/jasper`, enforced in CI.
- **install.sh:**
  - `set -euo pipefail` and shellcheck-clean
  - idempotent; keeps existing config
  - never `curl | bash` inside itself
  - installs a **tagged release** verified with its SHA256 from the release assets
- **Logging:** structured logs to journald. Never log secrets or audio. Transcripts go to `state.db` only.
- **Dependencies:** prefer stdlib and small, well-maintained packages with aarch64 wheels for Python 3.13 (verify before adding). Pin versions with hashes in a lock file.
- **Commits:** conventional commits. One milestone per PR. Keep `main` green.

## CI/CD (GitHub Actions)

- `ci.yml` (on PR and push):
  - ruff, mypy, pytest with coverage ≥ 85 %, shellcheck, yaml lint
  - the config schema check against `config/jasper.example.yaml`
  - an **install test**: run `install.sh` in an arm64 Debian Trixie / Raspberry Pi OS environment under QEMU with hardware steps stubbed (`JASPER_FAKE_HW=1`), then assert the services, files and permissions
  - an OpenSCAD render check of `hardware/case/jasper_case.scad`
- `hil.yml`: runs **only** on `workflow_dispatch` and on release-candidate tags (`v*-rc*`) from `main`, on the self-hosted runner labeled `jasper-bench`. It runs `pytest -m hil` (real mic levels, button presses prompted via a GPIO jig or manual-confirm timeout, speaker loopback, memory budget, latency). **Never run self-hosted jobs on `pull_request`.** The repo is public, so fork PRs must not reach the bench Pi.
- `release.yml`: on a `v*` tag whose RC passed HIL, build the wheel and sdist, attach `install.sh` and `SHA256SUMS`, and mark the release **hardware-verified**. Units' auto-update only accepts releases with that marker.

## Definition of done (per milestone)

- Its acceptance criteria in `PLAN.md` are met, with tests.
- CI is green, coverage ≥ 85 %, no new mypy or ruff findings.
- Docs are updated (README command list, BUILD.md if hardware or setup changed, PLAN.md status).
- No TODOs that weaken a hard constraint.

## When to stop and ask Shawn

- A feasibility spike fails, e.g. Ollama audio on mindseye, openWakeWord or Piper on a Pi Zero 2 W with Python 3.13, the RAM budget, or duplex audio on the overlay.
- Any change to the agreed design above.
- Anything requiring a credential, a GitHub setting (runner registration, branch protection, secrets) or physical action at the bench Pi.
