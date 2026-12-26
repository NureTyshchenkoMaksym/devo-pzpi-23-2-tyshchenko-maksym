#!/usr/bin/env bash
# Complete a real web installation; preserve DB and do not print secrets.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
root_only
require_systemd
[[ -f $STATE/managed && -f $STATE/client.cnf ]] || die 'Run install.sh first.'
[[ -f $WEB/index.php && -s $WEB/config.php && -s $WEB/admin/config.php ]] ||
    die 'Complete all four web wizard steps first.'
log_to finish
step '6/6 Validate completed OpenCart installation'
# Verify the application's configured identities before touching the DB.
for cfg in "$WEB/config.php" "$WEB/admin/config.php"; do
    grep -Fq "define('DB_DATABASE', '$DB');" "$cfg" || die "Unexpected DB in $cfg"
    grep -Fq "define('DB_USERNAME', '$DB_USER');" "$cfg" || die "Unexpected DB user in $cfg"
    grep -Fq "define('DB_PREFIX', 'oc_');" "$cfg" || die "Expected default prefix oc_ in $cfg"
    grep -Fq "define('DIR_STORAGE', DIR_SYSTEM . 'storage/');" "$cfg" ||
        grep -Fq "define('DIR_STORAGE', '$STORAGE/');" "$cfg" ||
        die "Unexpected storage path in $cfg; no automatic transition."
done
tables=$(db_app -NBe "SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE();")
admins=$(db_app -NBe 'SELECT COUNT(*) FROM oc_user WHERE status=1;')
[[ $tables -gt 10 && $admins -ge 1 ]] || die 'OpenCart tables or active administrator missing.'
echo "OpenCart tables: $tables; active admin users: $admins"
# Set the title and store name. Empty logo uses the built-in text heading.
db_app <<'SQL'
UPDATE oc_setting SET value='Retro Garage'
WHERE store_id=0 AND code='config' AND `key` IN ('config_name','config_meta_title');
UPDATE oc_setting SET value=''
WHERE store_id=0 AND code='config' AND `key`='config_logo';
SQL
db_app -NBe "SELECT \`key\`,value FROM oc_setting WHERE store_id=0 AND \`key\` IN ('config_name','config_meta_title');"
# Relocate private runtime data and vendor libraries outside the web root.
if [[ -d $WEB/system/storage && ! -e $STORAGE ]]; then
    mv -T -- "$WEB/system/storage" "$STORAGE"
elif [[ -d $WEB/system/storage || ! -d $STORAGE ]]; then
    die 'Ambiguous storage location; inspect manually.'
fi
chown -R www-data:www-data "$STORAGE"
chmod 750 "$STORAGE"
for cfg in "$WEB/config.php" "$WEB/admin/config.php"; do
    sed -i "s|define('DIR_STORAGE', DIR_SYSTEM . 'storage/');|define('DIR_STORAGE', '$STORAGE/');|" "$cfg"
    php -l "$cfg"
    chown root:www-data "$cfg"
    chmod 640 "$cfg"
done
# Only remove the fixed installer directory after checking DB/configuration.
if [[ -d $WEB/install && ! -L $WEB/install ]]; then
    rm -rf -- "$WEB/install"
elif [[ -e $WEB/install || -L $WEB/install ]]; then
    die 'Unexpected installer path.'
fi
[[ ! -e $WEB/install ]] || die 'Installer not removed.'
echo 'Installation directory removed: PASS'
systemctl restart "$PHP_SERVICE"
bash "$CODE_DIR/check.sh"
