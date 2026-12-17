# Spike S6: Debian Trixie with systemd as PID 1, so an install test can assert units.
FROM debian:trixie
ENV DEBIAN_FRONTEND=noninteractive
# Add the Raspberry Pi OS archive so package availability matches a real unit
# (python3-lgpio and other Pi packages are not in plain Debian). The key is fetched over
# HTTPS for this spike; M10 pins its fingerprint.
RUN apt-get update \
 && apt-get install -y --no-install-recommends systemd systemd-sysv dbus ca-certificates curl gnupg \
 && curl -fsSL https://archive.raspberrypi.com/debian/raspberrypi.gpg.key \
    | gpg --dearmor -o /usr/share/keyrings/raspberrypi.gpg \
 && gpg --show-keys --with-fingerprint /usr/share/keyrings/raspberrypi.gpg \
 && echo "deb [signed-by=/usr/share/keyrings/raspberrypi.gpg] http://archive.raspberrypi.com/debian trixie main" \
    > /etc/apt/sources.list.d/raspi.list \
 && rm -rf /var/lib/apt/lists/* \
 && systemctl mask systemd-firstboot.service getty.target console-getty.service
STOPSIGNAL SIGRTMIN+3
CMD ["/lib/systemd/systemd"]
