#!/usr/bin/env bash
# Fix notice WooCommerce : MCP Adapter >= 0.7.2 (met à jour depuis wordpress.org).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITE="${1:-transhaul}"

MIN_VERSION="0.7.2"

log() { printf '[mcp-adapter] %s\n' "$*"; }

# 1. Mise à jour si le plugin est déjà installé.
if bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" plugin is-installed mcp-adapter 2>/dev/null; then
  log "Mise à jour MCP Adapter (minimum WooCommerce : ${MIN_VERSION})…"
  bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" plugin update mcp-adapter || true
else
  log "Installation MCP Adapter…"
  bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" plugin install mcp-adapter --activate
fi

# 2. Si la version reste < 0.7.2, réinstaller la dernière release zip.
VER="$(bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" plugin get mcp-adapter --field=version 2>/dev/null || echo 0)"
if bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" eval "echo version_compare('${VER}', '${MIN_VERSION}', '>=') ? 'ok' : 'old';" 2>/dev/null | grep -q old; then
  log "Version ${VER} encore trop ancienne — réinstallation forcée depuis wordpress.org…"
  bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" plugin install mcp-adapter --force --activate
fi

bash "${SCRIPT_DIR}/wp-cli-site.sh" "${SITE}" plugin get mcp-adapter --fields=name,status,version
log "Terminé — rafraîchir l’admin WordPress (Plugins)."