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
# Surcharge possible : ./setup.sh nginx --http-only
WEBISTES_SKIP_CERTBOT="${WEBISTES_SKIP_CERTBOT:-0}"
if [[ "${1:-}" == "--http-only" ]]; then
  WEBISTES_SKIP_CERTBOT=1
fi

SITE_BACKEND_HOST="${SITE_BACKEND_HOST:-127.0.0.1}"

mkdir -p "${CERTBOT_WEBROOT}/.well-known/acme-challenge"
chown -R www-data:www-data "${CERTBOT_WEBROOT}" 2>/dev/null || true

# Teste un hôte (apex ou www) en local nginx puis depuis Internet.
preflight_acme_host() {
  local host="$1"
  local token="preflight-$$-${host}"
  local url_path="/.well-known/acme-challenge/${token}"

  echo "ok" > "${CERTBOT_WEBROOT}${url_path}"

  if ! curl -sf --max-time 5 "http://127.0.0.1${url_path}" -H "Host: ${host}" | grep -q ok; then
    rm -f "${CERTBOT_WEBROOT}${url_path}"
    warn "ACME local nginx KO pour ${host}"
    return 1
  fi

  if ! curl -sf --max-time 20 "http://${host}${url_path}" | grep -q ok; then
    rm -f "${CERTBOT_WEBROOT}${url_path}"
    warn "ACME Internet KO pour ${host} (Cloudflare proxy orange ? → DNS only gris)"
    return 1
  fi

  rm -f "${CERTBOT_WEBROOT}${url_path}"
  return 0
}

preflight_acme_http() {
  local domain="$1"
  local ok_apex=0 ok_www=0

  preflight_acme_host "${domain}" && ok_apex=1
  preflight_acme_host "www.${domain}" && ok_www=1

  if [[ "${ok_apex}" -eq 1 && "${ok_www}" -eq 1 ]]; then
    log "Prévol ACME OK pour ${domain} et www.${domain}"
    return 0
  fi
  if [[ "${ok_apex}" -eq 1 && "${ok_www}" -eq 0 ]]; then
    warn "Apex OK mais pas www.${domain} — Certbot échouera tant que www n’est pas en DNS only vers ce VPS."
    warn "Test : curl -sS http://www.${domain}/.well-known/acme-challenge/ping-test"
    warn "Puis : sudo STUNNEL_TLS_EMAIL=… ./setup.sh cert transhaul"
  fi
  return 1
}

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
  [[ "${WEBISTES_SKIP_CERTBOT}" == "1" ]] && return 0
  [[ -n "${STUNNEL_TLS_EMAIL}" ]] || return 0

  if ! preflight_acme_http "${domain}"; then
    warn "Certbot ignoré pour ${domain} — corriger DNS/Cloudflare/nginx puis relancer."
    return 1
  fi

  log "Certbot pour ${domain} et www.${domain}…"
  command -v certbot >/dev/null 2>&1 || apt install -y certbot 2>/dev/null || die "Installer certbot"

  if ! certbot certonly --webroot \
    -w "${CERTBOT_WEBROOT}" \
    -d "${domain}" \
    -d "www.${domain}" \
    --email "${STUNNEL_TLS_EMAIL}" \
    --agree-tos \
    --non-interactive \
    --keep-until-expiring \
    --expand; then
    warn "Certbot a échoué pour ${domain} — journal : /var/log/letsencrypt/letsencrypt.log"
    warn "Relancer un seul site : sudo STUNNEL_TLS_EMAIL=… ./setup.sh cert cargohub|transhaul"
    return 1
  fi

  bash "${SCRIPT_DIR}/enable-site-ssl.sh" "${domain}" "${port}"
}

render_site_config "${CARGOHUB_DOMAIN:-cargohubmotors.com}" "${CARGOHUB_HTTP_PORT:-8090}"
render_site_config "${TRANS_HAUL_DOMAIN:-transhaulmotors.com}" "${TRANS_HAUL_HTTP_PORT:-8091}"

nginx -t
systemctl reload nginx

issue_cert_if_needed "${CARGOHUB_DOMAIN:-cargohubmotors.com}" "${CARGOHUB_HTTP_PORT:-8090}" || true
issue_cert_if_needed "${TRANS_HAUL_DOMAIN:-transhaulmotors.com}" "${TRANS_HAUL_HTTP_PORT:-8091}" || true

nginx -t
systemctl reload nginx

cat <<EOF

nginx configuré pour :
  https://${CARGOHUB_DOMAIN:-cargohubmotors.com}  → 127.0.0.1:${CARGOHUB_HTTP_PORT:-8090}
  https://${TRANS_HAUL_DOMAIN:-transhaulmotors.com} → 127.0.0.1:${TRANS_HAUL_HTTP_PORT:-8091}

Sans certificat : définir STUNNEL_TLS_EMAIL et relancer ./setup.sh nginx

EOF