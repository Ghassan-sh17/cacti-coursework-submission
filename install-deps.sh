#!/usr/bin/env bash
set -euo pipefail
# Ubuntu packages only. The project uses its own unprivileged database.
sudo apt-get update
sudo apt-get install --no-install-recommends php-cli php-mysql php-xml php-gd php-gmp php-intl php-ldap php-mbstring php-snmp php-sqlite3 php-curl php-zip mariadb-server-core mariadb-client mariadb-server rrdtool snmp iputils-ping openssl curl
