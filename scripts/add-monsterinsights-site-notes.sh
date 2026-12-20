#!/usr/bin/env bash
# Exécute monsterinsights-add-site-notes.php dans le conteneur TransHaul (MonsterInsights Site Notes).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WEBISTES_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
SITE="${1:-transhaul}"
PHP_FILE="${SCRIPT_DIR}/monsterinsights-add-site-notes.php"
PHP_MEMORY="${WP_CLI_PHP_MEMORY:-512M}"

[[ -f "${PHP_FILE}" ]] || { echo "Fichier PHP manquant : ${PHP_FILE}" >&2; exit 1; }

WP_CONTAINER="transhaul-motors-wp"
[[ "${SITE}" == cargohub* ]] && WP_CONTAINER="cargohub-motors-wp"

docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}" || {
  echo "Conteneur ${WP_CONTAINER} non démarré — docker compose up -d" >&2
  exit 1
}

docker exec "${WP_CONTAINER}" test -f /tmp/wp-cli.phar || \
  docker exec "${WP_CONTAINER}" curl -fsSL -o /tmp/wp-cli.phar \
    https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar

# Copie le script PHP dans le conteneur (volume partagé non monté sur /tmp scripts).
docker cp "${PHP_FILE}" "${WP_CONTAINER}:/tmp/monsterinsights-add-site-notes.php"

docker exec "${WP_CONTAINER}" php -d "memory_limit=${PHP_MEMORY}" /tmp/wp-cli.phar \
  --path=/var/www/html --allow-root eval-file /tmp/monsterinsights-add-site-notes.php

echo ""
echo "Vérifier : Insights → Site Notes (ou Rapports → annotations GA4)."