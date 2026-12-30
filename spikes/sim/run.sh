#!/usr/bin/env bash
# Phase 0 simulation of S3/S4/S5: arm64 Trixie container capped to the Pi Zero 2 W's
# 512 MB RAM (no swap). Memory numbers are a proxy; CPU/latency are NOT comparable to a
# Cortex-A53 and are reported raw only.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$here/out"
docker run --rm --platform linux/arm64 --memory=512m --memory-swap=512m --cpus=4 \
  -v "$here:/sim:ro" -v "$here/out:/out" debian:trixie bash /sim/inside.sh
