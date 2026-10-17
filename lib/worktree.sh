# shellcheck shell=bash
# =============================================================================
# worktree.sh — un worktree git par tâche, hors du dépôt :
#   <AGENTS_HOME>/workspaces/<projet>/<tâche>  sur la branche agent/<tâche>
# Hors du dépôt pour ne pas polluer les contextes de build Docker du projet.
# =============================================================================

# Branche de base : BASE_REF (.agents.conf / --base) sinon branche courante
# du checkout principal.
default_base_ref() {
  if [ -n "$BASE_REF" ]; then
    printf '%s\n' "$BASE_REF"
  else
    git -C "$PROJECT_ROOT" symbolic-ref --quiet --short HEAD 2>/dev/null \
      || git -C "$PROJECT_ROOT" rev-parse HEAD
  fi
}

# git liste les chemins résolus (macOS : /var → /private/var), d'où le pwd -P.
is_registered_worktree() {
  local real
  real="$(cd "$1" 2>/dev/null && pwd -P)" || return 1
  git -C "$PROJECT_ROOT" worktree list --porcelain | grep -qxF "worktree $real"
}

# Crée le worktree, ou le réutilise s'il existe (reprise d'une tâche).
# Renseigne WORKTREE_CREATED=1|0.
ensure_worktree() {
  local wt="$1" branch="$2" base="$3"
  WORKTREE_CREATED=0
  if [ -d "$wt" ]; then
    is_registered_worktree "$wt" || die "$wt existe mais n'est pas un worktree de $PROJECT_ROOT"
    log "Reprise du worktree existant : $wt"
    return 0
  fi
  mkdir -p "$(dirname "$wt")"
  if git -C "$PROJECT_ROOT" show-ref --verify --quiet "refs/heads/$branch"; then
    log "Branche $branch existante : création du worktree dessus"
    git -C "$PROJECT_ROOT" worktree add --quiet "$wt" "$branch" >&2
  else
    git -C "$PROJECT_ROOT" rev-parse --verify --quiet "$base^{commit}" >/dev/null \
      || die "Référence de base introuvable : $base"
    log "Création de $branch depuis $base"
    git -C "$PROJECT_ROOT" worktree add --quiet -b "$branch" "$wt" "$base" >&2
  fi
  WORKTREE_CREATED=1
}

# Copie dans le worktree les fichiers locaux ignorés par git (.env…) listés
# dans COPY_FILES. Un fichier déjà présent n'est jamais écrasé.
copy_local_files() {
  local wt="$1" pattern src rel
  for pattern in $COPY_FILES; do
    for src in "$PROJECT_ROOT"/$pattern; do
      [ -f "$src" ] || continue
      rel="${src#"$PROJECT_ROOT"/}"
      [ -e "$wt/$rel" ] && continue
      mkdir -p "$(dirname "$wt/$rel")"
      cp -p "$src" "$wt/$rel"
      log "Copié : $rel"
    done
  done
}

# Empêche de committer .agent.env (exclude local partagé par tous les worktrees).
ensure_git_excludes() {
  local exclude="$GIT_COMMON_DIR/info/exclude"
  mkdir -p "$(dirname "$exclude")"
  touch "$exclude"
  grep -qxF "$AGENT_ENV_FILE" "$exclude" || printf '%s\n' "$AGENT_ENV_FILE" >> "$exclude"
}

worktree_is_dirty() {
  [ -n "$(git -C "$1" status --porcelain 2>/dev/null)" ]
}
