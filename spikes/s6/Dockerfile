# Spike S6: Debian Trixie with systemd as PID 1, so an install test can assert units.
FROM debian:trixie
ENV DEBIAN_FRONTEND=noninteractive
# Add the Raspberry Pi OS archive so package availability matches a real unit
# (python3-lgpio and other Pi packages are not in plain Debian). The bare raspberrypi.gpg.key
# has SHA-1 bindings that Trixie's sqv rejects, so use the raspberrypi-archive-keyring package
# as real Pi OS does. Fetched over HTTPS for this spike; M10 pins its SHA256.
RUN apt-get update \
 && apt-get install -y --no-install-recommends systemd systemd-sysv dbus ca-certificates curl \
 && pool=https://archive.raspberrypi.com/debian/pool/main/r/raspberrypi-archive-keyring/ \
 && deb=$(curl -fsSL "$pool" | grep -o 'raspberrypi-archive-keyring_[^"]*_all\.deb' | sort -uV | tail -1) \
 && echo "keyring package: $deb" && curl -fsSLo /tmp/keyring.deb "$pool$deb" \
 && dpkg-deb -x /tmp/keyring.deb /tmp/keyring && find /tmp/keyring -type f \
 && key=$(find /tmp/keyring/usr/share/keyrings -name 'raspberrypi-archive-keyring.*' | head -1) \
 && cp "$key" /usr/share/keyrings/raspberrypi.gpg && sha256sum /tmp/keyring.deb \
 && echo "deb [signed-by=/usr/share/keyrings/raspberrypi.gpg] http://archive.raspberrypi.com/debian trixie main" \
    > /etc/apt/sources.list.d/raspi.list \
 && rm -rf /var/lib/apt/lists/* \
 && systemctl mask systemd-firstboot.service getty.target console-getty.service
STOPSIGNAL SIGRTMIN+3
CMD ["/lib/systemd/systemd"]
