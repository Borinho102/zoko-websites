#!/usr/bin/env bash
# Bascule le vhost nginx d’un site WordPress vers le template HTTPS.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root

SITE_DOMAIN="${1:?Usage: enable-site-ssl.sh <domaine> <backend_port>}"
SITE_BACKEND_PORT="${2:?backend port requis}"
SITE_BACKEND_HOST="${SITE_BACKEND_HOST:-127.0.0.1}"

[[ -f "/etc/letsencrypt/live/${SITE_DOMAIN}/fullchain.pem" ]] || \
  die "Certificat absent pour ${SITE_DOMAIN}"

command -v nginx >/dev/null 2>&1 || die "nginx non installé"
command -v envsubst >/dev/null 2>&1 || die "gettext-base (envsubst) requis"

ensure_letsencrypt_nginx_tls_files

HTTP_TEMPLATE="${NGINX_DIR}/${SITE_DOMAIN}.https.conf.template"
[[ -f "${HTTP_TEMPLATE}" ]] || die "Template HTTPS introuvable : ${HTTP_TEMPLATE}"

SITE="/etc/nginx/sites-available/${SITE_DOMAIN}"
export SITE_DOMAIN SITE_BACKEND_HOST SITE_BACKEND_PORT CERTBOT_WEBROOT
envsubst '${SITE_DOMAIN} ${SITE_BACKEND_HOST} ${SITE_BACKEND_PORT} ${CERTBOT_WEBROOT}' \
  < "${HTTP_TEMPLATE}" > "${SITE}"

nginx -t
systemctl reload nginx
log "HTTPS activé — https://${SITE_DOMAIN}"