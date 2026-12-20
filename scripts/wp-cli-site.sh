#!/usr/bin/env bash
# WP-CLI one-shot sur CargoHub ou TransHaul (image wordpress:cli, même volume html que le conteneur WP).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WEBISTES_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${WEBISTES_ROOT}/.env"
# shellcheck source=lib/env.sh
source "${SCRIPT_DIR}/lib/env.sh"

log() { printf '[webistes-wp] %s\n' "$*"; }
die() { printf '[webistes-wp] ERROR: %s\n' "$*" >&2; exit 1; }

SITE="${1:?Usage: wp-cli-site.sh cargohub|transhaul <commande wp-cli…>}"
shift

webistes_load_env_file "${ENV_FILE}" || die "Fichier .env manquant — lancer ./setup.sh"

docker info >/dev/null 2>&1 || die "Docker inaccessible"

root="${WORDPRESS_DATA_ROOT:-./data}"
if [[ "${root}" != /* ]]; then
  root="${WEBISTES_ROOT}/${root}"
fi

CLI_IMAGE="${WP_CLI_IMAGE:-wordpress:cli}"

case "${SITE}" in
  cargohub|cargohubmotors)
    DOCKER_NET="cargohub-motors-net"
    HTML="${root}/cargohub/html"
    DB_HOST="cargohub-db"
    DB_USER="${CARGOHUB_DB_USER:-wp_cargohub}"
    DB_PASS="${CARGOHUB_DB_PASSWORD:?CARGOHUB_DB_PASSWORD manquant}"
    DB_NAME="${CARGOHUB_DB_NAME:-wordpress}"
    ;;
  transhaul|transhaulmotors)
    DOCKER_NET="transhaul-motors-net"
    HTML="${root}/transhaul/html"
    DB_HOST="transhaul-db"
    DB_USER="${TRANS_HAUL_DB_USER:-wp_transhaul}"
    DB_PASS="${TRANS_HAUL_DB_PASSWORD:?TRANS_HAUL_DB_PASSWORD manquant}"
    DB_NAME="${TRANS_HAUL_DB_NAME:-wordpress}"
    ;;
  *)
    die "Site inconnu : ${SITE} (cargohub | transhaul)"
    ;;
esac

[[ -d "${HTML}" ]] || die "Volume WordPress absent : ${HTML}"
[[ $# -gt 0 ]] || die "Ajouter une commande wp-cli (ex. plugin list)"

log "WP-CLI (${SITE}) : wp $*"

docker run --rm \
  --network "${DOCKER_NET}" \
  -v "${HTML}:/var/www/html" \
  -e WORDPRESS_DB_HOST="${DB_HOST}" \
  -e WORDPRESS_DB_USER="${DB_USER}" \
  -e WORDPRESS_DB_PASSWORD="${DB_PASS}" \
  -e WORDPRESS_DB_NAME="${DB_NAME}" \
  "${CLI_IMAGE}" \
  wp --path=/var/www/html "$@"