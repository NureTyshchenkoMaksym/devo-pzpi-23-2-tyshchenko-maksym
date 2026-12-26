#!/usr/bin/env bash
# Shared constants and helpers for the dedicated local lab.
WEB=/var/www/html/opencart
STATE=/var/lib/retro-garage-lab2
STORAGE=/var/lib/retro-garage-lab2-storage
DB=opencart
DB_USER=retro_garage
BASE_URL=http://localhost/opencart
PHP_VER=8.4
PHP_SERVICE=php8.4-fpm
CODE_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
PROJECT_DIR=$(dirname "$CODE_DIR")

die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
step() { printf '\n========== %s ==========\n' "$*"; }
root_only() { [[ $EUID -eq 0 ]] || die 'Run this script with sudo.'; }
log_to() {
    local name=$1 logdir="$PROJECT_DIR/evidence-local"
    mkdir -p -- "$logdir"
    [[ ! -L "$logdir" ]] || die "Refusing symlink: $logdir"
    # Local logs are excluded from Git. A fresh run gets a new log.
    local file
    file=$(mktemp "$logdir/$name-XXXXXXXX.log")
    if [[ -n ${SUDO_USER:-} && $SUDO_USER != root ]]; then
        chown "$SUDO_USER:" "$logdir" "$file"
    fi
    exec > >(tee -a "$file") 2>&1
    echo "Log: $file"
}
require_systemd() {
    [[ $(cat /proc/1/comm) == systemd ]] ||
        die 'systemd is not PID 1. See README: enable systemd in WSL and restart WSL.'
}
service_ok() {
    systemctl is-active --quiet "$1" || die "Service not active: $1"
    systemctl --no-pager --full status "$1" | sed -n '1,10p'
}
db_root() { mariadb --protocol=socket -uroot "$@"; }
db_app() { mariadb --defaults-extra-file="$STATE/client.cnf" --database="$DB" "$@"; }
http_code() {
    curl --silent --show-error --max-time 30 -o /dev/null -w '%{http_code}' "$1"
}
