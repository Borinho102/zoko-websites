# Helpers partagés — scripts nginx webistes (VPS).
WEBISTES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
NGINX_DIR="${WEBISTES_ROOT}/nginx"
ENV_FILE="${WEBISTES_ROOT}/.env"
CERTBOT_WEBROOT="${CERTBOT_WEBROOT:-/var/www/certbot}"

log() { printf '[webistes-nginx] %s\n' "$*"; }
warn() { printf '[webistes-nginx] WARN: %s\n' "$*" >&2; }
die() { printf '[webistes-nginx] ERROR: %s\n' "$*" >&2; exit 1; }

require_root() {
  [[ "$(id -u)" -eq 0 ]] || die "Exécuter en root : sudo ./setup.sh nginx"
}

load_env() {
  [[ -f "${ENV_FILE}" ]] || die "Fichier .env manquant — lancer ./setup.sh d’abord"
  # shellcheck source=env.sh
  source "${WEBISTES_ROOT}/scripts/lib/env.sh"
  webistes_load_env_file "${ENV_FILE}" || die "Impossible de lire ${ENV_FILE}"
}

ensure_letsencrypt_nginx_tls_files() {
  if [[ ! -f /etc/letsencrypt/options-ssl-nginx.conf ]]; then
    mkdir -p /etc/letsencrypt
    curl -fsSL \
      https://raw.githubusercontent.com/certbot/certbot/master/certbot-nginx/certbot_nginx/_internal/tls_configs/options-ssl-nginx.conf \
      -o /etc/letsencrypt/options-ssl-nginx.conf || \
      die "options-ssl-nginx.conf introuvable — installer certbot"
  fi
  if [[ ! -f /etc/letsencrypt/ssl-dhparams.pem ]]; then
    openssl dhparam -out /etc/letsencrypt/ssl-dhparams.pem 2048 2>/dev/null || \
      die "Impossible de générer ssl-dhparams.pem"
  fi
}