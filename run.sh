#!/usr/bin/env bash
# Local, single-user Cacti development lab. Keep this terminal open during the demo.
set -euo pipefail
cd "$(dirname "$0")"
root=$(pwd -P)
state="$root/.lab"
web_port=${LAB_WEB_PORT:-8765}
db_port=${LAB_DB_PORT:-33390}
for port in "$web_port" "$db_port"; do
  [[ "$port" =~ ^[1-9][0-9]{0,4}$ ]] && (( port > 1023 && port <= 65535 )) || { echo "Choose ports between 1024 and 65535."; exit 1; }
done
[[ "$web_port" != "$db_port" ]] || { echo "Choose different web and DB ports."; exit 1; }
(( EUID != 0 )) || { echo "Run as your own Ubuntu user."; exit 1; }
export PATH="$PATH:/usr/sbin"
for cmd in php mariadb mariadbd mariadb-install-db rrdtool snmpget openssl flock curl; do
  command -v "$cmd" >/dev/null || { echo "Missing $cmd. Run bash install-deps.sh first."; exit 1; }
done
php -r 'if (PHP_VERSION_ID < 80100) {fwrite(STDERR,"PHP 8.1+ required.\n");exit(1);} foreach (["pdo_mysql","dom","gmp","mbstring","gd","intl","simplexml","sockets","gettext","ldap","snmp"] as $ext) { if (!extension_loaded($ext)) {fwrite(STDERR,"Missing PHP module $ext\n");exit(1);} }'
umask 077
mkdir -p "$state/sessions"
exec 9>"$state/run.lock"
flock -n 9 || { echo "The lab is already running."; exit 1; }
for secret in db-password admin-password csrf-secret; do
  if [[ ! -s "$state/$secret" ]]; then
    openssl rand -hex 24 > "$state/$secret.new"
    mv "$state/$secret.new" "$state/$secret"
  fi
done
config="$root/cacti/include/config.php"
if [[ -e "$config" ]] && ! grep -q 'CACTI_COURSEWORK_CONFIG' "$config"; then
  echo "A separate Cacti configuration exists. Extract this lab into a fresh directory."; exit 1
fi
db_password=$(<"$state/db-password")
[[ "$db_password" =~ ^[0-9a-f]{48}$ ]] || { echo "Unexpected database credential format."; exit 1; }
printf '[client]\nuser=course_lab\npassword=%s\nhost=127.0.0.1\nport=%s\nprotocol=tcp\n' "$db_password" "$db_port" > "$state/client.cnf"
db=(mariadb --defaults-file="$state/client.cnf" --batch --skip-column-names)
installing=0
basedir=${LAB_MARIA_BASE:-/usr}
if [[ -s "$state/active-db" ]]; then
  read -r db_name < "$state/active-db"
  [[ "$db_name" =~ ^db\.[[:alnum:]]+$ && -d "$state/$db_name/mysql" ]] || { echo "Existing database is missing."; exit 1; }
  datadir="$state/$db_name"
else
  # An interrupted first install stays in its own directory. A retry starts fresh.
  installing=1
  datadir=$(mktemp -d "$state/db.XXXXXXXX")
  mariadb-install-db --no-defaults --basedir="$basedir" --datadir="$datadir" --auth-root-authentication-method=socket --skip-test-db >"$state/db-install.log" 2>&1 || { tail -25 "$state/db-install.log"; exit 1; }
fi
db_pid= web_pid= poller_pid=
cleanup() {
  trap - EXIT INT TERM
  for pid in "$poller_pid" "$web_pid" "$db_pid"; do
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  done
  wait || true
}
trap cleanup EXIT
trap 'exit 0' INT TERM
db_args=()
if (( installing )); then
  cat > "$state/bootstrap.sql" <<SQL
CREATE DATABASE cacti CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER 'course_lab'@'127.0.0.1' IDENTIFIED BY '$db_password';
GRANT ALL ON cacti.* TO 'course_lab'@'127.0.0.1';
GRANT SELECT ON mysql.time_zone_name TO 'course_lab'@'127.0.0.1';
SQL
  db_args+=(--init-file="$state/bootstrap.sql")
fi
mariadbd --no-defaults --basedir="$basedir" --datadir="$datadir" --bind-address=127.0.0.1 --port="$db_port" --socket='' --pid-file="$state/db.pid" --log-error="$state/db.log" --character-set-server=utf8mb4 --collation-server=utf8mb4_unicode_ci --sql-mode=NO_ENGINE_SUBSTITUTION "${db_args[@]}" 9>&- &
db_pid=$!
for ((attempt=0; attempt<60; attempt++)); do
  if ! kill -0 "$db_pid" 2>/dev/null; then tail -20 "$state/db.log"; exit 1; fi
  if "${db[@]}" cacti -e 'SELECT 1' >/dev/null 2>&1; then break; fi
  sleep 1
done
"${db[@]}" cacti -e 'SELECT 1' >/dev/null
printf '%s\n' "$db_port" > "$state/db-port"
cat > "$config.new" <<'PHP'
<?php
// CACTI_COURSEWORK_CONFIG
require __DIR__ . '/config.php.dist';
$state = dirname(__DIR__, 2) . '/.lab/';
$database_hostname = '127.0.0.1';
$database_username = 'course_lab';
$database_password = trim(file_get_contents($state . 'db-password'));
$database_port = trim(file_get_contents($state . 'db-port'));
$url_path = '/';
$cacti_session_name = 'CactiCourseLab';
$path_csrf_secret = $state . 'csrf-secret';
PHP
mv "$config.new" "$config"
if (( installing )); then
  echo "Installing Cacti and the Local Linux Machine graph template..."
  "${db[@]}" cacti < "$root/cacti/cacti.sql"
  php "$root/cacti/cli/install_cacti.php" --accept-eula --install --automationmode=0 --template=Local_Linux_Machine.xml.gz:1 --path="php_binary:$(command -v php)" --path="rrdtool:$(command -v rrdtool)" >"$state/install.log" 2>&1
  [[ $("${db[@]}" cacti -e 'SELECT cacti FROM version LIMIT 1') == 1.2.31 ]] || { tail -30 "$state/install.log"; exit 1; }
  php scripts/admin.php < "$state/admin-password"
  php scripts/seed.php
  printf '%s\n' "${datadir##*/}" > "$state/active-db.new"
  mv "$state/active-db.new" "$state/active-db"
  rm -f "$state/bootstrap.sql"
fi
(cd cacti && exec php -d "session.save_path=$state/sessions" -d date.timezone=UTC -d memory_limit=512M -S "127.0.0.1:$web_port" "$root/scripts/router.php") > "$state/web.log" 2>&1 9>&- &
web_pid=$!
url="http://127.0.0.1:$web_port"
: > "$state/login-check.html"
for ((attempt=0; attempt<15; attempt++)); do
  kill -0 "$web_pid" 2>/dev/null || { tail -10 "$state/web.log"; exit 1; }
  if curl --noproxy '*' -fsS "$url/" -o "$state/login-check.html" 2>/dev/null && grep -q login_username "$state/login-check.html"; then break; fi
  sleep 1
done
grep -q login_username "$state/login-check.html" || { echo "Login page verification failed."; exit 1; }
echo "Open $url/   Username: admin"
echo "Password: see .lab/admin-password in this folder. Press Ctrl+C to stop."
# Match Cacti's five-minute data collection profile. All demo devices are disabled.
(while true; do php "$root/cacti/poller.php" >> "$state/poller.log" 2>&1 || true; sleep 300; done) 9>&- &
poller_pid=$!
wait "$web_pid"
