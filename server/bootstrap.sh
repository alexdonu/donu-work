#!/usr/bin/env bash
# One-time setup of the Pixel server: the Debian VM of Android's Terminal app (Linux development environment).
#
#   scp server/bootstrap.sh droid@<tailscale-ip>:
#   ssh droid@<tailscale-ip> sudo bash bootstrap.sh
#
# Installs Docker, creates the `runner` user the GitHub Actions runners work as, the /opt layout and the `web`
# Docker network. Projects' runners are added afterwards with server/add-runner.sh.
# Safe to run again: it never touches an existing .env or data folder.
set -euo pipefail

PROJECTS=(present-picker mic-crm)

export DEBIAN_FRONTEND=noninteractive
apt_get() { apt-get -o DPkg::Lock::Timeout=900 "$@"; }

if ! command -v docker >/dev/null; then
  apt_get update
  apt_get install -y ca-certificates curl git
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  apt_get update
  apt_get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi

# Containers cannot reach the VM's own resolver (169.254.169.254), so they get public ones.
# "local" logging rotates by itself, so logs cannot fill the disk.
if [ ! -f /etc/docker/daemon.json ]; then
  cat > /etc/docker/daemon.json <<'EOF'
{ "dns": ["1.1.1.1", "8.8.8.8"], "log-driver": "local" }
EOF
  systemctl restart docker
fi
systemctl enable --now docker

# The user the runners work as. Being in the docker group is root-equivalent: only this repo's workflows,
# pushed to main, run as it.
if ! id runner >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash runner
fi
usermod -aG docker runner

install -d -o runner -g runner /opt/edge /opt/edge/conf /opt/edge/sites /opt/edge/www
for p in "${PROJECTS[@]}"; do
  install -d -o runner -g runner "/opt/$p"
  # The containers run as `node` (uid 1000), which must own the data folder.
  install -d -m 750 -o 1000 -g 1000 "/opt/$p/data"
done

docker network inspect web >/dev/null 2>&1 || docker network create web

echo "Done. Each project still needs /opt/<project>/.env and a runner (server/add-runner.sh)."
