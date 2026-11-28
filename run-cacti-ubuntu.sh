#!/usr/bin/env bash
# Run from the cacti-coursework directory. Uses the Ubuntu MariaDB service.
set -euo pipefail
cd "${1:-.}"
root=$(pwd -P)
state="$root/.lab"
web_port=${LAB_WEB_PORT:-8765}

[[ "$web_port" =~ ^[1-9][0-9]{0,4}$ ]] && (( web_port > 1023 && web_port <= 65535 )) || { echo "Choose a web port between 1024 and 65535."; exit 1; }
(( EUID != 0 )) || { echo "Run as your own Ubuntu user."; exit 1; }
export PATH="$PATH:/usr/sbin"
for cmd in php mariadb rrdtool snmpget openssl flock curl; do
  command -v "$cmd" >/dev/null || { echo "Missing $cmd. Run bash install-deps.sh first."; exit 1; }
done
php -r 'if (PHP_VERSION_ID < 80100) {fwrite(STDERR,"PHP 8.1+ required.\n");exit(1);} foreach (["pdo_mysql","dom","gmp","mbstring","gd","intl","simplexml","sockets","gettext","ldap","snmp"] as $ext) { if (!extension_loaded($ext)) {fwrite(STDERR,"Missing PHP module $ext\n");exit(1);} }'
[[ -f cacti/cacti.sql && -f scripts/admin.php && -f scripts/router.php ]] || { echo "Run this launcher from your cacti-coursework folder."; exit 1; }
umask 077
mkdir -p "$state/sessions"
exec 9>"$state/run.lock"
flock -n 9 || { echo "The lab is already running."; exit 1; }
for secret in system-db-password admin-password csrf-secret; do
  if [[ ! -s "$state/$secret" ]]; then
    openssl rand -hex 24 > "$state/$secret.new"
    mv "$state/$secret.new" "$state/$secret"
  fi
done
config="$root/cacti/include/config.php"
if [[ -e "$config" ]] && ! grep -q 'CACTI_COURSEWORK_CONFIG' "$config"; then
  echo "A separate Cacti configuration exists. Extract this lab into a fresh directory."; exit 1
fi

ready="$state/system-db-ready"
if [[ ! -s "$ready" ]]; then
  sudo systemctl start mariadb || { sudo systemctl status mariadb --no-pager -l; exit 1; }
  socket=$(sudo mariadb --protocol=socket --batch --skip-column-names -e 'SELECT @@socket')
  [[ "$socket" =~ ^/[a-zA-Z0-9_./-]+$ && -S "$socket" ]] || { echo "Could not locate the local MariaDB socket."; exit 1; }
  suffix=$(openssl rand -hex 6)
  database="cacti_coursework_$suffix"
  db_user="cacti_lab_$suffix"
  password=$(<"$state/system-db-password")
  [[ "$password" =~ ^[0-9a-f]{48}$ ]] || { echo "Unexpected database credential format."; exit 1; }
  sudo mariadb --protocol=socket --socket="$socket" <<SQL
CREATE DATABASE \`$database\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER '$db_user'@'localhost' IDENTIFIED BY '$password';
GRANT ALL ON \`$database\`.* TO '$db_user'@'localhost';
GRANT SELECT ON mysql.time_zone_name TO '$db_user'@'localhost';
SQL
  printf '[client]\nuser=%s\npassword=%s\nsocket=%s\nprotocol=socket\n' "$db_user" "$password" "$socket" > "$state/system-client.cnf"
  printf '%s\n%s\n%s\n' "$database" "$db_user" "$socket" > "$state/system-db-connection"
else
  if ! systemctl is-active --quiet mariadb; then sudo systemctl start mariadb; fi
  read -r database < "$state/system-db-connection"
fi
db=(mariadb --defaults-file="$state/system-client.cnf" --batch --skip-column-names "$database")
"${db[@]}" -e 'SELECT 1' >/dev/null
cat > "$config.new" <<'PHP'
<?php
// CACTI_COURSEWORK_CONFIG
require __DIR__ . '/config.php.dist';
$state = dirname(__DIR__, 2) . '/.lab/';
[$database_default, $database_username, $database_hostname] = file($state . 'system-db-connection', FILE_IGNORE_NEW_LINES);
$database_password = trim(file_get_contents($state . 'system-db-password'));
$url_path = '/';
$cacti_session_name = 'CactiCourseLab';
$path_csrf_secret = $state . 'csrf-secret';
PHP
mv "$config.new" "$config"

if [[ ! -s "$ready" ]]; then
  echo "Installing Cacti into its own database on the Ubuntu MariaDB service..."
  "${db[@]}" < "$root/cacti/cacti.sql"
  php "$root/cacti/cli/install_cacti.php" --accept-eula --install --automationmode=0 --template=Local_Linux_Machine.xml.gz:1 --path="php_binary:$(command -v php)" --path="rrdtool:$(command -v rrdtool)" >"$state/install.log" 2>&1 || { tail -35 "$state/install.log"; exit 1; }
  [[ $("${db[@]}" -e 'SELECT cacti FROM version LIMIT 1') == 1.2.31 ]] || { tail -35 "$state/install.log"; exit 1; }
  php scripts/admin.php < "$state/admin-password"
  "${db[@]}" <<'SQL'
SET SESSION sql_mode = 'NO_ENGINE_SUBSTITUTION';
INSERT INTO host (description, hostname, external_id, disabled, snmp_version, availability_method)
SELECT CONCAT(city.name, '-Lab-', LPAD(labs.n, 2, '0'), '-Switch'),
       CONCAT('192.0.2.', city.offset_num + labs.n),
       CONCAT('coursework-device-', city.offset_num + labs.n), 'on', 0, 0
FROM (SELECT 'Nablus' AS name, 0 AS offset_num UNION ALL SELECT 'Jenin', 20
      UNION ALL SELECT 'Hebron', 40 UNION ALL SELECT 'Ramallah', 60
      UNION ALL SELECT 'Tulkarm', 80) AS city
CROSS JOIN (SELECT ones.n + tens.n + 1 AS n
            FROM (SELECT 0 AS n UNION ALL SELECT 1 UNION ALL SELECT 2 UNION ALL SELECT 3
                  UNION ALL SELECT 4 UNION ALL SELECT 5 UNION ALL SELECT 6 UNION ALL SELECT 7
                  UNION ALL SELECT 8 UNION ALL SELECT 9) AS ones
            CROSS JOIN (SELECT 0 AS n UNION ALL SELECT 10) AS tens) AS labs;
SQL
  [[ $("${db[@]}" -e "SELECT COUNT(*) FROM host WHERE external_id LIKE 'coursework-device-%' AND disabled='on'") == 100 ]]
  printf '%s\n' "$database" > "$ready"
fi

web_pid= poller_pid=
cleanup() {
  trap - EXIT INT TERM
  for pid in "$poller_pid" "$web_pid"; do
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  done
  wait || true
}
trap cleanup EXIT
trap 'exit 0' INT TERM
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
