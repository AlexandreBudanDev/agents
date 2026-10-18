#!/usr/bin/env bash
# =============================================================================
# Tests de bout en bout d'agentctl sur un dépôt factice, Docker simulé.
# Usage : tests/test_agentctl.sh   (code de sortie ≠ 0 en cas d'échec)
# =============================================================================
set -uo pipefail

KIT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
FAILS=0

pass() { printf '  ✔ %s\n' "$1"; }
fail() { printf '  ✖ %s\n' "$1"; FAILS=$((FAILS + 1)); }
check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

# 1. Environnement isolé : état, workspaces et docker factices
export AGENTCTL_STATE_DIR="$TMP/state" AGENTCTL_WORKSPACES="$TMP/ws" AGENTCTL_REVIEWS="$TMP/reviews"
export DOCKER_BIN="$TMP/fake-docker" DOCKER_LOG="$TMP/docker.log" FAKE_PS="$TMP/ps.txt"
cat > "$DOCKER_BIN" <<'EOF'
#!/usr/bin/env bash
echo "COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME:-} APP_PORT=${APP_PORT:-} ARGS=$*" >> "$DOCKER_LOG"
# `docker ps` simulé : liste des projets Compose présents
[ "${1:-}" = ps ] && cat "$FAKE_PS" 2>/dev/null
exit 0
EOF
chmod +x "$DOCKER_BIN"
A="$KIT/bin/agentctl"

# 2. Dépôt factice avec un compose type Laravel Sail
REPO="$TMP/My App"
mkdir -p "$REPO" && cd "$REPO" || exit 1
git init -q -b main && git config user.email t@t && git config user.name t
cat > docker-compose.yml <<'EOF'
services:
  app:
    ports:
      - '${APP_PORT:-80}:80'
      - '${VITE_PORT:-5173}:${VITE_PORT:-5173}'
  db:
    ports:
      - '${FORWARD_DB_PORT:-3306}:3306'
EOF
printf '.env\n' > .gitignore
printf 'SECRET=local\n' > .env
git add . && git commit -qm init

echo "== init / doctor"
"$A" init >/dev/null 2>&1
check "init crée .agents.conf" '[ -f .agents.conf ]'
check "init détecte les ports" 'grep -q "APP_PORT=80 VITE_PORT=5173 FORWARD_DB_PORT=3306" .agents.conf'
check "doctor sans problème" '"$A" doctor 2>&1 | grep -q "compatible"'

echo "== start"
OUT="$("$A" start "Feature Login" --role dev-backend 2>/dev/null)"
WT="$TMP/ws/my-app/feature-login"
check "slot 1 attribué" 'echo "$OUT" | grep -qx "SLOT=1"'
check "worktree créé" '[ -d "$WT" ] && git -C "$WT" rev-parse --abbrev-ref HEAD | grep -qx agent/feature-login'
check "ports décalés de 100" 'echo "$OUT" | grep -qx "APP_PORT=180" && echo "$OUT" | grep -qx "FORWARD_DB_PORT=3406"'
check ".env copié" '[ -f "$WT/.env" ]'
check ".agent.env ignoré par git" '[ -z "$(git -C "$WT" status --porcelain)" ]'
check "docker up avec projet isolé" 'grep -q "COMPOSE_PROJECT_NAME=my-app-a1 APP_PORT=180 ARGS=compose -f docker-compose.yml up -d --build" "$DOCKER_LOG"'

echo "== limite de 5"
for t in t2 t3 t4 t5; do "$A" start "$t" >/dev/null 2>&1; done
check "5 slots utilisés" '"$A" list 2>/dev/null | grep -q "^5/5"'
check "6e agent refusé" '! "$A" start t6 >/dev/null 2>&1'
check "refus sans fuite de slot" '[ "$(ls "$TMP/state/slots" | wc -l | tr -d " ")" = 5 ] && [ ! -d "$TMP/ws/my-app/t6" ]'
check "start idempotent" '[ "$("$A" start feature-login 2>/dev/null | head -1)" = SLOT=1 ]'

echo "== travail, stop, reprise"
( cd "$WT" && echo "x" > feature.txt && git add feature.txt && git commit -qm "feat: login" )
"$A" stop t3 >/dev/null 2>&1
check "stop libère le slot" '"$A" list 2>/dev/null | grep -q "^4/5"'
check "worktree conservé après stop" '[ -d "$TMP/ws/my-app/t3" ]'
check "reprise réutilise un slot libre" '[ "$("$A" start t3 2>/dev/null | head -1)" = SLOT=3 ]'

echo "== compose / run / review / tasks"
check "compose passe l'env" '"$A" compose feature-login ps >/dev/null 2>&1 && tail -1 "$DOCKER_LOG" | grep -q "my-app-a1 APP_PORT=180 ARGS=compose -f docker-compose.yml ps"'
check "run passe l'env" '[ "$("$A" run feature-login -- "echo \$APP_PORT")" = 180 ]'
REV="$("$A" review feature-login 2>/dev/null)"
check "review liste le commit" 'echo "$REV" | grep -q "feat: login"'
check "review donne le chemin du rapport" 'echo "$REV" | grep -qx "REVIEW_FILE=$TMP/reviews/my-app/feature-login.md"'
printf '# Review\n**Verdict** : ✅ Approuvé\n' > "$TMP/reviews/my-app/feature-login.md"
check "tasks affiche le verdict" '"$A" tasks 2>/dev/null | grep "feature-login" | grep -q "Approuvé"'

echo "== remove / gc"
check "remove refusé si worktree sale" '( echo y > "$TMP/ws/my-app/t2/dirty" ) && ! "$A" stop t2 --remove >/dev/null 2>&1'
"$A" stop t2 --remove --force >/dev/null 2>&1
check "remove --force supprime le worktree" '[ ! -d "$TMP/ws/my-app/t2" ] && git show-ref --verify --quiet refs/heads/agent/t2'
git worktree remove --force "$TMP/ws/my-app/t4"
"$A" gc >/dev/null 2>&1
check "gc libère le slot orphelin" '! "$A" list 2>/dev/null | grep -q "my-app/t4"'
check "gc arrête la stack du slot orphelin" 'grep -q "ARGS=compose -p my-app-a4 down" "$DOCKER_LOG"'

echo "== stacks fantômes et inactives"
printf 'my-app-a9\nmy-app-a1\nother-a1\nmy-db\n' > "$FAKE_PS"
"$A" gc --idle-hours 0 >/dev/null 2>&1
check "stack fantôme arrêtée" 'grep -q "ARGS=compose -p my-app-a9 down" "$DOCKER_LOG"'
check "stack active épargnée" '! grep -q "ARGS=compose -p my-app-a1 down" "$DOCKER_LOG"'
check "projet hors kit épargné" '! grep -q "other-a1 down" "$DOCKER_LOG" && ! grep -q "my-db down" "$DOCKER_LOG"'
: > "$FAKE_PS"
SLOT1="$TMP/state/slots/1"
sed -i.bak "s/^started=.*/started=1000/" "$SLOT1/meta"
find "$WT" "$(git -C "$WT" rev-parse --git-dir)" -exec touch -t 202001010000 {} + 2>/dev/null
"$A" gc --idle-hours 1 >/dev/null 2>&1
check "agent inactif arrêté et slot libéré" '[ ! -d "$SLOT1" ] && grep -q "my-app-a1 APP_PORT=180 ARGS=compose -f docker-compose.yml down" "$DOCKER_LOG"'
check "agent actif conservé" '[ -d "$TMP/state/slots/3" ]'
"$A" stop --all >/dev/null 2>&1
check "stop --all libère tout" '"$A" list 2>/dev/null | grep -q "^0/5"'

echo "== agents installés"
mkdir -p "$TMP/home/.claude/agents"
ln -s "$KIT/dist/claude/dev.md" "$TMP/home/.claude/agents/dev.md"
printf -- '---\ndescription: "Relecteur. Détails."\n<!-- agents-kit -->\n' > "$TMP/home/.claude/agents/lead-dev.md"
printf 'perso\n' > "$TMP/home/.claude/agents/mien.md"
AG="$(HOME="$TMP/home" "$A" agents 2>&1)"
check "agents liste lien et copie" 'echo "$AG" | grep -q "^claude *dev *lien" && echo "$AG" | grep -q "^claude *lead-dev *copie"'
check "agents affiche la première phrase de la description" 'echo "$AG" | grep -q "lead-dev *copie *Relecteur\.$"'
check "agents ignore les fichiers hors kit" '! echo "$AG" | grep -q mien'
check "agents signale une installation vide" 'HOME="$TMP/empty" "$A" agents 2>&1 | grep -q "Aucun agent"'
mkdir -p "$TMP/home/.gemini/agents"
ln -s "$KIT/dist/gemini/dev.md" "$TMP/home/.gemini/agents/dev.md"
check "agents --gemini filtre par outil" 'AG="$(HOME="$TMP/home" "$A" agents --gemini 2>&1)" && echo "$AG" | grep -q "^gemini *dev" && ! echo "$AG" | grep -q "^claude"'
check "agents refuse une option inconnue" '! HOME="$TMP/home" "$A" agents --foo >/dev/null 2>&1'

echo "== doctor détecte les conflits"
printf 'services:\n  x:\n    container_name: fixed\n    ports:\n      - "8080:80"\n' > docker-compose.yml
check "doctor signale container_name et port en dur" '"$A" doctor 2>&1 | grep -q "2 point(s)"'

echo
[ "$FAILS" = 0 ] && echo "Tous les tests passent." || { echo "$FAILS test(s) en échec."; exit 1; }
