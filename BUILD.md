# Building a Jasper unit

Step-by-step instructions for one Jasper v1 unit: parts, 3D printing, wiring, assembly, OS install, network setup and `install.sh`. Repeat for each unit. Budget about 3 hours for the first unit and 1 hour for each one after.

> **Before you start:** read [docs/architecture.html](docs/architecture.html) for how the pieces fit together, and do the one-time setup in [section 7](#7-one-time-home-setup-do-once-not-per-unit) before installing the first unit.

---

## 1. Parts list (per unit)

| # | Part | Qty | Notes | Approx. cost |
|---|---|---|---|---|
| 1 | **Raspberry Pi Zero 2 W** | 1 | You have 4. **The WH version (header already soldered) saves a step.** | owned |
| 2 | **microSD card, 64 GB** | 1 | You have 4. A16/A2-rated cards boot noticeably faster. | owned |
| 3 | **Micro-USB power supply, 5.1 V 2.5 A** | 1 | Use the official Raspberry Pi 12.5 W micro-USB supply or an equivalent. **Phone chargers under 2.5 A cause audio pops and brown-out reboots when the amp peaks.** | owned / ~$8 |
| 4 | **2×20 male GPIO header** | 1 | Only if your Pi has no header. Get the solderless **"GPIO Hammer Header"** (with installation jig) or a plain header to solder. | ~$3–6 |
| 5 | **INMP441 I2S MEMS microphone module** | 2 | Round breakout boards, usually sold in packs of 3–6. **Headers often ship unsoldered.** | ~$3 each |
| 6 | **MAX98357A I2S 3 W class-D amp breakout** | 1 | Adafruit #3006 or a generic purple board. Headers and the screw terminal ship unsoldered. | ~$4–6 |
| 7 | **40 mm round speaker, 4 Ω, 3 W** | 1 | Frame diameter 40 mm with a flat flange about 3 mm thick. Measure yours against `spk_d` / `spk_flange` in the SCAD file. | ~$2–4 |
| 8 | **24 mm momentary arcade buttons with microswitch** | 6 | 24 mm panel hole. **Check the tab size (2.8 mm or 4.8 mm)** and buy matching connectors. Suggested cap colors: green ▶, red ⏸, blue ⏭, yellow ⟲, white 🔉/🔊. | ~$1.50 each |
| 9 | **5 mm RGB LED, common cathode, diffused** | 1 | Plus 3× 220 Ω resistors. | <$1 |
| 10 | **Female–female Dupont jumper wires, 20 cm** | ~20 | A 40-wire ribbon pack covers several units. | ~$5/pack |
| 11 | **Arcade wiring harness** (2.8 mm quick-disconnect → Dupont), or crimp terminals | 6 + ground daisy-chain | Ready-made "arcade button to Dupont" harnesses avoid crimping. | ~$6 |
| 12 | **Screws** | 4× M2.5×6 pan head (Pi), 4× M3×12 flat/countersunk head (lid) | All thread straight into PLA (self-tapping). | ~$1 |
| 13 | **Rubber feet, 10 mm** | 4 | Stick-on bumpers. | ~$1 |
| 14 | **Misc.** | | Heat-shrink, small zip ties, double-sided foam tape (amp), hot glue (mics, LED), optional foam gasket for the mics. | |
| 15 | **PLA filament** | ~120 g | Body + top plate. | ~$3 |

**Not used:** the iUniker USB dongle board. It turns the Pi into a USB stick you plug into a computer and provides no ports for audio.

**Tools:** small Phillips screwdriver, wire strippers, flush cutters, **soldering iron** (for the mic and amp headers unless you buy pre-soldered boards), multimeter (optional), hot glue gun, and a computer with Raspberry Pi Imager.

---

## 2. Print the case (Anycubic Kobra Max, PLA)

Files are in [`hardware/case/`](hardware/case/). The source is `jasper_case.scad` (OpenSCAD), with all dimensions as parameters at the top.

| File | Orientation | Approx. time |
|---|---|---|
| `jasper_case_fit_test.stl` | as exported (flat) | ~20 min |
| `jasper_case_body.stl` | upright, open top facing up | ~7–9 h |
| `jasper_case_top.stl` | **face-down** (already flipped in the STL) | ~2 h |

**Print the fit test first.** It has three button holes (23.7 / 24.0 / 24.3 mm), an LED hole and an M3 screw post. Use it to:
1. Find the button hole your buttons snap or screw into firmly. If it isn't 24.0, set `btn_hole` in the SCAD and re-export.
2. Check the LED fits snugly.
3. Drive an M3×12 into the post. If it's too tight or strips, adjust `screw_pilot`.

**Slicer settings (Cura / Anycubic Slicer):**
- PLA, nozzle 205 °C, bed 60 °C
- 0.2 mm layers, 3 walls, 4 top / 4 bottom layers, 20 % gyroid infill
- **No supports.** Every overhang is ≤ 45° or a short bridge.
- **Dry the filament** if you see stringing (about 45–50 °C for 4–6 h). Wet PLA strings across the grille holes.
- No brim on the body. Clean the bed for the top plate: its first layers are the visible face, with engraved icons and the "JASPER" name.
- Re-export STLs from the SCAD with: `openscad -D 'part="body"' -o jasper_case_body.stl jasper_case.scad` (likewise `top`, `fit_test`).

**What's in the body:**
- speaker slot with a grille behind the front face (diamond holes, so they print open)
- LED hole beside the grille (teardrop, point up)
- Pi Zero standoffs at the back, with the micro-USB power port lined up to a back-wall opening. `pi_off` in the SCAD sets how far the board sits from the back wall and the back-left lid post. It's 2 mm each way, so the connectors clear the wall.
- an amp cradle at the front right
- floor and back vents
- four corner posts for the lid
- recesses for the rubber feet

---

## 3. Wiring

All GPIO numbers are **BCM** numbering. "Pin" is the physical header pin.

### 3.1 Pin map

| Function | Wire from | To Pi pin | BCM |
|---|---|---|---|
| **I2S bit clock** | both mics `SCK` + amp `BCLK` | 12 | GPIO18 |
| **I2S word select** | both mics `WS` + amp `LRC` | 35 | GPIO19 |
| **Mic data** | both mics `SD` (shared line) | 38 | GPIO20 |
| **Amp data** | amp `DIN` | 40 | GPIO21 |
| Mic power | both mics `VDD` | 1 or 17 (3.3 V) | — |
| Mic L/R select | mic A `L/R` → **GND** (left), mic B `L/R` → **3.3 V** (right) | — | — |
| Amp power | amp `Vin` | 2 or 4 (5 V) | — |
| Amp `SD` / `GAIN` | **leave unconnected** (defaults: on, 9 dB, L+R mix) | — | — |
| Button ▶ Play | microswitch NO | 29 | GPIO5 |
| Button ⏸ Pause/Stop | microswitch NO | 31 | GPIO6 |
| Button ⏭ Next | microswitch NO | 11 | GPIO17 |
| Button ⟲ Restart | microswitch NO | 15 | GPIO22 |
| Button 🔉 Vol − | microswitch NO | 16 | GPIO23 |
| Button 🔊 Vol + | microswitch NO | 18 | GPIO24 |
| All 6 button COM | daisy-chained ground | 6, 9 or 14 | GND |
| LED red | via 220 Ω | 32 | GPIO12 |
| LED green | via 220 Ω | 33 | GPIO13 |
| LED blue | via 220 Ω | 37 | GPIO26 |
| LED common cathode (longest leg) | | 39 | GND |
| All grounds | mics, amp | 6, 9, 14, 20, 25, 30, 34, 39 | GND |

The buttons use the Pi's internal pull-ups, so no resistors are needed: pressed reads LOW.

### 3.2 Wiring tips
- **Keep the I2S wires short and bundled away from the speaker leads.** Long, loose clock lines are the usual cause of clicks and crackle.
- Solder the mic and amp headers *before* mounting. INMP441 boards: solder the pins on the **component side**, leaving the side with the sound hole flat so it can sit against the lid.
- Make a 6-way ground daisy-chain for the button COM tabs with one Dupont end to a GND pin.
- Speaker: `+` and `−` to the amp's screw terminal.

---

## 4. Bench test (before closing the case)

Do this after [section 5](#5-flash-the-os) and [section 6](#6-install-jasper), with the parts wired but loose on the desk. `install.sh` runs a hardware self-test you can repeat any time:

```bash
sudo jasper hwtest
```

It checks, in order:
1. the I2S sound card is present (`aplay -l` / `arecord -l`)
2. it plays a tone on the speaker
3. it records 3 seconds and plays it back, with left and right mic levels shown
4. it asks you to press each button in turn
5. it cycles the LED red, green and blue

Fix any failure now. It's much easier with the case open.

---

## 5. Flash the OS

1. On your computer, open **Raspberry Pi Imager** → Device: *Raspberry Pi Zero 2 W* → OS: **Raspberry Pi OS Lite (64-bit)** → your SD card.
2. **Edit settings** (OS customization):
   - Hostname: `jasper-<name>`, for example `jasper-jeremiah`
   - Username: your admin user (not a kid's name). Set a long random password; you won't use it once key login works.
   - Wi-Fi: the **kids' network SSID**. The Pi Zero 2 W is **2.4 GHz only**, so make sure that SSID broadcasts on 2.4 GHz.
   - Locale: timezone `America/Chicago`
   - Services: **enable SSH → "Allow public-key authentication only"** and paste your public key
3. Write the card, insert it, and power on. First boot takes about 2 minutes.
4. In UniFi, find the new client and give it a **fixed IP reservation** on 192.168.5.x (see [7.1](#71-unifi-udm-pro)).
5. Add a Pi-hole local DNS record on dwarf: `jasper-<name>.citus.cloud → 192.168.5.x`.
6. `ssh <admin>@jasper-<name>.citus.cloud`

---

## 6. Install Jasper

On the Pi:

```bash
curl -fsSLO https://github.com/ennissh/jasper/releases/latest/download/install.sh
less install.sh          # read it before running it
sudo bash install.sh
```

`install.sh` will:
1. check the hardware: Pi Zero 2 W, 64-bit OS, Python 3.13
2. add the `googlevoicehat-soundcard` overlay and reboot once if needed
3. install system packages (mpv, chrony, cifs-utils, alsa-utils, Python venv) and Jasper into `/opt/jasper`, from the **latest tagged release**
4. create the `jasper` service user, plus `/etc/jasper/jasper.yaml` (from the example) and `/etc/jasper/secrets.env` (root-only, 0600)
5. **ask you** for:
   - the unit name and profile
   - the Ollama URL (`http://mindseye.citus.cloud:11434`)
   - the models
   - the SMB server, share and paths, and the SMB password (stored in secrets.env only)
   - the RSS feeds
   - the volume cap
6. run `jasper config check`
7. pre-render Piper voice prompts
8. set up chrony (UDM Pro first, `pool.ntp.org` as fallback), the SMB automount, and the systemd units: `jasper.service`, `jasper-podcasts.timer` and `jasper-update.timer`
9. run `jasper hwtest`
10. start Jasper

Re-running `install.sh` is safe. It keeps your config and only repairs or upgrades.

### Daily admin commands (over SSH)

```bash
jasper status                 # state, schedule, override, next change, versions
sudo jasper unlock --hours 24 # holiday / sleepover override (max 72)
sudo jasper lock              # end the override now
sudo jasper config check      # validate /etc/jasper/jasper.yaml
sudo jasper reload            # apply config changes without a reboot
jasper log                    # last 7 days of transcripts and decisions
sudo jasper hwtest            # hardware self-test
```

---

## 7. One-time home setup (do once, not per unit)

### 7.1 UniFi (UDM Pro)
- **Fixed IP reservations** for every Jasper unit on the kids' network (192.168.5.x).
- **Firewall rules** (traffic between networks):
  1. **Allow** Jasper unit IPs → mindseye `TCP 11434` (Ollama)
  2. **Allow** Jasper unit IPs → NAS `TCP 445` (SMB)
  3. **Block** 192.168.5.0/24 → mindseye `TCP 11434` (every other kids' device)
  4. **Block** 192.168.5.0/24 → NAS `TCP 445`
  5. **Allow** admin subnet → Jasper unit IPs `TCP 22` (SSH)
  6. **Block** 192.168.5.0/24 → Jasper unit IPs `TCP 22`
- Order matters: put the allows above the blocks.
- **NTP:** if the UDM Pro's NTP server is enabled, Jasper uses it first; otherwise chrony falls back to `pool.ntp.org`.
- Outbound internet for the units is only needed for RSS downloads, `pool.ntp.org` and GitHub releases.

### 7.2 NAS (SMB)
- Create a user **`jasper`** with a strong password.
- **Audiobooks folder:** read-only for `jasper`.
- **Podcast download folder:** read/write for `jasper`.
- No other share access.
- Use SMB 3 (the default on current DSM).

### 7.3 mindseye (Ollama)
- Ollama must listen on the LAN. It already does (`0.0.0.0`) for Open WebUI.
- Pull the speech-to-text model: `ollama pull gemma4:e2b`. Pull your intent fallback model too: Muse Glimmer, gemma4 or qwen.
- **Verify audio input works on your Ollama version** (support needs v0.20 or later) by transcribing one test WAV, following Ollama's audio docs. Jasper's design depends on this. If it fails, stop and update Ollama before installing units.
- Optional, once: train the custom "hey Jasper" wake word with `tools/wakeword/train.sh` from the repo. Until then, units use the stock "hey Jarvis" model.

---

## 8. Final assembly

1. **Mics:** press each INMP441 into its pocket under the top plate, sound-hole side against the plate and centered on the 2 mm hole. Use a dab of hot glue around the edge, not over the hole. An optional foam ring gasket improves pickup.
2. **Buttons:** fit all six into the top plate following the engraved icons.
   - Front row (nearest you): ⏸ ▶ ⏭
   - Back row: 🔉 ⟲ 🔊
3. **Speaker:** drop it into the slot behind the grille, flange first. The ribs hold it against the front wall.
4. **LED:** push it into the front hole from inside and secure it with hot glue.
5. **Amp:** stick it into the cradle at the front right with foam tape, with the speaker terminal toward the speaker.
6. **Pi:** screw it to the four standoffs with M2.5×6, power port lined up with the back opening.
7. Connect the wiring per [3.1](#31-pin-map). Tidy it with zip ties, keeping I2S away from the speaker leads.
8. Run `sudo jasper hwtest` once more.
9. Fit the top plate (its lip drops inside the walls) and fasten it with 4× M3×12 countersunk screws.
10. Stick on the feet, plug in power, and wait for the light: a slow amber pulse while checking the time, then idle.

---

## 9. Acceptance checklist

- [ ] `jasper status` shows *time synced*, the correct profile, the schedule, and no override.
- [ ] "Hey Jasper" → the light shows listening. "List audiobooks" → it reads 5 titles and asks "Want more?"
- [ ] "Hey Jasper, play *<a title>*" → it reads the title back. Saying anything except "yes" does **not** play. "Yes" plays.
- [ ] ▶ also confirms. ⏸ pauses, and a 2-second hold stops and saves the position. ⏭ ⟲ 🔉 🔊 work, and volume stops at the cap.
- [ ] "Hey Jasper, search dragons" → numbered results, then "Say a number to play".
- [ ] Set the blackout to start 6 minutes from now in jasper.yaml and `jasper reload` → 5-minute warning, fade, stop. "Hey Jasper" then gets "asleep until…"
- [ ] `sudo jasper unlock --hours 1` works during blackout. `sudo jasper lock` ends it.
- [ ] Pull the network cable or Wi-Fi and reboot → the unit stays locked with an amber pulse until the time syncs.
- [ ] `jasper log` shows transcripts, and no audio files exist on the device.
- [ ] From another device on the kids' network, `curl http://mindseye.citus.cloud:11434` is **blocked**.

---

## 10. Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| No sound card in `aplay -l` | Overlay missing. Check that `/boot/firmware/config.txt` has `dtoverlay=googlevoicehat-soundcard`, then reboot. |
| Grille holes printed closed, or the speaker needs force to seat (bodies printed before the diamond grille; blobs on the inside face push the speaker away from the wall) | Drill each hole by hand from the outside with a 2.5 mm (7/64″) bit in a pin vise, or at the slowest drill speed, so the PLA doesn't melt. Ream the LED hole with 5 mm. Or reprint the body. |
| Pi won't sit on its standoffs (connectors hit the back wall; bodies printed before `pi_off`) | Reprint the body, or file a shallow relief (≤ 1 mm) into the inside of the back wall where the micro-USB and HDMI connectors touch. |
| Crackle or clicks | Long or loose I2S wires; a power supply under 2.5 A; bad ground. |
| One mic silent | L/R pin not tied (one to GND, one to 3.3 V) or a shared `SD` line not connected. |
| Wake word never triggers | Check mic levels in `jasper hwtest`; the sound hole may be blocked by glue; raise `wake.sensitivity`. |
| "I can't reach my brain" | mindseye or Ollama down, or the firewall rule is missing (7.1 rule 1). |
| Books missing from "list" | SMB mount: `systemctl status mnt-jasper.automount`; check the `jasper` user's permissions. |
| Stuck on amber pulse | No time sync: `chronyc tracking`; check Wi-Fi and the UDM or pool.ntp.org reachability. |
| Button does nothing | During blackout: expected, all buttons are off. Otherwise: check the wiring and that COM goes to GND. |
