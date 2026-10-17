# shellcheck shell=bash
# =============================================================================
# common.sh — utilitaires partagés par agentctl : logs, chemins, config projet.
# Compatible bash 3.2 (bash par défaut de macOS) : pas de tableaux associatifs,
# pas de mapfile, pas de ${var,,}.
# =============================================================================

# 1. Réglages globaux (surchargeables par variables d'environnement)
AGENTCTL_MAX_SLOTS="${AGENTCTL_MAX_SLOTS:-5}"
AGENTCTL_PORT_STEP="${AGENTCTL_PORT_STEP:-100}"
STATE_DIR="${AGENTCTL_STATE_DIR:-$AGENTS_HOME/.state}"
SLOTS_DIR="$STATE_DIR/slots"
WORKSPACES_DIR="${AGENTCTL_WORKSPACES:-$AGENTS_HOME/workspaces}"
REVIEWS_DIR="${AGENTCTL_REVIEWS:-$AGENTS_HOME/reviews}"
DOCKER_BIN="${DOCKER_BIN:-docker}"
AGENT_ENV_FILE=".agent.env"
PROJECT_CONF_FILE=".agents.conf"

# 2. Sortie console (couleurs seulement si stderr est un terminal)
if [ -t 2 ]; then
  _C_BLUE=$'\033[1;34m'; _C_YELLOW=$'\033[1;33m'; _C_RED=$'\033[1;31m'; _C_GREEN=$'\033[1;32m'; _C_RESET=$'\033[0m'
else
  _C_BLUE=''; _C_YELLOW=''; _C_RED=''; _C_GREEN=''; _C_RESET=''
fi

log()  { printf '%s▸%s %s\n' "$_C_BLUE" "$_C_RESET" "$*" >&2; }
ok()   { printf '%s✔%s %s\n' "$_C_GREEN" "$_C_RESET" "$*" >&2; }
warn() { printf '%s⚠%s %s\n' "$_C_YELLOW" "$_C_RESET" "$*" >&2; }
die()  { printf '%s✖%s %s\n' "$_C_RED" "$_C_RESET" "$*" >&2; exit 1; }

has_cmd()     { command -v "$1" >/dev/null 2>&1; }
require_cmd() { has_cmd "$1" || die "Commande requise introuvable : $1"; }

# Normalise un identifiant de tâche : minuscules, [a-z0-9-], 48 caractères max.
slugify() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' \
    | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-48
}

# 3. Contexte projet
# Renseigne PROJECT_ROOT (checkout principal, même si on est dans un worktree),
# PROJECT_NAME et charge .agents.conf. $1 = dossier de départ (défaut : $PWD).
resolve_project() {
  local start="${1:-$PWD}" common
  git -C "$start" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || die "Pas dans un dépôt git : $start (lance agentctl depuis le dossier du projet, ou passe --project <chemin>)"
  common="$(git -C "$start" rev-parse --path-format=absolute --git-common-dir)" \
    || die "Impossible de localiser le dépôt git (git >= 2.31 requis)"
  PROJECT_ROOT="$(dirname "$common")"
  GIT_COMMON_DIR="$common"
  PROJECT_NAME="$(slugify "$(basename "$PROJECT_ROOT")")"
  load_project_config
}

# Valeurs par défaut puis surcharge par <projet>/.agents.conf (fichier shell
# écrit par toi : il est sourcé tel quel, ne mets pas de secret dedans).
load_project_config() {
  BASE_REF=""
  COMPOSE_FILES=""
  PORT_VARS=""
  COPY_FILES=".env .env.local .env.development.local"
  SETUP_CMD=""
  POST_UP_CMD=""
  TEST_CMD=""
  DOCKER=1
  if [ -f "$PROJECT_ROOT/$PROJECT_CONF_FILE" ]; then
    # shellcheck disable=SC1090
    . "$PROJECT_ROOT/$PROJECT_CONF_FILE"
  fi
}

# Chemins dérivés d'une tâche (nécessite resolve_project).
task_paths() {
  TASK_SLUG="$(slugify "$1")"
  [ -n "$TASK_SLUG" ] || die "Identifiant de tâche vide ou invalide : '$1'"
  TASK_KEY="$PROJECT_NAME/$TASK_SLUG"
  TASK_BRANCH="agent/$TASK_SLUG"
  TASK_WORKTREE="$WORKSPACES_DIR/$PROJECT_NAME/$TASK_SLUG"
  TASK_REVIEW_FILE="$REVIEWS_DIR/$PROJECT_NAME/$TASK_SLUG.md"
}

# Lit une variable exportée dans le .agent.env d'un worktree, sans le sourcer.
agent_env_get() {
  local file="$1/$AGENT_ENV_FILE" key="$2"
  [ -f "$file" ] || return 1
  sed -n -E "s/^export ${key}=['\"]?([^'\"]*)['\"]?$/\\1/p" "$file" | head -n1
}
