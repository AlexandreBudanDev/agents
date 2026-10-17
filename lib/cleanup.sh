# shellcheck shell=bash
# =============================================================================
# cleanup.sh — filet de sécurité contre les stacks Docker oubliées.
# Un agent doit faire `agentctl stop` en fin de tâche, mais s'il plante, est
# interrompu ou oublie, ses conteneurs resteraient actifs. Ce module détecte et
# arrête :
#   1. les slots orphelins   : worktree supprimé → stack arrêtée, slot libéré ;
#   2. les slots inactifs    : aucune activité depuis AGENTCTL_IDLE_HOURS → stop ;
#   3. les stacks fantômes   : conteneurs <projet>-a<n> sans slot correspondant.
# Il est lancé automatiquement à chaque `agentctl start` et via `agentctl gc`.
# Les volumes sont conservés (reprise possible) : seul `stop --purge/--remove`
# les supprime.
# =============================================================================

AGENTCTL_IDLE_HOURS="${AGENTCTL_IDLE_HOURS:-4}"

# Arrête une stack par son nom de projet Compose, sans besoin du fichier compose.
down_stack_by_name() {
  local cmd
  cmd="$(compose_cmd)" || return 0
  # shellcheck disable=SC2086
  $cmd -p "$1" down --remove-orphans >&2 || warn "Arrêt de la stack $1 impossible"
}

# Vrai si le worktree a eu une activité (fichier modifié, commit, git add…)
# dans les N dernières heures, ou si le slot a été pris il y a moins de N heures.
slot_recently_active() {
  local n="$1" hours="$2" wt started now
  wt="$(slot_get_meta "$n" worktree)"
  started="$(slot_get_meta "$n" started)"
  now="$(date +%s)"
  [ -n "$started" ] && [ $((now - started)) -lt $((hours * 3600)) ] && return 0
  [ -n "$(find "$wt" -type f -mmin "-$((hours * 60))" \
      -not -path '*/node_modules/*' -not -path '*/vendor/*' -not -path '*/.venv/*' \
      -print 2>/dev/null | head -n1)" ] && return 0
  # Activité git (commit, add) : l'index vit dans le dépôt commun.
  [ -n "$(find "$(git -C "$wt" rev-parse --path-format=absolute --git-dir 2>/dev/null)" \
      -maxdepth 1 \( -name index -o -name HEAD \) -mmin "-$((hours * 60))" -print 2>/dev/null | head -n1)" ]
}

# Stoppe un slot (Docker down + libération) en réutilisant cmd_stop.
# Sous-shell : un `die` dans cmd_stop ne doit pas interrompre le nettoyage.
stop_slot() {
  local n="$1" wt
  wt="$(slot_get_meta "$n" worktree)"
  ( _PROJECT_DIR=""; cmd_stop "$(basename "$wt")" --project "$wt" ) \
    || { down_stack_by_name "$(slot_get_meta "$n" compose)"; rm -rf "${SLOTS_DIR:?}/$n"; }
}

cleanup_slots() {
  local idle_hours="$1" dir n wt
  for dir in "$SLOTS_DIR"/*; do
    [ -d "$dir" ] || continue
    n="$(basename "$dir")"
    wt="$(slot_get_meta "$n" worktree)"
    if [ -z "$wt" ] || [ ! -d "$wt" ]; then
      warn "Slot $n orphelin ($(cat "$dir/key" 2>/dev/null)) : stack arrêtée, slot libéré"
      [ -n "$(slot_get_meta "$n" compose)" ] && down_stack_by_name "$(slot_get_meta "$n" compose)"
      rm -rf "$dir"
    elif [ "$idle_hours" -gt 0 ] && ! slot_recently_active "$n" "$idle_hours"; then
      warn "Slot $n inactif depuis plus de ${idle_hours} h ($(cat "$dir/key")) : arrêt"
      stop_slot "$n"
    fi
  done
}

# Stacks <projet>-a<n> encore présentes alors qu'aucun slot ne les déclare.
# On ne touche qu'aux projets connus du kit (dossier dans workspaces/).
cleanup_ghost_stacks() {
  local name prefix dir known
  has_cmd "$DOCKER_BIN" || return 0
  "$DOCKER_BIN" ps -a --format '{{.Label "com.docker.compose.project"}}' 2>/dev/null | sort -u \
  | while IFS= read -r name; do
      case "$name" in *-a[0-9]|*-a[0-9][0-9]) ;; *) continue ;; esac
      prefix="${name%-a*}"
      [ -d "$WORKSPACES_DIR/$prefix" ] || continue
      known=0
      for dir in "$SLOTS_DIR"/*; do
        [ "$(slot_get_meta "$(basename "$dir")" compose)" = "$name" ] && known=1
      done
      if [ "$known" = 0 ]; then
        warn "Stack fantôme $name (aucun agent actif) : arrêt"
        down_stack_by_name "$name"
      fi
    done
}

run_cleanup() {
  mkdir -p "$SLOTS_DIR"
  cleanup_slots "$1"
  cleanup_ghost_stacks
}
