#!/usr/bin/env bash
# Met à jour Google for WooCommerce (google-listings-and-ads) — fix bouton Continue ≥ 3.12.0.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SITE="${1:-transhaul}"
ZIP_URL="${GLA_ZIP_URL:-https://downloads.wordpress.org/plugin/google-listings-and-ads.latest-stable.zip}"

case "${SITE}" in
  transhaul*) WP_CONTAINER="transhaul-motors-wp" ;;
  cargohub*) WP_CONTAINER="cargohub-motors-wp" ;;
  *)
    echo "[gla] Site inconnu : ${SITE}" >&2
    exit 1
    ;;
esac

docker ps --format '{{.Names}}' | grep -qx "${WP_CONTAINER}" || {
  echo "[gla] Conteneur ${WP_CONTAINER} arrêté" >&2
  exit 1
}

HTML="$(docker inspect -f '{{range .Mounts}}{{if eq .Destination "/var/www/html"}}{{.Source}}{{end}}{{end}}' "${WP_CONTAINER}")"
PLUGINS="${HTML}/wp-content/plugins"
command -v unzip >/dev/null 2>&1 || { echo "[gla] apt install unzip" >&2; exit 1; }

TMP_ZIP="$(mktemp /tmp/gla.XXXXXX.zip)"
trap 'rm -f "${TMP_ZIP}"' EXIT

echo "[gla] Téléchargement ${ZIP_URL}…"
curl -fsSL "${ZIP_URL}" -o "${TMP_ZIP}"
unzip -oq "${TMP_ZIP}" -d "${PLUGINS}"
docker exec "${WP_CONTAINER}" chown -R www-data:www-data /var/www/html/wp-content/plugins/google-listings-and-ads 2>/dev/null || true

VER="$(grep -m1 'Version:' "${PLUGINS}/google-listings-and-ads/google-listings-and-ads.php" | sed 's/.*Version:[[:space:]]*//' | tr -d '\r')"
echo "[gla] Version installée : ${VER} (viser ≥ 3.12.0 pour bouton Continue)"
echo "[gla] Recharger : wp-admin → Marketing → Google"