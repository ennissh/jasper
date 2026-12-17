# PLAN.md — Jasper v1

Milestones run in order and each one is a PR. Every milestone lists **acceptance criteria (AC)**, which are the tests that must exist and pass. Status: ☐ not started · ◐ in progress · ☑ done.

---

## Phase 0 — Feasibility spikes (do first, report results before Phase 1)

These answer the questions the whole design depends on. Each spike produces a short note in `docs/spikes/<name>.md` with commands, measurements and a go/no-go verdict. **Stop and report to Shawn if any is a no-go.**

| ID | Question | How | Go criteria |
|---|---|---|---|
| S1 | Does the `googlevoicehat-soundcard` overlay give **simultaneous** capture (2× INMP441) and playback (MAX98357A) on the Pi Zero 2 W? | On the bench Pi: `arecord -D … -c 2 -r 16000` while `aplay` plays | Both work at the same time; clean stereo capture; no xruns over 10 min |
| S2 | Does Ollama on mindseye transcribe a WAV with a Gemma 4 audio model? | Check the Ollama version (audio input needs v0.20 or later); POST a 16 kHz mono WAV using the documented audio input | Correct transcript; p50 latency ≤ 1.5 s for a 3 s clip |
| S3 | Does openWakeWord run on a Pi Zero 2 W with **system Python 3.13 (aarch64)**? | Install into a venv; run the `hey_jarvis` model on live mic input | Wheels install (onnxruntime/tflite); CPU ≤ 35 % of one core; RSS ≤ 120 MB |
| S4 | Does Piper TTS run on the Pi Zero 2 W? | Install a low/medium English voice; time a 10-word sentence | ≤ 2 s to first audio; RSS ≤ 120 MB (or run per-call and exit) |
| S5 | Total memory with mpv playing + wake word active + core | Measure RSS of the whole tree | ≤ 300 MB, with no swap thrash |
| S6 | Can GitHub Actions run `install.sh` in an emulated arm64 Raspberry Pi OS (Trixie)? | QEMU + arm64 container (or a pi-gen/Raspberry Pi OS Lite image via systemd-nspawn) | install.sh finishes with `JASPER_FAKE_HW=1` in ≤ 30 min CI time |

---

## Phase 1 — Build

### M0 ☐ Repo scaffold and CI skeleton
- pyproject (package `jasper`, console script `jasper`), ruff, mypy strict, pytest, coverage gate, pre-commit.
- `ci.yml` with lint, types, tests, shellcheck and the SCAD render check.
- **AC:** CI is green on an empty package with a sample test; the coverage gate fails below 85 %.

### M1 ☐ Config and CLI basics
- Pydantic models + exported JSON Schema for `jasper.yaml` (see the [Appendix A](#appendix-a--jasperyaml-schema-sketch)); `secrets.env` loader.
- `jasper config check` reports `file:line:col` for errors (e.g. ruamel.yaml with line info).
- `jasper status` (prints state from `state.db` and the config, never secrets).
- **AC:** valid, invalid and unknown-key fixtures, each with an exact line-number assertion; secrets never appear in any output (test greps output).

### M2 ☐ Time gate, schedule, override (pure logic)
- `Clock` and `ChronyProbe` interfaces. The gate opens only when chrony reports "synchronised" (Leap status Normal, stratum < 16). Retry every 30 s.
- Schedule engine: day-of-week rules with blackout windows that cross midnight, per-unit overrides, and `next_change()`.
- Override: `unlock --hours N` (1–72, default 24), `lock`, persisted in `state.db`, survives restart; unlocking during the 5-minute warning cancels the stop.
- **AC:** table-driven tests for:
  - each weekday boundary (Thu 20:59 → 21:00 blackout; Fri 21:00 still allowed; Sat 22:59 → 23:00; Sun 21:00)
  - 06:00 release
  - DST spring-forward and fall-back nights
  - an override that spans a blackout edge, override expiry, and reboot mid-override
  - gate closed before sync, opens after sync, stays open on a later network loss

### M3 ☐ Library and search
- An SMB automount abstraction (the path comes from config).
- Scanner: audiobooks (folder-per-book or single `.m4b`/`.mp3`; reads tags and chapters via `mutagen`) and podcasts (episode files plus a feed metadata sidecar written by the fetcher). Index cached in SQLite and rebuilt incrementally.
- Fuzzy matching (`rapidfuzz`) over titles, authors, series, show names and episode titles. Ranking returns the top N with scores.
- **AC:**
  - fixture libraries (including series, numbered books, and similar titles such as "Wings of Fire 3" vs "13")
  - "play book three of wings of fire" ranks correctly
  - search excludes descriptions
  - a 2,000-item index builds in ≤ 10 s on the Pi (HIL)

### M4 ☐ Player
- mpv over the JSON IPC socket: load, play, pause, stop, seek, next/previous chapter or episode, restart current, volume (clamped to the cap), fade-out, ducking (−18 dB while listening).
- Positions saved every 15 s, on pause and on stop. Resume on ▶ with no argument.
- **AC:** tests against a fake mpv IPC server; volume never exceeds the cap; fade runs 10 s ±1 s with an injected clock; resume uses the saved position.

### M5 ☐ Buttons and LED
- gpiozero with a mock pin factory in tests. Debounce 40 ms. Pause has tap vs 2 s hold.
- LED state machine: idle (dim white), listening (blue), thinking (cyan pulse), confirm (green pulse), error (red blink), waiting-for-time (slow amber pulse), asleep (dim purple).
- Buttons are inactive during blackout and before time sync.
- **AC:** each button maps to the right action in each app state; hold detection; blackout lockout; LED colors per state.

### M6 ☐ Audio capture, wake word, endpointing
- ALSA capture at 16 kHz on a ring buffer. openWakeWord (model path from config; `hey_jarvis` fallback). WebRTC/Silero-style VAD endpointing: stop at 800 ms of silence or 6 s maximum.
- Ducking on wake. Echo during playback is best-effort, and the button always works.
- Wake word ignored for 10 minutes after the blackout reply.
- **AC:**
  - WAV-fixture tests: wake detected in positive clips, no wake in 30 min of negative audio (podcast speech, TV, silence) at the default threshold
  - endpointing bounds respected
  - the audio buffer is never written to disk (test asserts no file writes via a tmpdir/inotify guard)

### M7 ☐ Speech-to-text, intent, confirmation, TTS
- `stt.py`: POST the in-memory WAV to Ollama (model from config), timeout 8 s, one retry; failure → "I can't reach my brain right now."
- `intent.py`: grammar for play, list, search, a number, yes/no, more, pause, stop, next, restart, volume up/down. Fuzzy title slot filling.
- `llm.py`: only when the grammar fails. The prompt includes the command list and returns JSON validated against `schema/intent.json`. Invalid → "Sorry, I didn't get that."
- `confirm.py`: read-back → wait for yes, ▶, no or timeout (8 s). "No" offers the next 2 matches, then gives up.
- `tts.py`: Piper. Pre-rendered prompt cache in `/var/lib/jasper/prompts`.
- **AC:**
  - e2e fixture tests through confirmation
  - **nothing plays without a "yes" or ▶** (property test over random transcripts)
  - malicious or garbled LLM output is rejected
  - mindseye-down path works
  - the transcript is logged to `state.db` with a 7-day TTL

### M8 ☐ List and search dialogs
- "List audiobooks / podcasts / <series>" → 5 at a time with "Want more?". "List new podcasts" covers the last 7 days.
- "Search <keyword>" → numbered top 5. "Say a number to play" → confirmation.
- **AC:** paging, an empty result, the number out of range, a "no" mid-list, and a timeout.

### M9 ☐ Podcast fetcher
- `jasper-podcasts.service` and `.timer`: runs 02:00–05:00 with an offset of hash(hostname) mod 180 min.
- Per feed: parse RSS (`feedparser`), download new enclosures to `<podcasts_dir>/<show-slug>/<date>-<episode-slug>.<ext>.part`, fsync, atomic rename, skip existing, and write a `.json` metadata sidecar. Bandwidth- and time-bounded; feed failures are isolated.
- **AC:** fixture feeds; two concurrent fetchers on the same folder produce no duplicates or corruption; a partial download is resumed or cleaned up; a malformed feed doesn't stop the others.

### M10 ☐ install.sh, systemd, hwtest
- `install.sh`: preflight (Pi Zero 2 W, aarch64, Trixie, Python 3.13) → overlay plus a single reboot-and-resume → apt packages → create the user → install the release wheel into `/opt/jasper/venv` (SHA256-verified) → interactive config prompts (or `--config file` non-interactive) → `secrets.env` 0600 → chrony config (the UDM gateway IP from DHCP plus `pool.ntp.org`) → SMB mount units with a credentials file → systemd units → pre-render prompts → `jasper hwtest` → start.
- `jasper hwtest`: sound card present, tone out, record + level meter for each mic, press each button, LED cycle, Ollama reachability, SMB read/write, chrony status.
- **AC:**
  - the QEMU CI install passes with `JASPER_FAKE_HW=1`
  - re-running is idempotent and keeps config
  - file modes are asserted (`secrets.env` 0600 root; `/etc/jasper` root:jasper 0750)
  - shellcheck is clean

### M11 ☐ Updater and releases
- `release.yml` builds and publishes. RC tags (`v*-rc*`) are GitHub **pre-releases**, so `releases/latest` (used by `install.sh`) always points to a hardware-verified release. HIL on the RC tag gates promotion to a final tag marked `hardware-verified`.
- `jasper-update.timer` at 03:00 (inside the blackout): checks the latest hardware-verified release → downloads and verifies the SHA256 → installs to `/opt/jasper/releases/<ver>` → swaps the symlink → restarts → health check (service active, status OK within 60 s) → **rollback** to the previous symlink on failure.
- **AC:** an updater test with a fake GitHub API covering upgrade, no-op, checksum mismatch and a failed health check → rollback.

### M12 ☐ Hardware-in-the-loop on the bench Pi
- The self-hosted runner on the bench unit, labeled `jasper-bench`, in a runner group restricted to this repo.
- `pytest -m hil`: tone loopback (speaker → mics level check), button jig or prompted presses, LED via the camera-free manual-confirm timeout, RSS memory budget ≤ 300 MB, wake → read-back latency, and an 8-hour soak (nightly, not per tag).
- **AC:** the HIL job is required for promoting a release; it runs only on dispatch or an RC tag, **never on pull_request**.

### M13 ☐ "Hey Jasper" wake word
- `tools/wakeword/train.sh` for mindseye: the openWakeWord training pipeline with synthetic positives ("hey jasper" in many voices) plus negatives; outputs `models/hey_jasper.onnx` (or tflite) and an evaluation report.
- **AC:** false accepts ≤ 0.5 per hour on the negative set; true accept ≥ 90 % on the held-out positives; the model ships in the next release, and config switches from `hey_jarvis` to `hey_jasper`.

---

## Appendix A — `jasper.yaml` schema (sketch)

```yaml
unit:
  name: jeremiah                 # used in hostname/logs
  timezone: America/Chicago
ollama:
  url: http://mindseye.citus.cloud:11434
  stt_model: gemma4:e2b          # audio-capable model
  intent_model: gemma4:e4b       # fallback only; e.g. muse-glimmer, qwen
  timeout_s: 8
wake:
  model: hey_jarvis              # -> hey_jasper after M13
  sensitivity: 0.5
audio:
  volume_start: 40               # percent
  volume_cap: 80
  duck_db: -18
schedule:
  blackout:                      # nights, local time; end is next morning
    - days: [sun, mon, tue, wed, thu]
      start: "21:00"
      end: "06:00"
    - days: [fri, sat]
      start: "23:00"
      end: "06:00"
  warning_minutes: 5
  fade_seconds: 10
smb:
  server: nas.citus.cloud
  share: media
  username: jasper               # password in /etc/jasper/secrets.env as SMB_PASSWORD
  audiobook_paths: ["Audiobooks/Kids"]
  podcast_path: "Podcasts/Jasper"
podcasts:
  feeds:
    - name: "Wow in the World"
      url: https://example.com/feed.xml
time:
  ntp_servers: [gateway, pool.ntp.org]   # "gateway" = DHCP-provided router
privacy:
  transcript_days: 7
```

## Appendix B — Voice dialog state machine

`WAITING_FOR_TIME → IDLE ⇄ LISTENING → THINKING → (CONFIRMING | LISTING | SEARCH_RESULTS | ACTION) → PLAYING/IDLE`

`ASLEEP` (blackout) is entered from any state at the blackout start, after the 5-minute warning and fade. `IDLE` resumes at the blackout end or on `jasper unlock`.

## Appendix C — Risks

| Risk | Mitigation |
|---|---|
| Ollama audio path on mindseye (ROCm build) misbehaves | Spike S2 first. Fallback: whisper.cpp as a systemd service on mindseye (needs Shawn's OK — it's a design change). |
| Pi Zero 2 W RAM or CPU too tight | Spikes S3–S5. Run Piper per-call. Use a tflite wake model. Lower the mpv cache. |
| Wake word false triggers from podcast audio | Duck playback; raise the threshold while playing; custom model (M13). |
| Self-hosted runner on a public repo | HIL only on dispatch or RC tags from `main`; restricted runner group; outside contributors need approval. |
| SMB drops mid-playback | 60 s mpv cache; automount; resume from the saved position on reconnect. |
