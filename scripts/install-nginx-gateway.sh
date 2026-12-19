#!/usr/bin/env bash
# Reverse-proxy nginx → WordPress (cargohubmotors.com + transhaulmotors.com) + Certbot optionnel.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
load_env

command -v nginx >/dev/null 2>&1 || die "nginx requis sur le VPS"
command -v envsubst >/dev/null 2>&1 || die "apt install gettext-base"

STUNNEL_TLS_EMAIL="${STUNNEL_TLS_EMAIL:-}"
SITE_BACKEND_HOST="${SITE_BACKEND_HOST:-127.0.0.1}"

mkdir -p "${CERTBOT_WEBROOT}/.well-known/acme-challenge"
chown -R www-data:www-data "${CERTBOT_WEBROOT}" 2>/dev/null || true

render_site_config() {
  local domain="$1"
  local port="$2"
  local site="/etc/nginx/sites-available/${domain}"
  local enabled="/etc/nginx/sites-enabled/${domain}"
  local template

  export SITE_DOMAIN="${domain}"
  export SITE_BACKEND_HOST
  export SITE_BACKEND_PORT="${port}"
  export CERTBOT_WEBROOT

  if [[ -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ]]; then
    ensure_letsencrypt_nginx_tls_files
    template="${NGINX_DIR}/${domain}.https.conf.template"
    log "Config nginx HTTPS pour ${domain}"
  else
    template="${NGINX_DIR}/${domain}.http.conf.template"
    log "Config nginx HTTP → ${SITE_BACKEND_HOST}:${port} (${domain})"
  fi

  [[ -f "${template}" ]] || die "Template manquant : ${template}"

  envsubst '${SITE_DOMAIN} ${SITE_BACKEND_HOST} ${SITE_BACKEND_PORT} ${CERTBOT_WEBROOT}' \
    < "${template}" > "${site}"
  ln -sf "${site}" "${enabled}"
}

issue_cert_if_needed() {
  local domain="$1"
  local port="$2"
  if [[ -f "/etc/letsencrypt/live/${domain}/fullchain.pem" ]]; then
    return 0
  fi
  [[ -n "${STUNNEL_TLS_EMAIL}" ]] || return 0

  log "Certbot pour ${domain} et www.${domain}…"
  apt install -y certbot 2>/dev/null || true
  certbot certonly --webroot \
    -w "${CERTBOT_WEBROOT}" \
    -d "${domain}" \
    -d "www.${domain}" \
    --email "${STUNNEL_TLS_EMAIL}" \
    --agree-tos \
    --non-interactive \
    --keep-until-expiring

  bash "${SCRIPT_DIR}/enable-site-ssl.sh" "${domain}" "${port}"
}

render_site_config "${CARGOHUB_DOMAIN:-cargohubmotors.com}" "${CARGOHUB_HTTP_PORT:-8090}"
render_site_config "${TRANS_HAUL_DOMAIN:-transhaulmotors.com}" "${TRANS_HAUL_HTTP_PORT:-8091}"

nginx -t
systemctl reload nginx

issue_cert_if_needed "${CARGOHUB_DOMAIN:-cargohubmotors.com}" "${CARGOHUB_HTTP_PORT:-8090}"
issue_cert_if_needed "${TRANS_HAUL_DOMAIN:-transhaulmotors.com}" "${TRANS_HAUL_HTTP_PORT:-8091}"

nginx -t
systemctl reload nginx

cat <<EOF

nginx configuré pour :
  https://${CARGOHUB_DOMAIN:-cargohubmotors.com}  → 127.0.0.1:${CARGOHUB_HTTP_PORT:-8090}
  https://${TRANS_HAUL_DOMAIN:-transhaulmotors.com} → 127.0.0.1:${TRANS_HAUL_HTTP_PORT:-8091}

Sans certificat : définir STUNNEL_TLS_EMAIL et relancer ./setup.sh nginx

EOF