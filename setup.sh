#!/usr/bin/env bash
# Deux WordPress isolés (CargoHub + TransHaul) — Docker + option nginx/Certbot sur VPS.
set -euo pipefail

WEBISTES_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${WEBISTES_ROOT}/.env"
SCRIPTS_DIR="${WEBISTES_ROOT}/scripts"
# shellcheck source=scripts/lib/env.sh
source "${SCRIPTS_DIR}/lib/env.sh"

log() { printf '[webistes] %s\n' "$*"; }
warn() { printf '[webistes] WARN: %s\n' "$*" >&2; }
die() { printf '[webistes] ERROR: %s\n' "$*" >&2; exit 1; }

gen_secret() {
  openssl rand -base64 32 | tr -d '/+=' | head -c 32
}

ensure_docker() {
  command -v docker >/dev/null 2>&1 || die "Docker requis — https://docs.docker.com/get-docker/"
  docker info >/dev/null 2>&1 || die "Docker daemon inaccessible — démarrer Docker Desktop ou le service docker"
  docker compose version >/dev/null 2>&1 || die "docker compose (plugin v2) requis"
}

load_dotenv() {
  webistes_load_env_file "${ENV_FILE}" || die "Fichier .env introuvable — copier .env.example"
}

ensure_env_file() {
  if [[ -f "${ENV_FILE}" ]]; then
    webistes_ensure_db_passwords_in_file "${ENV_FILE}"
    return 0
  fi
  [[ -f "${WEBISTES_ROOT}/.env.example" ]] || die ".env.example introuvable"
  cp "${WEBISTES_ROOT}/.env.example" "${ENV_FILE}"
  chmod 600 "${ENV_FILE}" 2>/dev/null || true

  local p1 p2 p3 p4
  p1="$(gen_secret)"
  p2="$(gen_secret)"
  p3="$(gen_secret)"
  p4="$(gen_secret)"

  if [[ "$(uname -s)" == "Darwin" ]]; then
    sed -i '' "s|^CARGOHUB_DB_PASSWORD=.*|CARGOHUB_DB_PASSWORD=${p1}|" "${ENV_FILE}"
    sed -i '' "s|^CARGOHUB_DB_ROOT_PASSWORD=.*|CARGOHUB_DB_ROOT_PASSWORD=${p2}|" "${ENV_FILE}"
    sed -i '' "s|^TRANS_HAUL_DB_PASSWORD=.*|TRANS_HAUL_DB_PASSWORD=${p3}|" "${ENV_FILE}"
    sed -i '' "s|^TRANS_HAUL_DB_ROOT_PASSWORD=.*|TRANS_HAUL_DB_ROOT_PASSWORD=${p4}|" "${ENV_FILE}"
  else
    sed -i "s|^CARGOHUB_DB_PASSWORD=.*|CARGOHUB_DB_PASSWORD=${p1}|" "${ENV_FILE}"
    sed -i "s|^CARGOHUB_DB_ROOT_PASSWORD=.*|CARGOHUB_DB_ROOT_PASSWORD=${p2}|" "${ENV_FILE}"
    sed -i "s|^TRANS_HAUL_DB_PASSWORD=.*|TRANS_HAUL_DB_PASSWORD=${p3}|" "${ENV_FILE}"
    sed -i "s|^TRANS_HAUL_DB_ROOT_PASSWORD=.*|TRANS_HAUL_DB_ROOT_PASSWORD=${p4}|" "${ENV_FILE}"
  fi
  log "Secrets DB générés → ${ENV_FILE}"
}

ensure_data_dirs() {
  load_dotenv
  local root="${WORDPRESS_DATA_ROOT:-./data}"
  # Chemin absolu VPS (/var/lib/…) vs relatif local (./data).
  if [[ "${root}" != /* ]]; then
    root="${WEBISTES_ROOT}/${root}"
  fi
  mkdir -p \
    "${root}/cargohub/db" \
    "${root}/cargohub/html" \
    "${root}/transhaul/db" \
    "${root}/transhaul/html"
}

wait_for_http() {
  local port="$1"
  local label="$2"
  local i
  for i in $(seq 1 90); do
    if curl -sf --max-time 3 "http://127.0.0.1:${port}/" >/dev/null 2>&1; then
      log "${label} répond sur :${port}"
      return 0
    fi
    sleep 2
  done
  warn "${label} ne répond pas encore sur :${port} — voir: docker compose logs ${label}"
  return 1
}

cmd_up() {
  ensure_docker
  ensure_env_file
  ensure_data_dirs
  cd "${WEBISTES_ROOT}"

  load_dotenv
  : "${CARGOHUB_DB_PASSWORD:?CARGOHUB_DB_PASSWORD manquant — voir ${ENV_FILE}}"
  : "${CARGOHUB_DB_ROOT_PASSWORD:?CARGOHUB_DB_ROOT_PASSWORD manquant}"
  : "${TRANS_HAUL_DB_PASSWORD:?TRANS_HAUL_DB_PASSWORD manquant}"
  : "${TRANS_HAUL_DB_ROOT_PASSWORD:?TRANS_HAUL_DB_ROOT_PASSWORD manquant}"

  log "Pull des images WordPress / MariaDB / phpMyAdmin…"
  docker compose --env-file "${ENV_FILE}" pull
  log "Démarrage des conteneurs…"
  docker compose --env-file "${ENV_FILE}" up -d

  wait_for_http "${CARGOHUB_HTTP_PORT:-8090}" "cargohub-wp" || true
  wait_for_http "${TRANS_HAUL_HTTP_PORT:-8091}" "transhaul-wp" || true

  docker compose --env-file "${ENV_FILE}" ps

  cat <<EOF

Stacks WordPress démarrées dans ${WEBISTES_ROOT}

  CargoHub  : http://127.0.0.1:${CARGOHUB_HTTP_PORT:-8090}  (domaine public : https://${CARGOHUB_DOMAIN:-cargohubmotors.com})
  TransHaul : http://127.0.0.1:${TRANS_HAUL_HTTP_PORT:-8091}  (domaine public : https://${TRANS_HAUL_DOMAIN:-transhaulmotors.com})
  phpMyAdmin : http://127.0.0.1:${PHPMYADMIN_HTTP_PORT:-8092}  |  public : https://${PHPMYADMIN_ADMIN_HOST:-admin.transhaulmotors.com}

Données : WORDPRESS_DATA_ROOT=${WORDPRESS_DATA_ROOT:-./data}
Secrets : ${ENV_FILE}

Assistant WordPress (une fois par site) :
  - Ouvrir l’URL locale ou le domaine public après nginx/TLS
  - Base de données : hôte = nom du service Docker (cargohub-db / transhaul-db) — déjà configuré si vous utilisez l’install auto WordPress
  - Les identifiants MySQL sont dans ${ENV_FILE} (variables CARGOHUB_DB_* / TRANS_HAUL_DB_*)

VPS — TLS + domaines :
  sudo STUNNEL_TLS_EMAIL=you@example.com ${WEBISTES_ROOT}/setup.sh nginx

EOF
}

cmd_nginx() {
  [[ -x "${SCRIPTS_DIR}/install-nginx-gateway.sh" ]] || die "Script nginx manquant"
  exec bash "${SCRIPTS_DIR}/install-nginx-gateway.sh" "${1:-}"
}

cmd_cert() {
  [[ -f "${ENV_FILE}" ]] && webistes_normalize_env_file "${ENV_FILE}"
  local site="${1:?Usage: ./setup.sh cert cargohub|transhaul|admin}"
  if [[ "${site}" == "admin" || "${site}" == "phpmyadmin" ]]; then
    [[ -x "${SCRIPTS_DIR}/issue-cert-phpmyadmin-admin.sh" ]] || die "Script cert admin manquant"
    exec bash "${SCRIPTS_DIR}/issue-cert-phpmyadmin-admin.sh"
  fi
  [[ -x "${SCRIPTS_DIR}/issue-cert-domain.sh" ]] || die "Script cert manquant"
  exec bash "${SCRIPTS_DIR}/issue-cert-domain.sh" "${site}"
}

cmd_down() {
  cd "${WEBISTES_ROOT}"
  docker compose --env-file "${ENV_FILE}" down
}

usage() {
  cat <<EOF
Usage: ./setup.sh [commande]

  (défaut)   Démarre Docker (génère .env si besoin)
  nginx      Configure nginx + Certbot si STUNNEL_TLS_EMAIL (root, VPS)
  nginx --http-only   nginx sans Certbot (proxy HTTP seulement)
  cert cargohub|transhaul|admin   Certbot + HTTPS (admin = phpMyAdmin admin.transhaulmotors.com)
  down       Arrête les conteneurs
  help       Cette aide

EOF
}

main() {
  local cmd="${1:-up}"
  local nginx_arg="${2:-}"
  case "${cmd}" in
    up|start|"")
      cmd_up
      ;;
    nginx|gateway)
      cmd_nginx "${nginx_arg}"
      ;;
    cert)
      cmd_cert "${nginx_arg}"
      ;;
    down|stop)
      cmd_down
      ;;
    help|-h|--help)
      usage
      ;;
    *)
      die "Commande inconnue: ${cmd} — ./setup.sh help"
      ;;
  esac
}

# set -u : éviter "${@}" vide sur certaines versions bash.
main "${1:-up}" "${2:-}"