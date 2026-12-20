#!/usr/bin/env bash
# Fix notice WooCommerce : MCP Adapter >= 0.7.2 (met à jour depuis wordpress.org).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITE="${1:-transhaul}"

MIN_VERSION="0.7.2"
WP_CLI_URL="${WP_CLI_URL:-https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar}"

log() { printf '[mcp-adapter] %s\n' "$*"; }

# Méthode ZIP (hôte) — recommandée si WP-CLI affiche « Killed » (OOM).
if [[ "${1:-}" == "--zip" ]]; then
  exec bash "${SCRIPT_DIR}/install-mcp-adapter-zip.sh" "${2:-transhaul}"
fi

# Secours si scripts pas à jour sur le VPS : WP-CLI directement dans le conteneur WordPress.
run_wp_in_container_fallback() {
  local container="$1"
  shift
  log "Secours docker exec → ${container}"
  docker exec -i "${container}" bash -s -- "$@" <<EOSCRIPT
set -euo pipefail
WP_CLI_PHAR=/tmp/wp-cli.phar
if [[ ! -f "\${WP_CLI_PHAR}" ]]; then
  curl -fsSL '${WP_CLI_URL}' -o "\${WP_CLI_PHAR}"
fi
test -f /var/www/html/wp-config.php
php "\${WP_CLI_PHAR}" --path=/var/www/html --allow-root "\$@"
EOSCRIPT
}

wp_cli() {
  if grep -q 'container-exec-v2' "${SCRIPT_DIR}/wp-cli-site.sh" 2>/dev/null; then
    bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" "$@"
    return
  fi
  log "WARN: wp-cli-site.sh obsolète sur ce serveur — exécution directe dans Docker"
  local container="transhaul-motors-wp"
  [[ "${SITE}" == cargohub* ]] && container="cargohub-motors-wp"
  run_wp_in_container_fallback "${container}" "$@"
}

# 1. Mise à jour si le plugin est déjà installé (exit 0 = présent).
if wp_cli plugin is-installed mcp-adapter; then
  log "Mise à jour MCP Adapter (minimum WooCommerce : ${MIN_VERSION})…"
  wp_cli plugin update mcp-adapter || true
else
  log "Installation MCP Adapter…"
  wp_cli plugin install mcp-adapter --activate
fi

# 2. Si la version reste < 0.7.2, réinstaller la dernière release zip.
VER="$(wp_cli plugin get mcp-adapter --field=version 2>/dev/null || echo 0)"
if wp_cli eval "echo version_compare('${VER}', '${MIN_VERSION}', '>=') ? 'ok' : 'old';" 2>/dev/null | grep -q old; then
  log "Version ${VER} encore trop ancienne — réinstallation forcée depuis wordpress.org…"
  wp_cli plugin install mcp-adapter --force --activate
fi

wp_cli plugin get mcp-adapter --fields=name,status,version
log "Terminé — rafraîchir l’admin WordPress (Plugins)."