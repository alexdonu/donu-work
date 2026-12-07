#!/usr/bin/env bash
# Registers a GitHub Actions runner on the Pixel server for one repository and runs it as a systemd service.
#
#   ssh droid@<tailscale-ip> sudo bash add-runner.sh alexdonu/<repo> <registration-token>
#
# The token comes from `gh api -X POST repos/alexdonu/<repo>/actions/runners/registration-token -q .token`
# and expires after an hour. The runner gets the label `pixel`; deploy jobs use `runs-on: [self-hosted, pixel]`.
# The runner only polls GitHub (outbound HTTPS), so the phone needs no open port.
set -euo pipefail

REPO="${1:?usage: add-runner.sh <owner/repo> <registration-token>}"
TOKEN="${2:?usage: add-runner.sh <owner/repo> <registration-token>}"
NAME="pixel-${REPO#*/}"
DIR="/home/runner/actions-runner/${REPO#*/}"

if [ -f "$DIR/.runner" ]; then
  echo "$NAME is already registered in $DIR"
  exit 0
fi

VERSION=$(curl -fsSL https://api.github.com/repos/actions/runner/releases/latest | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p')
install -d -o runner -g runner "$DIR"
curl -fsSL "https://github.com/actions/runner/releases/download/v$VERSION/actions-runner-linux-arm64-$VERSION.tar.gz" \
  | sudo -u runner tar -xz -C "$DIR"

"$DIR/bin/installdependencies.sh" >/dev/null
sudo -u runner "$DIR/config.sh" --unattended --replace \
  --url "https://github.com/$REPO" --token "$TOKEN" \
  --name "$NAME" --labels pixel --work _work

cd "$DIR"
./svc.sh install runner
./svc.sh start
