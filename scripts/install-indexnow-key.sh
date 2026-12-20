#!/usr/bin/env bash
# Dépose le fichier de vérification IndexNow à la racine WordPress (protocole Bing/Yandex).
# Usage (sur le VPS, depuis le dépôt zoko-websites) :
#   INDEXNOW_KEY=cded6f1a0aa298fe1040a97f4edbdf40 INDEXNOW_SITE=transhaul ./scripts/install-indexnow-key.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WEBISTES_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# shellcheck source=scripts/lib/env.sh
source "${SCRIPT_DIR}/lib/env.sh"
webistes_normalize_env_file "${WEBISTES_ROOT}/.env"
webistes_load_env_file "${WEBISTES_ROOT}/.env"

INDEXNOW_KEY="${INDEXNOW_KEY:?INDEXNOW_KEY requis (32 caractères hex)}"
INDEXNOW_SITE="${INDEXNOW_SITE:-transhaul}"

if [[ ! "${INDEXNOW_KEY}" =~ ^[a-f0-9]{32}$ ]]; then
  echo "[indexnow] Clé invalide : attendu 32 caractères hexadécimaux." >&2
  exit 1
fi

root="${WORDPRESS_DATA_ROOT:-./data}"
if [[ "${root}" != /* ]]; then
  root="${WEBISTES_ROOT}/${root}"
fi

html="${root}/${INDEXNOW_SITE}/html"
key_file="${html}/${INDEXNOW_KEY}.txt"

mkdir -p "${html}"
# Contenu du fichier = la clé seule (spec IndexNow).
printf '%s\n' "${INDEXNOW_KEY}" > "${key_file}"
chmod 644 "${key_file}"

echo "[indexnow] Fichier créé : ${key_file}"
echo "[indexnow] URL publique : https://$( [[ "${INDEXNOW_SITE}" == transhaul ]] && echo "${TRANS_HAUL_DOMAIN:-transhaulmotors.com}" || echo "${CARGOHUB_DOMAIN:-cargohubmotors.com}" )/${INDEXNOW_KEY}.txt"
echo "[indexnow] Test : curl -sS \"https://.../${INDEXNOW_KEY}.txt\" doit afficher la clé."