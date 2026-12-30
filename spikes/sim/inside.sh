#!/usr/bin/env bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >/dev/null
apt-get install -y -q --no-install-recommends python3 python3-venv mpv curl ca-certificates procps >/dev/null
python3 -m venv /venv
/venv/bin/pip install -q --upgrade pip
/venv/bin/pip install -q --only-binary=:all: numpy onnxruntime piper-tts tqdm requests \
  pydantic rapidfuzz ruamel.yaml
/venv/bin/pip install -q --no-deps --only-binary=:all: openwakeword==0.6.0
mkdir -p /models && cd /models
oww=https://github.com/dscripka/openWakeWord/releases/download/v0.5.1
for m in melspectrogram.onnx embedding_model.onnx hey_jarvis_v0.1.onnx; do curl -fsSLO "$oww/$m"; done
hf=https://huggingface.co/rhasspy/piper-voices/resolve/main/en/en_US
for v in lessac/low/en_US-lessac-low libritts_r/medium/en_US-libritts_r-medium; do
  curl -fsSLO "$hf/$v.onnx"; curl -fsSLO "$hf/$v.onnx.json"
done
sha256sum ./*.onnx | tee /out/model-sha256.txt
ls -l /models
echo "cgroup memory.max: $(cat /sys/fs/cgroup/memory.max)"
/venv/bin/python /sim/sim.py all "${SIM_STEPS:-s4,gen-clips,s3,s5-percall,s5-resident,s5-combined-arena,s5-combined-noarena}"
