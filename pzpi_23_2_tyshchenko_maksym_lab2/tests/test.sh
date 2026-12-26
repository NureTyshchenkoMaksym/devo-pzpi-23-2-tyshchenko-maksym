#!/usr/bin/env bash
# Unprivileged checks. No services, writes to /etc or installation required.
set -Eeuo pipefail
cd "$(dirname -- "${BASH_SOURCE[0]}")/.."
source code/release.sh
for script in code/*.sh tests/*.sh; do
    bash -n "$script"
    echo "PASS bash -n $script"
done
bash code/install.sh --help
if bash code/install.sh --unknown > /dev/null 2>&1; then
    echo 'FAIL unknown argument'; exit 1
fi
echo 'PASS unknown argument rejected'
if [[ $EUID -ne 0 ]]; then
    if bash code/install.sh > /dev/null 2>&1; then
        echo 'FAIL unprivileged deployment accepted'; exit 1
    fi
    echo 'PASS root guard'
fi
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
printf 'broken zip' > "$tmp/invalid.zip"
if bash code/release.sh "$tmp/invalid.zip" "$tmp/bad-extract" > /dev/null 2>&1; then
    echo 'FAIL invalid checksum accepted'; exit 1
fi
[[ ! -e $tmp/bad-extract ]]
echo 'PASS invalid checksum rejected before extraction'
if [[ $# == 1 ]]; then
    archive=$(realpath -- "$1")
    bash code/release.sh "$archive" "$tmp/release"
    grep -Fq "define('VERSION', '$OC_VERSION');" "$tmp/release/upload/index.php"
    [[ -s $tmp/release/upload/system/storage/vendor/autoload.php ]]
    [[ -f $tmp/release/upload/install/opencart.sql ]]
    if bash code/release.sh "$archive" "$tmp/release" > /dev/null 2>&1; then
        echo 'FAIL existing destination accepted'; exit 1
    fi
    echo 'PASS pinned release layout and overwrite guard'
else
    echo 'SKIP real release: pass downloaded ZIP as argument'
fi
echo 'PASS all selected offline checks'
