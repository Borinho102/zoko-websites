#!/usr/bin/env bash
# Écrit le snippet nginx Basic Auth pour phpMyAdmin public (optionnel mais fortement recommandé).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

load_env

SNIPPET="/etc/nginx/snippets/webistes-phpmyadmin-auth.conf"
HTPASSWD="/etc/nginx/webistes-phpmyadmin.htpasswd"
mkdir -p /etc/nginx/snippets

USER="${PHPMYADMIN_BASIC_AUTH_USER:-admin}"
PASS="${PHPMYADMIN_BASIC_AUTH_PASSWORD:-}"

if [[ -n "${PASS}" ]]; then
  HASH="$(openssl passwd -apr1 "${PASS}")"
  printf '%s:%s\n' "${USER}" "${HASH}" > "${HTPASSWD}"
  chmod 640 "${HTPASSWD}"
  chown root:www-data "${HTPASSWD}" 2>/dev/null || true
  cat > "${SNIPPET}" <<EOF
# Couche nginx avant phpMyAdmin (mot de passe dans .env PHPMYADMIN_BASIC_AUTH_*).
auth_basic "phpMyAdmin";
auth_basic_user_file ${HTPASSWD};
EOF
  log "Basic Auth nginx activé pour phpMyAdmin (user ${USER})"
else
  cat > "${SNIPPET}" <<'EOF'
# Aucun Basic Auth — définir PHPMYADMIN_BASIC_AUTH_PASSWORD dans .env puis sudo ./setup.sh nginx
EOF
  warn "phpMyAdmin SANS Basic Auth nginx — définir PHPMYADMIN_BASIC_AUTH_PASSWORD dans .env et relancer nginx"
fi