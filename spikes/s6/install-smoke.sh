#!/usr/bin/env bash
# Spike S6: approximates the heavy steps of install.sh (apt + venv + runtime wheels + a
# systemd unit) inside an arm64 Trixie container, and reports how long each step takes.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
t0=$(date +%s)
step() { echo "== $(( $(date +%s) - t0 ))s: $*"; }

step "arch=$(uname -m) $(grep ^PRETTY_NAME= /etc/os-release)"
step "apt packages"
apt-get update -q
apt-get install -y -q --no-install-recommends \
  python3 python3-venv mpv chrony cifs-utils alsa-utils python3-lgpio >/dev/null
step "python: $(python3 --version)"

step "venv + runtime wheels (binary only, no builds on the Pi)"
python3 -m venv --system-site-packages /opt/jasper/venv
/opt/jasper/venv/bin/pip install -q --upgrade pip
/opt/jasper/venv/bin/pip install -q --only-binary=:all: \
  numpy onnxruntime piper-tts rapidfuzz pydantic ruamel.yaml mutagen feedparser \
  webrtcvad-wheels gpiozero tqdm requests
/opt/jasper/venv/bin/pip install -q --no-deps --only-binary=:all: openwakeword==0.6.0

step "import check"
/opt/jasper/venv/bin/python - <<'PY'
import onnxruntime, numpy, piper_tts, rapidfuzz, pydantic, webrtcvad, gpiozero, lgpio
import importlib.util
# Not imported: openwakeword/__init__.py eagerly imports scipy + scikit-learn (see S3.md).
assert importlib.util.find_spec("openwakeword") is not None
print("imports ok; onnxruntime", onnxruntime.__version__, "providers", onnxruntime.get_available_providers())
PY
du -sh /opt/jasper/venv

step "systemd unit"
useradd --system --home /var/lib/jasper --shell /usr/sbin/nologin jasper 2>/dev/null || true
cat >/etc/systemd/system/jasper-spike.service <<'UNIT'
[Unit]
Description=Jasper S6 spike unit
[Service]
User=jasper
ExecStart=/opt/jasper/venv/bin/python -c "import time; time.sleep(3600)"
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now jasper-spike.service
sleep 2
systemctl is-active jasper-spike.service
step "done"
