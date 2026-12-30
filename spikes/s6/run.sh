#!/usr/bin/env bash
# Builds the systemd Trixie image for the given platform, boots it, runs the smoke install.
set -euo pipefail
platform=${1:-linux/arm64}
here=$(cd "$(dirname "$0")" && pwd)
docker build -q --platform "$platform" -t jasper-s6 "$here"
cid=$(docker run -d --platform "$platform" --privileged --cgroupns=host \
  -v /sys/fs/cgroup:/sys/fs/cgroup:rw --tmpfs /run --tmpfs /tmp jasper-s6)
trap 'docker rm -f "$cid" >/dev/null' EXIT
for _ in $(seq 60); do
  state=$(docker exec "$cid" systemctl is-system-running 2>/dev/null || true)
  case "$state" in running|degraded) break ;; esac
  sleep 2
done
echo "systemd state: $state"
docker cp "$here/install-smoke.sh" "$cid:/root/install-smoke.sh"
docker exec "$cid" /root/install-smoke.sh
