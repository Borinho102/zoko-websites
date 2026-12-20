#!/usr/bin/env bash
# Certbot webroot pour admin.transhaulmotors.com (phpMyAdmin) — pas de www.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

STUNNEL_TLS_EMAIL="${STUNNEL_TLS_EMAIL:-}"
[[ -n "${STUNNEL_TLS_EMAIL}" ]] || die "STUNNEL_TLS_EMAIL requis"

DOMAIN="${PHPMYADMIN_ADMIN_HOST:-admin.transhaulmotors.com}"
PORT="${PHPMYADMIN_HTTP_PORT:-8092}"
CERTBOT_WEBROOT="${CERTBOT_WEBROOT:-/var/www/certbot}"
mkdir -p "${CERTBOT_WEBROOT}/.well-known/acme-challenge"

test_acme_host() {
  local host="$1"
  local token="pma-cert-$$"
  local url_path="/.well-known/acme-challenge/${token}"
  echo "ok" > "${CERTBOT_WEBROOT}${url_path}"
  if curl -sf --max-time 25 "http://${host}${url_path}" | grep -q ok; then
    rm -f "${CERTBOT_WEBROOT}${url_path}"
    return 0
  fi
  rm -f "${CERTBOT_WEBROOT}${url_path}"
  return 1
}

log "Vérification ACME pour ${DOMAIN} (DNS A/AAAA → ce VPS, Cloudflare DNS only si applicable)…"
test_acme_host "${DOMAIN}" || die "http://${DOMAIN}/.well-known/… inaccessible"

command -v certbot >/dev/null 2>&1 || apt install -y certbot

certbot certonly --webroot \
  -w "${CERTBOT_WEBROOT}" \
  -d "${DOMAIN}" \
  --email "${STUNNEL_TLS_EMAIL}" \
  --agree-tos \
  --non-interactive \
  --keep-until-expiring

bash "${SCRIPT_DIR}/render-phpmyadmin-nginx-auth.sh"
bash "${SCRIPT_DIR}/enable-site-ssl.sh" "${DOMAIN}" "${PORT}"
log "Terminé — https://${DOMAIN}"