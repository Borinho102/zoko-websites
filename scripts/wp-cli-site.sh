#!/usr/bin/env bash
# WP-CLI sur CargoHub / TransHaul — exécution dans le conteneur WordPress (même /var/www/html que le site live).
# Version : container-exec-v2 (le log doit afficher le nom du conteneur, ex. transhaul-motors-wp).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WEBISTES_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${WEBISTES_ROOT}/.env"
# shellcheck source=lib/env.sh
source "${SCRIPT_DIR}/lib/env.sh"

WP_PATH="/var/www/html"
WP_CLI_PHAR="/tmp/wp-cli.phar"
WP_CLI_URL="${WP_CLI_URL:-https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar}"

log() { printf '[webistes-wp] %s\n' "$*"; }
die() { printf '[webistes-wp] ERROR: %s\n' "$*" >&2; exit 1; }

SITE="${1:?Usage: wp-cli-site.sh cargohub|transhaul <commande wp-cli…>}"
shift

webistes_load_env_file "${ENV_FILE}" || die "Fichier .env manquant — lancer ./setup.sh"
docker info >/dev/null 2>&1 || die "Docker inaccessible"
[[ $# -gt 0 ]] || die "Ajouter une commande wp-cli (ex. plugin list)"

case "${SITE}" in
  cargohub|cargohubmotors)
    WP_CONTAINER="${CARGOHUB_WP_CONTAINER:-cargohub-motors-wp}"
    COMPOSE_SERVICE="cargohub-wp"
    HTML_HINT="${WORDPRESS_DATA_ROOT:-./data}/cargohub/html"
    ;;
  transhaul|transhaulmotors)
    WP_CONTAINER="${TRANS_HAUL_WP_CONTAINER:-transhaul-motors-wp}"
    COMPOSE_SERVICE="transhaul-wp"
    HTML_HINT="${WORDPRESS_DATA_ROOT:-./data}/transhaul/html"
    ;;
  *)
    die "Site inconnu : ${SITE} (cargohub | transhaul)"
    ;;
esac

# Fix: wordpress:cli sur le chemin hôte peut être vide si WORDPRESS_DATA_ROOT ≠ montage réel du conteneur.
ensure_wp_container_running() {
  if docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}"; then
    return 0
  fi
  log "Démarrage ${COMPOSE_SERVICE}…"
  (cd "${WEBISTES_ROOT}" && docker compose --env-file "${ENV_FILE}" up -d "${COMPOSE_SERVICE}")
  sleep 3
  docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}" || \
    die "Conteneur ${WP_CONTAINER} absent — docker compose ps"
}

ensure_wp_core_in_container() {
  if docker exec "${WP_CONTAINER}" test -f "${WP_PATH}/wp-config.php"; then
    return 0
  fi
  local mount
  mount="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/www/html"}}{{.Source}}{{end}}{{end}}' "${WP_CONTAINER}" 2>/dev/null || true)"
  die "Pas de wp-config.php dans ${WP_CONTAINER}:${WP_PATH}. Montage hôte : ${mount:-?} — vérifier WORDPRESS_DATA_ROOT dans .env (attendu ~ ${HTML_HINT})"
}

ensure_wp_cli_phar() {
  if docker exec "${WP_CONTAINER}" test -f "${WP_CLI_PHAR}"; then
    return 0
  fi
  log "Téléchargement WP-CLI dans ${WP_CONTAINER}…"
  docker exec "${WP_CONTAINER}" sh -c "curl -fsSL '${WP_CLI_URL}' -o '${WP_CLI_PHAR}'"
  docker exec "${WP_CONTAINER}" test -f "${WP_CLI_PHAR}" || die "WP-CLI phar introuvable dans le conteneur"
}

log "WP-CLI (${SITE} / ${WP_CONTAINER}) : wp $*"
ensure_wp_container_running
ensure_wp_core_in_container
ensure_wp_cli_phar

exec docker exec -i "${WP_CONTAINER}" \
  php "${WP_CLI_PHAR}" --path="${WP_PATH}" --allow-root "$@"