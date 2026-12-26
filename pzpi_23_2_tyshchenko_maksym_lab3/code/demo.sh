#!/usr/bin/env bash
# Real Docker integration demo. Leaves both lab containers running for screenshots.
set -Eeuo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
image=my-apache-alpine:v1
reference=httpd:2.4-trixie
label=ua.nure.retro-garage.lab3
names=(web_server web_server_mounted)
command -v docker >/dev/null || { echo "Docker CLI not found" >&2; exit 1; }
docker info >/dev/null
if [[ ${1:-} == cleanup ]]; then
  for name in "${names[@]}"; do
    if docker container inspect "$name" >/dev/null 2>&1; then
      owner=$(docker container inspect -f "{{index .Config.Labels \"$label\"}}" "$name")
      [[ $owner == true ]] || { echo "Refusing to remove unrelated $name" >&2; exit 1; }
      docker stop "$name"
      docker rm "$name"
    fi
  done
  echo "Host logs preserved in $PWD/host_logs"
  exit 0
fi
[[ $# == 0 ]] || { echo "Usage: $0 [cleanup]" >&2; exit 2; }
command -v curl >/dev/null || { echo "curl is required" >&2; exit 1; }
for name in "${names[@]}"; do
  if docker container inspect "$name" >/dev/null 2>&1; then
    echo "Container $name already exists; stop and inspect it first." >&2; exit 1
  fi
done

docker build --pull -t "$image" .
docker pull "$reference"
docker images "$image"
docker images "$reference"
custom_platform=$(docker image inspect -f '{{.Os}}/{{.Architecture}}' "$image")
official_platform=$(docker image inspect -f '{{.Os}}/{{.Architecture}}' "$reference")
[[ $custom_platform == "$official_platform" ]] || {
  echo "Image platforms differ: $custom_platform vs $official_platform" >&2; exit 1;
}
echo "Platform: $custom_platform"
custom=$(docker image inspect -f '{{.Size}}' "$image")
official=$(docker image inspect -f '{{.Size}}' "$reference")
awk -v a="$custom" -v b="$official" 'BEGIN {
  if (b <= 0) exit 1
  printf "Custom: %d bytes; official: %d bytes; reduction: %.2f%%\n", a, b, (b-a)*100/b
}'

# Restrict published ports to the local machine.
mkdir -p host_logs
docker run -d -p 127.0.0.1:8080:80 --label "$label=true" \
  --name web_server "$image"
docker run -d -p 127.0.0.1:8081:80 --label "$label=true" \
  -v "$PWD/host_logs:/var/log/apache2" --name web_server_mounted "$image"

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
for port in 8080 8081; do
  curl --noproxy '*' --retry 10 --retry-connrefused --retry-delay 1 \
    --connect-timeout 2 --max-time 5 -fsS "http://localhost:$port/" > "$tmp/index.$port"
  grep -Fq 'Retro Garage' "$tmp/index.$port"
  status=$(curl --noproxy '*' -sS -o "$tmp/missing.$port" -w '%{http_code}' \
    "http://localhost:$port/missing")
  [[ $status == 404 ]]
  cmp -s "$tmp/missing.$port" public_html/404.html
  echo "Port $port: HTTP 200 main page / custom HTTP 404: PASS"
done
docker ps --filter name=web_server
docker logs web_server
docker exec web_server httpd -t
docker exec web_server ps aux
docker inspect --format '{{range .Mounts}}{{.Type}} {{.Source}} -> {{.Destination}}{{println}}{{end}}' web_server_mounted
test -f host_logs/error.log
test -s host_logs/access.log
grep -E '"GET / HTTP/[^"]+" 200' host_logs/access.log
grep -E '"GET /missing HTTP/[^"]+" 404' host_logs/access.log
ls -l host_logs
echo "Integration checks passed. Open http://localhost:8080/ and http://localhost:8081/."
echo "For interactive shell: docker exec -it web_server sh"
echo "When done: bash code/demo.sh cleanup"
