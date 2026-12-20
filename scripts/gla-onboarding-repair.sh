#!/usr/bin/env bash
# Diagnostic + réparation bouton Continue GLA (étape 1) sur TransHaul / CargoHub.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITE="${1:-transhaul}"
MODE="${2:-diagnose}"
PHP_MEMORY="${WP_CLI_PHP_MEMORY:-512M}"
WP_CONTAINER="transhaul-motors-wp"
[[ "${SITE}" == cargohub* ]] && WP_CONTAINER="cargohub-motors-wp"

run_php() {
  local php_file="$1"
  docker cp "${php_file}" "${WP_CONTAINER}:/tmp/$(basename "${php_file}")"
  docker exec "${WP_CONTAINER}" test -f /tmp/wp-cli.phar || \
    docker exec "${WP_CONTAINER}" curl -fsSL -o /tmp/wp-cli.phar \
      https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
  docker exec "${WP_CONTAINER}" php -d "memory_limit=${PHP_MEMORY}" /tmp/wp-cli.phar \
    --path=/var/www/html --allow-root eval-file "/tmp/$(basename "${php_file}")"
}

case "${MODE}" in
  diagnose)
    echo "[gla] Diagnostic onboarding…"
    run_php "${SCRIPT_DIR}/gla-onboarding-diagnose.php"
    echo ""
    echo "Mise à jour plugin (≥ 3.12.0) : ./scripts/update-google-for-woocommerce.sh ${SITE}"
    echo "Réparation set_id : ./scripts/gla-onboarding-repair.sh ${SITE} repair"
    ;;
  repair)
    echo "[gla] Réparation set_id + cache (Ads/MC déjà connectés côté UI)…"
    "${SCRIPT_DIR}/update-google-for-woocommerce.sh" "${SITE}" || true
    run_php "${SCRIPT_DIR}/gla-onboarding-repair.php"
    echo "[gla] Ouvrir en navigation privée : …/wp-admin/admin.php?page=wc-admin&path=%2Fgoogle%2Fsetup-mc"
    ;;
  *)
    echo "Usage: $0 [transhaul|cargohub] [diagnose|repair]" >&2
    exit 1
    ;;
esac