#!/usr/bin/env bash
# Disposable production-like Blue-Green lab; not a real production host.
set -euo pipefail
IMAGE="${1:?image digest required}"
VERSION="${2:?candidate version required}"
blue="pr2-blue-$$"; green="pr2-green-$$"
trap 'docker rm -f "$blue" "$green" >/dev/null 2>&1 || true' EXIT
docker run -d --name "$blue" -p 127.0.0.1:18081:8080 \
  -e APP_VERSION=1.0.0-demo -e APP_FAULT=none "$IMAGE"
for fault in none http500 slow unready; do
  echo "SCENARIO $fault"
  docker run -d --name "$green" -p 127.0.0.1:18082:8080 \
    -e APP_VERSION="$VERSION" -e APP_FAULT="$fault" "$IMAGE"
  case "$fault" in
    none) expected=promoted ;;
    http500|slow) expected=rolled_back ;;
    unready) expected=rejected ;;
  esac
  python -m deploy.bluegreen --blue-url http://127.0.0.1:18081 \
    --green-url http://127.0.0.1:18082 --blue-version 1.0.0-demo \
    --green-version "$VERSION" --expect "$expected"
  docker rm -f "$green" >/dev/null
done
