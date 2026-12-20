# Fix courant : une ligne « /var/lib/zoko/wordpress » sans CLE= → WORDPRESS_DATA_ROOT=…
webistes_normalize_env_file() {
  local file="$1"
  local tmp="${file}.normalize.$$"
  local line trimmed fixed=0

  [[ -f "${file}" ]] || return 0

  while IFS= read -r line || [[ -n "${line}" ]]; do
    trimmed="$(printf '%s' "${line}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    if [[ -n "${trimmed}" && "${trimmed}" != \#* && "${trimmed}" == /* && "${trimmed}" != *=* ]]; then
      printf 'WORDPRESS_DATA_ROOT=%s\n' "${trimmed}"
      fixed=1
      printf '[webistes] .env : chemin seul converti en WORDPRESS_DATA_ROOT=%s\n' "${trimmed}" >&2
    elif [[ "${trimmed}" =~ ^([A-Za-z_][A-Za-z0-9_]*)=[[:space:]]*(.*)$ ]]; then
      # Fix: « CLE= /chemin » (espace après =) casse WORDPRESS_DATA_ROOT côté scripts hôte.
      printf '%s=%s\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}"
      fixed=1
    else
      printf '%s\n' "${line}"
    fi
  done < "${file}" > "${tmp}"

  if [[ "${fixed}" -eq 1 ]]; then
    mv "${tmp}" "${file}"
    chmod 600 "${file}" 2>/dev/null || true
  else
    rm -f "${tmp}"
  fi
}

# Chargement sécurisé du .env — n'exécute pas les lignes sans CLE=valeur (évite « Is a directory »).
webistes_load_env_file() {
  local file="$1"
  local line key val

  [[ -f "${file}" ]] || return 1
  webistes_normalize_env_file "${file}"

  while IFS= read -r line || [[ -n "${line}" ]]; do
  # Pas de source(.) : une ligne orpheline /chemin serait exécutée par le shell.
    line="${line%$'\r'}"
    [[ -z "${line}" ]] && continue
    [[ "${line}" =~ ^[[:space:]]*# ]] && continue
    if [[ ! "${line}" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      printf '[webistes] WARN: ligne .env ignorée (attendu CLE=valeur) : %s\n' "${line}" >&2
      continue
    fi
    key="${line%%=*}"
    val="${line#*=}"
    val="$(printf '%s' "${val}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    export "${key}=${val}"
  done < "${file}"
  return 0
}

webistes_env_get() {
  local file="$1"
  local key="$2"
  grep -E "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2- || true
}

# Remplit les mots de passe DB vides dans .env (édition manuelle oubliée).
webistes_ensure_db_passwords_in_file() {
  local file="$1"
  local gen
  gen() { openssl rand -base64 32 | tr -d '/+=' | head -c 32; }

  webistes_set_var_if_empty() {
    local k="$1"
    local v
    v="$(webistes_env_get "${file}" "${k}")"
    if [[ -z "${v}" ]]; then
      v="$(gen)"
      if [[ "$(uname -s)" == "Darwin" ]]; then
        sed -i '' "s|^${k}=.*|${k}=${v}|" "${file}" 2>/dev/null || echo "${k}=${v}" >> "${file}"
      else
        sed -i "s|^${k}=.*|${k}=${v}|" "${file}" 2>/dev/null || echo "${k}=${v}" >> "${file}"
      fi
      printf '[webistes] Secret généré pour %s dans %s\n' "${k}" "${file}"
    fi
  }

  webistes_set_var_if_empty CARGOHUB_DB_PASSWORD
  webistes_set_var_if_empty CARGOHUB_DB_ROOT_PASSWORD
  webistes_set_var_if_empty TRANS_HAUL_DB_PASSWORD
  webistes_set_var_if_empty TRANS_HAUL_DB_ROOT_PASSWORD
}