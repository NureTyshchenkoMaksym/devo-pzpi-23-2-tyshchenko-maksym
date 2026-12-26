#!/usr/bin/env bash
# Repeatable real readiness check after the browser wizard.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
root_only
[[ -f $STATE/managed ]] || die 'No managed lab found.'
step 'LAMP service validation'
for service in mariadb.service apache2.service "$PHP_SERVICE"; do
    systemctl is-active --quiet "$service" || die "$service is inactive"
    echo "$service: active"
done
apache2ctl configtest
php -v | sed -n '1p'
step 'Database validation'
db_app -NBe 'SELECT DATABASE(), CURRENT_USER(); SELECT COUNT(*) AS tables_count FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE(); SELECT value FROM oc_setting WHERE store_id=0 AND `key`="config_name";'
[[ ! -e $WEB/install && -s $WEB/admin/config.php && -d $STORAGE ]] ||
    die 'Finish installation first.'
step 'HTTP validation'
store=$(curl -fsS --max-time 30 "$BASE_URL/")
grep -q 'Retro Garage' <<<"$store" || die 'Store returned but name not found.'
admin=$(curl -fsSL --max-time 30 "$BASE_URL/admin/")
grep -qi 'login' <<<"$admin" || die 'Admin login page not detected.'
echo "Store: HTTP $(http_code "$BASE_URL/") / Retro Garage: PASS"
echo 'Admin login page: PASS (authentication must be demonstrated in browser)'
for path in config.php admin/config.php system/storage/vendor/autoload.php; do
    status=$(http_code "$BASE_URL/$path")
    [[ $status == 403 || $status == 404 ]] || die "Unexpected code $status for $path"
    echo "Protected $path: HTTP $status"
done
echo 'Installer directory absent: PASS'
echo "Store: $BASE_URL/ | Administration: $BASE_URL/admin/"
