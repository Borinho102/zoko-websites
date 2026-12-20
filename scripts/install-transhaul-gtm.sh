#!/usr/bin/env bash
# Déploie GTM TransHaul sans attendre git sur le VPS : mu-plugin + .env + recreate conteneur.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${ROOT}/.env"
GTM_ID="${TRANS_HAUL_GTM_ID:-GTM-WTHKK84K}"

# shellcheck source=lib/env.sh
source "${ROOT}/scripts/lib/env.sh"
webistes_load_env_file "${ENV_FILE}" 2>/dev/null || true
GTM_ID="${TRANS_HAUL_GTM_ID:-${GTM_ID}}"

HTML="${WORDPRESS_DATA_ROOT:-/var/lib/zoko/wordpress}"
[[ "${HTML}" != /* ]] && HTML="${ROOT}/${HTML}"
MU="${HTML}/transhaul/html/wp-content/mu-plugins"
mkdir -p "${MU}"
cp "${ROOT}/mu-plugins/zoko-google-tag-manager.php" "${MU}/"
chown -R 33:33 "${MU}" 2>/dev/null || true

if [[ -f "${ENV_FILE}" ]]; then
  if grep -q '^TRANS_HAUL_GTM_ID=' "${ENV_FILE}"; then
    sed -i "s|^TRANS_HAUL_GTM_ID=.*|TRANS_HAUL_GTM_ID=${GTM_ID}|" "${ENV_FILE}"
  else
    echo "TRANS_HAUL_GTM_ID=${GTM_ID}" >> "${ENV_FILE}"
  fi
fi

cd "${ROOT}"
docker compose --env-file "${ENV_FILE}" up -d transhaul-wp

echo "[gtm] ID ${GTM_ID} — vérifier source page : googletagmanager.com/gtm.js?id=${GTM_ID}"