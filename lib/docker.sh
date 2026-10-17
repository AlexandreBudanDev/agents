# shellcheck shell=bash
# =============================================================================
# docker.sh — une stack Docker Compose isolée par agent.
# Isolation obtenue par :
#   - COMPOSE_PROJECT_NAME=<projet>-a<slot> → conteneurs, réseaux et volumes
#     nommés propres à l'agent (la BDD de l'agent n'est pas la tienne) ;
#   - variables de ports décalées de slot × 100 (APP_PORT=80 → 180 au slot 1).
# Les variables exportées priment sur le .env du projet pour l'interpolation
# Compose : on n'a donc jamais besoin de modifier le compose du projet.
# =============================================================================

compose_cmd() {
  if "$DOCKER_BIN" compose version >/dev/null 2>&1; then
    printf '%s compose\n' "$DOCKER_BIN"
  elif has_cmd docker-compose; then
    printf 'docker-compose\n'
  else
    return 1
  fi
}

# Fichiers compose par défaut (même ordre de découverte que Docker Compose).
default_compose_files() {
  local dir="$1" f
  for f in compose.yaml compose.yml docker-compose.yaml docker-compose.yml \
           compose.override.yaml compose.override.yml \
           docker-compose.override.yaml docker-compose.override.yml; do
    [ -f "$dir/$f" ] && printf '%s\n' "$f"
  done
}

compose_files_in() {
  if [ -n "$COMPOSE_FILES" ]; then
    printf '%s\n' $COMPOSE_FILES
  else
    default_compose_files "$1"
  fi
}

has_compose() {
  [ "$DOCKER" = "1" ] && [ -n "$(compose_files_in "$1")" ]
}

# Variables de port "NOM=défaut" : PORT_VARS si défini, sinon détection des
# motifs ${XXX_PORT:-1234} dans les fichiers compose.
port_vars_in() {
  local dir="$1" f
  if [ -n "$PORT_VARS" ]; then
    printf '%s\n' $PORT_VARS
    return 0
  fi
  for f in $(compose_files_in "$dir"); do
    [ -f "$dir/$f" ] || continue
    grep -oE '\$\{[A-Za-z0-9_]*PORT[A-Za-z0-9_]*:-[0-9]+\}' "$dir/$f" 2>/dev/null
  done | sed -E 's/^\$\{([^:]+):-([0-9]+)\}$/\1=\2/' | awk -F= '!seen[$1]++'
}

compose_project_name() {
  slugify "$PROJECT_NAME-a$1"
}

# Écrit <worktree>/.agent.env : identité de l'agent + ports décalés.
write_agent_env() {
  local wt="$1" slot="$2" role="$3" base="$4" offset line name def port
  offset=$((slot * AGENTCTL_PORT_STEP))
  {
    printf '# Généré par agentctl — ne pas committer, ne pas modifier.\n'
    printf "export AGENT_SLOT='%s'\n" "$slot"
    printf "export AGENT_TASK='%s'\n" "$TASK_SLUG"
    printf "export AGENT_ROLE='%s'\n" "$role"
    printf "export AGENT_PROJECT='%s'\n" "$PROJECT_NAME"
    printf "export AGENT_PROJECT_ROOT='%s'\n" "$PROJECT_ROOT"
    printf "export AGENT_WORKTREE='%s'\n" "$wt"
    printf "export AGENT_BRANCH='%s'\n" "$TASK_BRANCH"
    printf "export AGENT_BASE='%s'\n" "$base"
    printf "export AGENT_REVIEW_FILE='%s'\n" "$TASK_REVIEW_FILE"
    printf "export COMPOSE_PROJECT_NAME='%s'\n" "$(compose_project_name "$slot")"
    port_vars_in "$wt" | while IFS= read -r line; do
      name="${line%%=*}"; def="${line#*=}"
      port=$((def + offset))
      [ "$port" -le 65535 ] || die "Port hors limites pour $name : $port"
      printf "export %s='%s'\n" "$name" "$port"
    done
  } > "$wt/$AGENT_ENV_FILE"
}

# Lance une commande compose dans le worktree avec l'environnement de l'agent.
compose_in() {
  local wt="$1"; shift
  local cmd files="" f
  cmd="$(compose_cmd)" || die "Docker Compose introuvable (Docker/OrbStack est-il lancé ?)"
  for f in $(compose_files_in "$wt"); do files="$files -f $f"; done
  (
    cd "$wt" || exit 1
    set -a
    # shellcheck disable=SC1090
    . "./$AGENT_ENV_FILE"
    set +a
    # shellcheck disable=SC2086
    $cmd $files "$@"
  )
}

# Exécute une commande shell arbitraire dans le worktree avec l'env de l'agent.
run_in_agent_env() {
  local wt="$1" command="$2"
  (
    cd "$wt" || exit 1
    set -a
    # shellcheck disable=SC1090
    . "./$AGENT_ENV_FILE"
    set +a
    bash -c "$command"
  )
}
