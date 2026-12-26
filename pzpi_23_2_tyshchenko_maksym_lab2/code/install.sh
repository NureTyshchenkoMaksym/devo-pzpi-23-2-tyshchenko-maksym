#!/usr/bin/env bash
# Lab 2: install LAMP and prepare OpenCart for the actual browser wizard.
set -Eeuo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/common.sh"
source "$CODE_DIR/release.sh"
if [[ ${1:-} == --help ]]; then
    echo 'Usage: sudo bash code/install.sh [--upgrade] [--archive /absolute/path.zip]'
    exit 0
fi
upgrade=0
archive=''
while (($#)); do
    case "$1" in
        --upgrade) upgrade=1; shift ;;
        --archive) [[ $# -ge 2 && -f $2 ]] || die 'Provide a valid ZIP path.'
                   archive=$(realpath -- "$2"); shift 2 ;;
        *) die "Unknown argument: $1" ;;
    esac
done
root_only
require_systemd
. /etc/os-release
[[ $ID == debian && $VERSION_ID == 13 ]] || die 'This lab is pinned to Debian 13 (trixie).'
[[ ! -L "$STATE" && ! -L "$WEB" ]] || die 'Unexpected symbolic link.'
if [[ -e $WEB && ! -f $STATE/managed ]]; then
    die "$WEB already exists and is not managed by this lab. Back it up; do not overwrite."
fi
if [[ -e $STORAGE && ! -f $STATE/managed ]]; then
    die "$STORAGE exists without lab ownership."
fi
log_to install
trap 'echo "Installation stopped at line $LINENO. Review the log." >&2' ERR
step '1/5 System and dependencies'
echo "$PRETTY_NAME"
echo "Kernel: $(uname -r)"
apt-get update
if ((upgrade)); then
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
else
    echo 'Full OS upgrade skipped (use --upgrade if required by your lab).'
fi
DEBIAN_FRONTEND=noninteractive apt-get install -y \
    ca-certificates curl wget unzip openssl lsb-release iproute2 \
    apt-transport-https gnupg zlib1g
# Database is started before any password or schema is created.
step '2/5 MySQL-compatible MariaDB'
DEBIAN_FRONTEND=noninteractive apt-get install -y mariadb-server mariadb-client
systemctl enable --now mariadb.service
service_ok mariadb.service
mariadb --version
db_root -NBe 'SELECT VERSION();'
# Establish ownership only after verifying that no unrelated schema/account exists.
if [[ ! -f $STATE/managed ]]; then
    [[ ! -e $STATE ]] || die "$STATE already exists without a lab marker."
    existing=$(db_root -NBe "SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='$DB';")
    accounts=$(db_root -NBe "SELECT COUNT(*) FROM mysql.user WHERE User='$DB_USER';")
    [[ $existing == 0 && $accounts == 0 ]] || die 'Existing DB or user; no overwrite performed.'
    install -d -m 700 "$STATE"
    (umask 077; openssl rand -hex 24 > "$STATE/db-password")
    touch "$STATE/managed"
fi
[[ -f $STATE/db-password ]] || die 'Managed DB password is missing.'
password=$(<"$STATE/db-password")
[[ $password =~ ^[0-9a-f]{48}$ ]] || die 'Unexpected private password format.'
# Password is passed on stdin, not command line; it is not echoed.
db_root > /dev/null 2>&1 <<SQL || die "Database initialization failed; check MariaDB locally."
CREATE DATABASE IF NOT EXISTS \`$DB\` CHARACTER SET utf8mb4 COLLATE utf8mb4_bin;
CREATE USER IF NOT EXISTS '$DB_USER'@'localhost' IDENTIFIED BY '$password';
GRANT ALL PRIVILEGES ON \`$DB\`.* TO '$DB_USER'@'localhost';
SQL
(umask 077; printf '[client]\nuser=%s\npassword=%s\nhost=localhost\nprotocol=socket\n' "$DB_USER" "$password" > "$STATE/client.cnf")
unset password
db_app -NBe 'SELECT DATABASE(), CURRENT_USER();'
db_root -NBe "SELECT SCHEMA_NAME, DEFAULT_CHARACTER_SET_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='$DB';"
db_root -NBe "SELECT CONCAT('Anonymous accounts: ',COUNT(*)) FROM mysql.user WHERE User=''; SELECT CONCAT('Non-local root accounts: ',COUNT(*)) FROM mysql.user WHERE User='root' AND Host NOT IN ('localhost','127.0.0.1','::1');"
echo 'DB account is local; privileges restricted to opencart.*.'
step '3/5 Apache2'
DEBIAN_FRONTEND=noninteractive apt-get install -y apache2 apache2-utils
systemctl enable --now apache2.service
install -d -m 700 "$STATE/backups"
if [[ ! -f $STATE/backups/apache2.conf ]]; then
    cp -a /etc/apache2/apache2.conf "$STATE/backups/apache2.conf"
fi
# Prefer an isolated config over changing AllowOverride globally.
install -m 644 "$CODE_DIR/retro-garage.conf" /etc/apache2/conf-available/retro-garage.conf
a2enmod rewrite proxy_fcgi setenvif
a2enconf retro-garage
apache2ctl configtest
service_ok apache2.service
step '4/5 PHP 8.4 and FastCGI'
DEBIAN_FRONTEND=noninteractive apt-get install -y \
    php8.4-cli php8.4-common php8.4-fpm php8.4-opcache \
    php8.4-mysql php8.4-gd php8.4-curl php8.4-intl \
    php8.4-mbstring php8.4-zip php8.4-bcmath php8.4-soap \
    php8.4-xml php8.4-ldap php8.4-odbc php8.4-snmp
install -m 644 "$CODE_DIR/retro-garage.ini" /etc/php/8.4/fpm/conf.d/99-retro-garage-lab2.ini
a2enconf php8.4-fpm
systemctl enable --now "$PHP_SERVICE"
systemctl restart "$PHP_SERVICE"
php-fpm8.4 -t
apache2ctl configtest
systemctl restart apache2.service
php -v
php -r '$missing=[]; foreach (["mysqli","gd","curl","openssl","zlib","zip","mbstring","dom","hash","xmlwriter","json"] as $ext) { if (!extension_loaded($ext)) $missing[]=$ext; } if ($missing) { fwrite(STDERR,implode(",",$missing)); exit(1); } echo "Required PHP extensions: PASS\n";'
service_ok "$PHP_SERVICE"
service_ok apache2.service
step '5/5 OpenCart release, files and installer'
if [[ ! -e $WEB ]]; then
    work=$(mktemp -d "$STATE/preparation-XXXXXXXX")
    trap 'rm -rf -- "$work"' EXIT
    if [[ -z $archive ]]; then
        archive="$work/opencart-$OC_VERSION.zip"
        curl -fL --retry 3 --connect-timeout 20 --max-time 300 -o "$archive" "$OC_URL"
    fi
    extract_release "$archive" "$work/extracted"
    upload="$work/extracted/upload"
    cp "$upload/config-dist.php" "$upload/config.php"
    cp "$upload/admin/config-dist.php" "$upload/admin/config.php"
    cp "$upload/.htaccess.txt" "$upload/.htaccess"
    sed -i 's|^RewriteBase /$|RewriteBase /opencart/|' "$upload/.htaccess"
    # The installer and CMS must write only config, images and storage.
    chown -R root:www-data "$upload"
    find "$upload" -type d -exec chmod 755 {} +
    find "$upload" -type f -exec chmod 644 {} +
    chown www-data:www-data "$upload/config.php" "$upload/admin/config.php"
    chmod 660 "$upload/config.php" "$upload/admin/config.php"
    chown -R www-data:www-data "$upload/image" "$upload/system/storage"
    mv -T -- "$upload" "$WEB"
    echo "Deployed $OC_VERSION to $WEB"
else
    grep -Fq "define('VERSION', '$OC_VERSION');" "$WEB/index.php" ||
        die 'Existing managed web files do not match the pinned release.'
    echo 'Managed installation already exists; preserving files and database.'
fi
stat -c '%A %U:%G %n' "$WEB" "$WEB/config.php" "$WEB/admin/config.php" "$WEB/image"
ip -4 -brief address
if [[ -d $WEB/install ]]; then
    content=$(curl -fsS --max-time 30 "$BASE_URL/install/index.php")
    grep -qi 'license agreement' <<<"$content" || die 'Installer HTTP responded but license page not detected.'
    echo 'Installer HTTP 200 / License agreement: PASS'
    cat <<'INFO'
READY FOR WEB INSTALLATION
URL: http://localhost/opencart/install/index.php
DB driver: MySQLi | host: localhost | port: 3306
DB name: opencart | DB username: retro_garage | prefix: oc_
Private DB password: sudo cat /var/lib/retro-garage-lab2/db-password
Choose admin username, distinct strong password and email in the web wizard.
After Installation complete: sudo bash code/finish.sh
Do not record passwords or upload evidence-local without review.
INFO
else
    echo "Installer already absent. Use sudo bash code/check.sh"
fi
