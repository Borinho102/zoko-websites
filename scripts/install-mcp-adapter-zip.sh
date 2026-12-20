#!/usr/bin/env bash
# Installe / met à jour MCP Adapter sans WP-CLI lourd (évite OOM « Killed » sur petits VPS).
# Télécharge le ZIP sur l’hôte, extrait dans wp-content/plugins, active avec wp-cli allégé.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WEBISTES_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
ENV_FILE="${WEBISTES_ROOT}/.env"
# shellcheck source=lib/env.sh
source "${SCRIPT_DIR}/lib/env.sh"

MIN_VERSION="${MCP_ADAPTER_MIN_VERSION:-0.7.2}"
ZIP_URL="${MCP_ADAPTER_ZIP_URL:-https://downloads.wordpress.org/plugin/mcp-adapter.latest-stable.zip}"
WP_CLI_URL="${WP_CLI_URL:-https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar}"
PHP_MEMORY="${WP_CLI_PHP_MEMORY:-512M}"

log() { printf '[mcp-adapter-zip] %s\n' "$*"; }
die() { printf '[mcp-adapter-zip] ERROR: %s\n' "$*" >&2; exit 1; }

SITE="${1:-transhaul}"

webistes_load_env_file "${ENV_FILE}" || die ".env manquant"

case "${SITE}" in
  transhaul|transhaulmotors)
    WP_CONTAINER="${TRANS_HAUL_WP_CONTAINER:-transhaul-motors-wp}"
    DEFAULT_HTML="${WORDPRESS_DATA_ROOT:-./data}/transhaul/html"
    ;;
  cargohub|cargohubmotors)
    WP_CONTAINER="${CARGOHUB_WP_CONTAINER:-cargohub-motors-wp}"
    DEFAULT_HTML="${WORDPRESS_DATA_ROOT:-./data}/cargohub/html"
    ;;
  *)
    die "Site inconnu : ${SITE}"
    ;;
esac

if [[ "${DEFAULT_HTML}" != /* ]]; then
  DEFAULT_HTML="${WEBISTES_ROOT}/${DEFAULT_HTML}"
fi

# Chemin réel = montage Docker (prioritaire sur .env si divergence).
HTML="${DEFAULT_HTML}"
if docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}"; then
  MOUNT="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/www/html"}}{{.Source}}{{end}}{{end}}' "${WP_CONTAINER}" 2>/dev/null || true)"
  [[ -n "${MOUNT}" ]] && HTML="${MOUNT}"
fi

PLUGINS="${HTML}/wp-content/plugins"
[[ -f "${HTML}/wp-config.php" ]] || die "WordPress introuvable : ${HTML}"
[[ -d "${PLUGINS}" ]] || die "Dossier plugins absent : ${PLUGINS}"

command -v unzip >/dev/null 2>&1 || die "Installer unzip (apt install unzip)"
command -v curl >/dev/null 2>&1 || die "curl requis"

TMP_ZIP="$(mktemp /tmp/mcp-adapter.XXXXXX.zip)"
trap 'rm -f "${TMP_ZIP}"' EXIT

log "Téléchargement ${ZIP_URL}…"
curl -fsSL "${ZIP_URL}" -o "${TMP_ZIP}"

log "Extraction vers ${PLUGINS}…"
unzip -oq "${TMP_ZIP}" -d "${PLUGINS}"

# Propriétaire www-data du conteneur WordPress (souvent uid 33).
if docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}"; then
  docker exec "${WP_CONTAINER}" chown -R www-data:www-data /var/www/html/wp-content/plugins/mcp-adapter 2>/dev/null || true
else
  chown -R 33:33 "${PLUGINS}/mcp-adapter" 2>/dev/null || true
fi

INSTALLED_VER=""
if [[ -f "${PLUGINS}/mcp-adapter/mcp-adapter.php" ]]; then
  INSTALLED_VER="$(grep -m1 'Version:' "${PLUGINS}/mcp-adapter/mcp-adapter.php" | sed 's/.*Version:[[:space:]]*//' | tr -d '\r')"
fi
log "Version extraite : ${INSTALLED_VER:-inconnue}"

# Activation via WP-CLI avec mémoire augmentée et sans charger tous les plugins.
activate_with_wp_cli() {
  docker exec "${WP_CONTAINER}" test -f /tmp/wp-cli.phar || \
    docker exec "${WP_CONTAINER}" curl -fsSL "${WP_CLI_URL}" -o /tmp/wp-cli.phar

  docker exec "${WP_CONTAINER}" php -d "memory_limit=${PHP_MEMORY}" /tmp/wp-cli.phar \
    --path=/var/www/html --allow-root \
    plugin activate mcp-adapter --skip-plugins --skip-themes
}

if docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}"; then
  log "Activation (wp-cli, memory_limit=${PHP_MEMORY}, --skip-plugins)…"
  if activate_with_wp_cli; then
    log "MCP Adapter activé."
  else
    warn_act="Activation wp-cli échouée (OOM possible) — activer manuellement : Extensions → MCP Adapter → Activer"
    printf '[mcp-adapter-zip] WARN: %s\n' "${warn_act}" >&2
  fi
else
  log "Conteneur ${WP_CONTAINER} arrêté — plugin installé sur disque ; activer après démarrage Docker."
fi

printf '\nMCP Adapter ≥ %s attendu par WooCommerce. Version fichiers : %s\n' "${MIN_VERSION}" "${INSTALLED_VER:-?}"