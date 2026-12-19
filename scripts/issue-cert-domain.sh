#!/usr/bin/env bash
# Certbot webroot pour un seul site (après correction DNS www).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

STUNNEL_TLS_EMAIL="${STUNNEL_TLS_EMAIL:-}"
[[ -n "${STUNNEL_TLS_EMAIL}" ]] || die "STUNNEL_TLS_EMAIL requis (ex. admin@transhaulmotors.com)"

SITE_KEY="${1:?Usage: issue-cert-domain.sh cargohub|transhaul}"

case "${SITE_KEY}" in
  cargohub|cargohubmotors)
    DOMAIN="${CARGOHUB_DOMAIN:-cargohubmotors.com}"
    PORT="${CARGOHUB_HTTP_PORT:-8090}"
    ;;
  transhaul|transhaulmotors)
    DOMAIN="${TRANS_HAUL_DOMAIN:-transhaulmotors.com}"
    PORT="${TRANS_HAUL_HTTP_PORT:-8091}"
    ;;
  *)
    die "Site inconnu: ${SITE_KEY} (cargohub | transhaul)"
    ;;
esac

CERTBOT_WEBROOT="${CERTBOT_WEBROOT:-/var/www/certbot}"
mkdir -p "${CERTBOT_WEBROOT}/.well-known/acme-challenge"

test_acme_host() {
  local host="$1"
  local token="cert-test-$$-${host}"
  local url_path="/.well-known/acme-challenge/${token}"

  echo "ok" > "${CERTBOT_WEBROOT}${url_path}"
  if curl -sf --max-time 20 "http://${host}${url_path}" | grep -q ok; then
    rm -f "${CERTBOT_WEBROOT}${url_path}"
    return 0
  fi
  rm -f "${CERTBOT_WEBROOT}${url_path}"
  return 1
}

log "Vérification ACME pour ${DOMAIN}…"
test_acme_host "${DOMAIN}" || die "http://${DOMAIN}/.well-known/… inaccessible — DNS / Cloudflare (gris) ?"

WWW_OK=1
if test_acme_host "www.${DOMAIN}"; then
  log "ACME OK pour www.${DOMAIN}"
else
  WWW_OK=0
  warn "www.${DOMAIN} ne sert pas le challenge — Cloudflare : enregistrement www en DNS only (gris)"
  die "Corriger www puis relancer : sudo STUNNEL_TLS_EMAIL=… ./setup.sh cert ${SITE_KEY}"
fi

command -v certbot >/dev/null 2>&1 || apt install -y certbot

CERT_ARGS=(-d "${DOMAIN}" -d "www.${DOMAIN}")
if [[ -f "/etc/letsencrypt/live/${DOMAIN}/fullchain.pem" ]]; then
  log "Certificat existant — renouvellement / ajout SAN si besoin…"
fi

certbot certonly --webroot \
  -w "${CERTBOT_WEBROOT}" \
  "${CERT_ARGS[@]}" \
  --email "${STUNNEL_TLS_EMAIL}" \
  --agree-tos \
  --non-interactive \
  --keep-until-expiring \
  --expand

bash "${SCRIPT_DIR}/enable-site-ssl.sh" "${DOMAIN}" "${PORT}"
log "Terminé — https://${DOMAIN}"