#!/usr/bin/env bash
# Diagnostic Google Listings & Ads / WordPress.com (Jetpack services) — TransHaul ou CargoHub.
set -euo pipefail

DOMAIN="${1:-transhaulmotors.com}"
BASE="https://${DOMAIN}"

log() { printf '[gla-diag] %s\n' "$*"; }
check_code() {
  local label="$1"
  local url="$2"
  local code
  code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 25 "${url}" || echo 000)"
  if [[ "${code}" =~ ^(200|301|302|401|403)$ ]]; then
    log "OK ${code} — ${label}"
  else
    log "KO ${code} — ${label} — ${url}"
  fi
}

log "Domaine : ${BASE}"
check_code "REST index" "${BASE}/wp-json/"
check_code "WooCommerce REST" "${BASE}/wp-json/wc/v3/"
check_code "GLA Jetpack connected" "${BASE}/wp-json/wc/gla/jetpack/connected"
xmlrpc_code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 25 -X POST \
  -H 'Content-Type: text/xml' \
  -d '<?xml version="1.0"?><methodCall><methodName>system.listMethods</methodName></methodCall>' \
  "${BASE}/xmlrpc.php" || echo 000)"
if [[ "${xmlrpc_code}" == "200" ]]; then
  log "OK ${xmlrpc_code} — XML-RPC POST (Jetpack / sync)"
else
  log "KO ${xmlrpc_code} — XML-RPC POST — ${BASE}/xmlrpc.php"
fi
check_code "wc-admin (public)" "${BASE}/wp-admin/admin.php?page=wc-admin"

log "Si GLA Jetpack = 401/403 depuis Internet : normal sans cookie admin."
log "Si 404/000 sur wp-json ou xmlrpc : nginx, Cloudflare ou plugin de sécurité bloque — corriger avant GLA."
log "Page test GLA (admin connecté) : ${BASE}/wp-admin/admin.php?page=connection-test-admin-page"