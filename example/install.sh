#!/usr/bin/env bash
# Installs the example app into /opt/example-app.
# Removing the old directory first is what keeps upgrades free of stale files.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
rm -rf /opt/example-app
mkdir -p /opt/example-app
cp "$here/server.py" "$here/config.yaml" /opt/example-app/
