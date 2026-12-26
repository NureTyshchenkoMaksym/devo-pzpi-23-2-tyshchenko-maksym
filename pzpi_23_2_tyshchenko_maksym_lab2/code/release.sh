#!/usr/bin/env bash
# Shared release validation. No changes to system; source or execute this file.
set -euo pipefail
OC_VERSION=3.0.5.1
OC_SHA256=4cc13139b75bc2b590614d58d4ec84ed69463d94cb99e64a9e2621c6f84c9fa8
OC_URL="https://github.com/opencart/opencart/releases/download/${OC_VERSION}/opencart-${OC_VERSION}.zip"

verify_archive() {
    local archive=$1
    printf '%s  %s\n' "$OC_SHA256" "$archive" | sha256sum -c -
    unzip -tq "$archive"
}

extract_release() {
    local archive=$1 dest=$2
    [[ ! -e "$dest" ]] || { echo "Destination already exists: $dest" >&2; return 1; }
    verify_archive "$archive"
    mkdir -p -- "$dest"
    unzip -q "$archive" -d "$dest"
    local upload="$dest/upload"
    [[ -f "$upload/index.php" && -f "$upload/install/index.php" &&
       -f "$upload/config-dist.php" && -f "$upload/admin/config-dist.php" &&
       -f "$upload/system/storage/vendor/autoload.php" &&
       -f "$upload/.htaccess.txt" ]] || {
        echo 'Unexpected OpenCart release layout; not deploying.' >&2; return 1;
    }
    grep -Fq "define('VERSION', '$OC_VERSION');" "$upload/index.php"
    echo "Release $OC_VERSION verified; upload/ and bundled vendor/ present."
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    [[ $# == 2 ]] || { echo 'Usage: bash code/release.sh ARCHIVE NEW_DESTINATION'; exit 2; }
    extract_release "$1" "$2"
fi
