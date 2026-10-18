# shellcheck shell=bash
# =============================================================================
# commands.sh — implémentation des sous-commandes d'agentctl.
# Chaque cmd_* parse ses options puis orchestre les modules slots/worktree/docker.
# =============================================================================

# Gère --project <chemin> commun à toutes les commandes liées à un projet.
_PROJECT_DIR=""
_take_project_opt() {
  if [ "${1:-}" = "--project" ]; then
    [ -n "${2:-}" ] || die "--project attend un chemin"
    _PROJECT_DIR="$2"
    return 0
  fi
  return 1
}

_require_task_arg() {
  [ -n "${1:-}" ] || die "Identifiant de tâche manquant. Exemple : agentctl $2 auth-refresh-token"
}

# --- init --------------------------------------------------------------------
cmd_init() {
  while [ $# -gt 0 ]; do
    _take_project_opt "$@" && { shift 2; continue; }
    die "Option inconnue pour init : $1"
  done
  resolve_project "${_PROJECT_DIR:-$PWD}"
  local conf="$PROJECT_ROOT/$PROJECT_CONF_FILE" ports files
  [ -f "$conf" ] && die "$conf existe déjà"
  files="$(compose_files_in "$PROJECT_ROOT" | tr '\n' ' ' | sed 's/ $//')"
  ports="$(port_vars_in "$PROJECT_ROOT" | tr '\n' ' ' | sed 's/ $//')"
  sed -e "s|@COMPOSE_FILES@|$files|" -e "s|@PORT_VARS@|$ports|" \
      -e "s|@DOCKER@|$([ -n "$files" ] && echo 1 || echo 0)|" \
      "$AGENTS_HOME/templates/agents.conf" > "$conf"
  ok "Créé : $conf"
  [ -n "$ports" ] && log "Ports détectés : $ports" || warn "Aucun port paramétrable détecté (voir agentctl doctor)"
}

# --- start -------------------------------------------------------------------
cmd_start() {
  local task="" role="dev" base="" no_docker=0 no_setup=0
  while [ $# -gt 0 ]; do
    _take_project_opt "$@" && { shift 2; continue; }
    case "$1" in
      --role) role="${2:?--role attend une valeur}"; shift 2 ;;
      --base) base="${2:?--base attend une référence git}"; shift 2 ;;
      --no-docker) no_docker=1; shift ;;
      --no-setup) no_setup=1; shift ;;
      -*) die "Option inconnue pour start : $1" ;;
      *) [ -z "$task" ] || die "Une seule tâche à la fois"; task="$1"; shift ;;
    esac
  done
  _require_task_arg "$task" start
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$task"

  # 0. Filet de sécurité : ferme les stacks oubliées avant d'en ouvrir une
  [ "${AGENTCTL_AUTO_GC:-1}" = 1 ] && run_cleanup "$AGENTCTL_IDLE_HOURS"

  # 1. Réservation du slot (libéré si la suite échoue sur une tâche neuve)
  local slot had_slot=0
  slot_of_key "$TASK_KEY" >/dev/null && had_slot=1
  slot="$(acquire_slot "$TASK_KEY")" || {
    printf '\nAgents actifs :\n' >&2; cmd_list >&2
    die "Limite de $AGENTCTL_MAX_SLOTS agents simultanés atteinte. Arrête-en un : agentctl stop <tâche>"
  }
  [ "$had_slot" = 1 ] || trap 'release_slot "$TASK_KEY"' EXIT

  # 2. Worktree + fichiers locaux + environnement de l'agent
  [ -n "$base" ] || base="$(default_base_ref)"
  ensure_worktree "$TASK_WORKTREE" "$TASK_BRANCH" "$base"
  if [ "$WORKTREE_CREATED" = 0 ]; then
    base="$(agent_env_get "$TASK_WORKTREE" AGENT_BASE || true)"
    [ -n "$base" ] || base="$(default_base_ref)"
  fi
  ensure_git_excludes
  copy_local_files "$TASK_WORKTREE"
  write_agent_env "$TASK_WORKTREE" "$slot" "$role" "$base"
  slot_set_meta "$slot" "worktree=$TASK_WORKTREE" "role=$role" \
    "since=$(date '+%Y-%m-%d %H:%M')" "started=$(date +%s)" "compose=$(compose_project_name "$slot")"

  # 3. Installation des dépendances (première création uniquement)
  if [ "$WORKTREE_CREATED" = 1 ] && [ "$no_setup" = 0 ] && [ -n "$SETUP_CMD" ]; then
    log "Setup : $SETUP_CMD"
    run_in_agent_env "$TASK_WORKTREE" "$SETUP_CMD" || die "Échec du SETUP_CMD"
  fi

  # 4. Stack Docker isolée
  if [ "$no_docker" = 0 ] && has_compose "$TASK_WORKTREE"; then
    log "Démarrage Docker ($(compose_project_name "$slot"))"
    compose_in "$TASK_WORKTREE" up -d --build >&2 || die "Échec de docker compose up"
    if [ -n "$POST_UP_CMD" ]; then
      log "Post-up : $POST_UP_CMD"
      run_in_agent_env "$TASK_WORKTREE" "$POST_UP_CMD" || warn "POST_UP_CMD a échoué"
    fi
  fi

  trap - EXIT
  ok "Agent prêt (slot $slot/$AGENTCTL_MAX_SLOTS)"
  _print_task_summary "$slot"
}

_print_task_summary() {
  printf 'SLOT=%s\n' "$1"
  printf 'WORKTREE=%s\n' "$TASK_WORKTREE"
  printf 'BRANCH=%s\n' "$TASK_BRANCH"
  printf 'COMPOSE_PROJECT_NAME=%s\n' "$(compose_project_name "$1")"
  grep -E '^export [A-Za-z0-9_]*PORT[A-Za-z0-9_]*=' "$TASK_WORKTREE/$AGENT_ENV_FILE" \
    | sed -E "s/^export //; s/'//g"
  [ -n "$TEST_CMD" ] && printf 'TEST_CMD=%s\n' "$TEST_CMD"
  printf 'NEXT=cd %s && source %s\n' "$TASK_WORKTREE" "$AGENT_ENV_FILE"
}

# --- stop --------------------------------------------------------------------
cmd_stop() {
  local task="" remove=0 purge=0 force=0
  while [ $# -gt 0 ]; do
    _take_project_opt "$@" && { shift 2; continue; }
    case "$1" in
      --all) _stop_all; return ;;
      --remove) remove=1; purge=1; shift ;;
      --purge) purge=1; shift ;;
      --force) force=1; shift ;;
      -*) die "Option inconnue pour stop : $1" ;;
      *) task="$1"; shift ;;
    esac
  done
  _require_task_arg "$task" stop
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$task"

  # 1. Arrêt Docker (volumes conservés sauf --purge / --remove)
  if [ -f "$TASK_WORKTREE/$AGENT_ENV_FILE" ] && has_compose "$TASK_WORKTREE" && compose_cmd >/dev/null; then
    log "Arrêt Docker de $TASK_KEY"
    if [ "$purge" = 1 ]; then
      compose_in "$TASK_WORKTREE" down -v --remove-orphans >&2 || warn "docker compose down a échoué"
    else
      compose_in "$TASK_WORKTREE" down --remove-orphans >&2 || warn "docker compose down a échoué"
    fi
  fi

  # 2. Suppression du worktree (la branche agent/<tâche> est conservée)
  if [ "$remove" = 1 ] && [ -d "$TASK_WORKTREE" ]; then
    if worktree_is_dirty "$TASK_WORKTREE" && [ "$force" = 0 ]; then
      die "Le worktree contient des modifications non commitées. Commite-les ou ajoute --force."
    fi
    git -C "$PROJECT_ROOT" worktree remove --force "$TASK_WORKTREE" \
      || die "Suppression du worktree impossible"
    ok "Worktree supprimé (branche $TASK_BRANCH conservée)"
  fi

  release_slot "$TASK_KEY"
  ok "Slot libéré pour $TASK_KEY ($(count_slots)/$AGENTCTL_MAX_SLOTS utilisés)"
}

# --- list --------------------------------------------------------------------
cmd_list() {
  local dir n key
  mkdir -p "$SLOTS_DIR"
  printf '%-5s %-36s %-14s %-17s %s\n' SLOT TÂCHE RÔLE DEPUIS WORKTREE
  for dir in "$SLOTS_DIR"/*; do
    [ -f "$dir/key" ] || continue
    n="$(basename "$dir")"; key="$(cat "$dir/key")"
    printf '%-5s %-36s %-14s %-17s %s\n' "$n" "$key" "$(slot_get_meta "$n" role)" \
      "$(slot_get_meta "$n" since)" "$(slot_get_meta "$n" worktree)"
  done
  printf '%s/%s slots utilisés\n' "$(count_slots)" "$AGENTCTL_MAX_SLOTS"
}

# --- agents : définitions installées par install.sh dans chaque outil -------
cmd_agents() {
  local tool dir f mode desc n=0 tools=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --claude|--gemini|--copilot) tools="$tools ${1#--}"; shift ;;
      *) die "Option inconnue pour agents : $1 (--claude, --gemini, --copilot)" ;;
    esac
  done
  printf '%-8s %-24s %-6s %s\n' OUTIL AGENT MODE DESCRIPTION
  for tool in ${tools:-claude gemini copilot}; do   # mêmes dossiers que TARGETS dans install.sh
    dir="$HOME/.$tool/agents"
    for f in "$dir"/*; do
      if [ -L "$f" ]; then
        case "$(readlink "$f")" in "$AGENTS_HOME"/*) mode="lien" ;; *) continue ;; esac
      elif [ -f "$f" ] && grep -q '<!-- agents-kit -->' "$f" 2>/dev/null; then
        mode="copie"
      else
        continue
      fi
      # Première phrase du champ description du frontmatter.
      desc="$(sed -n 's/^description: *"\{0,1\}\([^.]*\.\{0,1\}\).*/\1/p' "$f" | head -1)"
      f="$(basename "$f")"
      printf '%-8s %-24s %-6s %s\n' "$tool" "${f%%.*}" "$mode" "$desc"
      n=$((n + 1))
    done
  done
  [ "$n" -gt 0 ] || warn "Aucun agent installé : lance $AGENTS_HOME/install.sh"
}

# Arrête tous les agents actifs (tous projets) : Docker down + slots libérés.
_stop_all() {
  local dir
  for dir in "$SLOTS_DIR"/*; do
    [ -d "$dir" ] && stop_slot "$(basename "$dir")"
  done
  ok "Tous les agents sont arrêtés ($(count_slots)/$AGENTCTL_MAX_SLOTS utilisés)"
}

# --- gc : ferme les stacks orphelines, inactives ou fantômes -----------------
cmd_gc() {
  local idle="$AGENTCTL_IDLE_HOURS"
  while [ $# -gt 0 ]; do
    case "$1" in
      --idle-hours) idle="${2:?--idle-hours attend un nombre}"; shift 2 ;;
      *) die "Option inconnue pour gc : $1" ;;
    esac
  done
  case "$idle" in ''|*[!0-9]*) die "--idle-hours attend un entier (0 = désactivé)" ;; esac
  run_cleanup "$idle"
  ok "Nettoyage terminé ($(count_slots)/$AGENTCTL_MAX_SLOTS utilisés)"
}

# --- compose / run : commandes dans l'environnement d'un agent --------------
cmd_compose() {
  _take_project_opt "$@" && shift 2
  local task="${1:-}"; _require_task_arg "$task" "compose"; shift
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$task"
  [ -f "$TASK_WORKTREE/$AGENT_ENV_FILE" ] || die "Tâche inconnue ou jamais démarrée : $TASK_KEY"
  compose_in "$TASK_WORKTREE" "$@"
}

cmd_run() {
  _take_project_opt "$@" && shift 2
  local task="${1:-}"; _require_task_arg "$task" "run"; shift
  [ "${1:-}" = "--" ] && shift
  [ $# -gt 0 ] || die "Commande manquante. Exemple : agentctl run $task -- npm test"
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$task"
  [ -f "$TASK_WORKTREE/$AGENT_ENV_FILE" ] || die "Tâche inconnue ou jamais démarrée : $TASK_KEY"
  run_in_agent_env "$TASK_WORKTREE" "$*"
}

# --- env : affiche le .agent.env (pour `eval "$(agentctl env x)"`) ----------
cmd_env() {
  _take_project_opt "$@" && shift 2
  _require_task_arg "${1:-}" env
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$1"
  cat "$TASK_WORKTREE/$AGENT_ENV_FILE" 2>/dev/null || die "Tâche inconnue : $TASK_KEY"
}

# --- tasks : toutes les tâches (worktrees) du projet, actives ou non -------
cmd_tasks() {
  _take_project_opt "$@" && shift 2
  resolve_project "${_PROJECT_DIR:-$PWD}"
  local dir slug state ahead base
  printf '%-36s %-8s %-8s %s\n' TÂCHE ÉTAT COMMITS REVIEW
  for dir in "$WORKSPACES_DIR/$PROJECT_NAME"/*; do
    [ -d "$dir" ] || continue
    slug="$(basename "$dir")"; task_paths "$slug"
    state="arrêtée"; slot_of_key "$TASK_KEY" >/dev/null && state="active"
    base="$(agent_env_get "$dir" AGENT_BASE || true)"
    ahead="?"; [ -n "$base" ] && ahead="$(git -C "$dir" rev-list --count "$base..HEAD" 2>/dev/null || echo '?')"
    if [ -f "$TASK_REVIEW_FILE" ]; then
      printf '%-36s %-8s %-8s %s\n' "$slug" "$state" "$ahead" "$(sed -n 's/^\*\*Verdict\*\* *: *//p' "$TASK_REVIEW_FILE" | head -n1)"
    else
      printf '%-36s %-8s %-8s %s\n' "$slug" "$state" "$ahead" "—"
    fi
  done
}

# --- review : prépare le contexte de review pour le lead dev ----------------
cmd_review() {
  _take_project_opt "$@" && shift 2
  _require_task_arg "${1:-}" review
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$1"
  git -C "$PROJECT_ROOT" show-ref --verify --quiet "refs/heads/$TASK_BRANCH" \
    || die "Branche introuvable : $TASK_BRANCH"
  local base
  base="$(agent_env_get "$TASK_WORKTREE" AGENT_BASE || true)"
  [ -n "$base" ] || base="$(default_base_ref)"
  mkdir -p "$(dirname "$TASK_REVIEW_FILE")"
  if [ -d "$TASK_WORKTREE" ] && worktree_is_dirty "$TASK_WORKTREE"; then
    warn "Le worktree a des modifications non commitées : elles ne sont pas dans le diff."
  fi
  printf 'PROJECT=%s\nTASK=%s\nBRANCH=%s\nBASE=%s\n' "$PROJECT_NAME" "$TASK_SLUG" "$TASK_BRANCH" "$base"
  printf 'MERGE_BASE=%s\n' "$(git -C "$PROJECT_ROOT" merge-base "$base" "$TASK_BRANCH")"
  printf 'WORKTREE=%s\nREVIEW_FILE=%s\nTEMPLATE=%s\n' "$TASK_WORKTREE" "$TASK_REVIEW_FILE" "$AGENTS_HOME/templates/review.md"
  printf 'DIFF_CMD=git -C %s diff %s...%s\n' "$PROJECT_ROOT" "$base" "$TASK_BRANCH"
  printf '\n# Commits\n'
  git -C "$PROJECT_ROOT" log --oneline "$base..$TASK_BRANCH"
  printf '\n# Fichiers modifiés\n'
  git -C "$PROJECT_ROOT" diff --stat "$base...$TASK_BRANCH"
}

# --- pr : pousse la branche, ouvre la PR et y publie la review --------------
cmd_pr() {
  local task="" review_file="" draft=""
  while [ $# -gt 0 ]; do
    _take_project_opt "$@" && { shift 2; continue; }
    case "$1" in
      --review) review_file="${2:?--review attend un fichier}"; shift 2 ;;
      --draft) draft="--draft"; shift ;;
      -*) die "Option inconnue pour pr : $1" ;;
      *) task="$1"; shift ;;
    esac
  done
  _require_task_arg "$task" pr
  require_cmd gh
  resolve_project "${_PROJECT_DIR:-$PWD}"
  task_paths "$task"
  git -C "$PROJECT_ROOT" remote get-url origin >/dev/null 2>&1 || die "Pas de remote 'origin' : PR impossible (la review Markdown reste disponible)"

  local base title
  base="$(agent_env_get "$TASK_WORKTREE" AGENT_BASE || true)"
  [ -n "$base" ] || base="$(default_base_ref)"
  git -C "$PROJECT_ROOT" show-ref --verify --quiet "refs/heads/$base" \
    || die "La base '$base' n'est pas une branche : PR impossible"

  log "Push de $TASK_BRANCH"
  git -C "$PROJECT_ROOT" push -u origin "$TASK_BRANCH" >&2 || die "Échec du push"

  if ! (cd "$PROJECT_ROOT" && gh pr view "$TASK_BRANCH" >/dev/null 2>&1); then
    title="$(git -C "$PROJECT_ROOT" log --format=%s -1 "$TASK_BRANCH")"
    (cd "$PROJECT_ROOT" && gh pr create $draft --base "$base" --head "$TASK_BRANCH" \
      --title "$title" --body "Tâche agent \`$TASK_SLUG\` — review du lead dev ci-dessous.") >&2 \
      || die "Échec de gh pr create"
  fi
  if [ -n "$review_file" ]; then
    [ -f "$review_file" ] || die "Fichier de review introuvable : $review_file"
    (cd "$PROJECT_ROOT" && gh pr review "$TASK_BRANCH" --comment --body-file "$review_file") >&2 \
      || die "Échec de la publication de la review"
  fi
  (cd "$PROJECT_ROOT" && gh pr view "$TASK_BRANCH" --json url --jq .url)
}

# --- doctor : vérifie l'outillage et la compatibilité du projet -------------
cmd_doctor() {
  _take_project_opt "$@" && shift 2
  local issues=0 c f
  printf '== Outils\n'
  for c in git python3 "$DOCKER_BIN" gh; do
    if has_cmd "$c"; then ok "$c"; else warn "$c absent"; [ "$c" = git ] && issues=$((issues + 1)); fi
  done
  if compose_cmd >/dev/null 2>&1; then ok "docker compose"; else warn "docker compose indisponible (Docker/OrbStack lancé ?)"; fi
  printf '\n== Slots\n'; cmd_list

  git -C "${_PROJECT_DIR:-$PWD}" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  resolve_project "${_PROJECT_DIR:-$PWD}"
  printf '\n== Projet %s\n' "$PROJECT_NAME"
  [ -f "$PROJECT_ROOT/$PROJECT_CONF_FILE" ] && ok "$PROJECT_CONF_FILE présent" \
    || warn "Pas de $PROJECT_CONF_FILE (optionnel) : agentctl init pour le générer"
  if ! has_compose "$PROJECT_ROOT"; then
    log "Pas de Docker Compose pour ce projet : les agents n'auront que le worktree."
    return 0
  fi
  for f in $(compose_files_in "$PROJECT_ROOT"); do
    if grep -nE '^[[:space:]]*container_name:' "$PROJECT_ROOT/$f" >/dev/null; then
      warn "$f : container_name fixe → 2 agents entreront en conflit. Supprime-le (Compose nomme déjà par projet)."
      grep -nE '^[[:space:]]*container_name:' "$PROJECT_ROOT/$f" | sed 's/^/      /' >&2
      issues=$((issues + 1))
    fi
    if grep -nE "^[[:space:]]*-[[:space:]]*['\"]?[0-9]+:[0-9]+" "$PROJECT_ROOT/$f" >/dev/null; then
      warn "$f : port hôte en dur → remplace '8080:80' par '\${APP_PORT:-8080}:80'."
      grep -nE "^[[:space:]]*-[[:space:]]*['\"]?[0-9]+:[0-9]+" "$PROJECT_ROOT/$f" | sed 's/^/      /' >&2
      issues=$((issues + 1))
    fi
  done
  printf 'Ports décalés par slot (+%s × slot) :\n' "$AGENTCTL_PORT_STEP"
  port_vars_in "$PROJECT_ROOT" | sed 's/^/  /'
  [ "$issues" = 0 ] && ok "Projet compatible avec des agents en parallèle" \
    || warn "$issues point(s) à corriger pour un parallélisme sans conflit"
}
