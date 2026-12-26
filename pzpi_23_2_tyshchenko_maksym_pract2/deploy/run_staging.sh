#!/usr/bin/env bash
set -euo pipefail
IMAGE="${1:?image digest required}"
VERSION="${2:?version required}"
name="pr2-staging-$$"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
docker run -d --name "$name" -p 127.0.0.1:18080:8080 \
  -e APP_VERSION="$VERSION" -e APP_FAULT=none "$IMAGE"
python -m deploy.health --url http://127.0.0.1:18080 --version "$VERSION"
