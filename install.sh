#!/usr/bin/env bash
# =============================================================================
# install.sh — génère les agents et les rend disponibles dans chaque outil.
#   ./install.sh               génère dist/ + liens symboliques (outils détectés)
#   ./install.sh --copy        copie au lieu de lier (si un outil ignore les liens)
#   ./install.sh --all         installe aussi pour les outils non détectés
#   ./install.sh --uninstall   retire tout ce que ce kit a installé
# Les sources restent ici : modifier agents/*.md puis relancer ./install.sh.
# =============================================================================
set -euo pipefail

KIT="$(cd "$(dirname "$0")" && pwd)"
MODE="link"; ALL=0; UNINSTALL=0
for arg in "$@"; do
  case "$arg" in
    --copy) MODE="copy" ;;
    --all) ALL=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h|--help) sed -n '3,8p' "$0"; exit 0 ;;
    *) echo "Option inconnue : $arg" >&2; exit 1 ;;
  esac
done

# outil | dossier racine de l'outil | dossier des agents
TARGETS="claude|$HOME/.claude|$HOME/.claude/agents
gemini|$HOME/.gemini|$HOME/.gemini/agents
copilot|$HOME/.copilot|$HOME/.copilot/agents"
MARKER="agents-kit"   # présent dans le nom des copies pour pouvoir les retirer

# Retire les liens qui pointent vers ce kit, et les copies marquées.
clean_target() {
  local dir="$1" f
  [ -d "$dir" ] || return 0
  for f in "$dir"/*; do
    if [ -L "$f" ]; then
      case "$(readlink "$f")" in "$KIT"/*) rm -f "$f" ;; esac
    elif [ -f "$f" ] && grep -q "<!-- $MARKER -->" "$f" 2>/dev/null; then
      rm -f "$f"
    fi
  done
}

install_target() {
  local tool="$1" dir="$2" f
  mkdir -p "$dir"
  for f in "$KIT/dist/$tool"/*; do
    if [ "$MODE" = link ]; then
      ln -sfn "$f" "$dir/$(basename "$f")"
    else
      { cat "$f"; printf '\n<!-- %s -->\n' "$MARKER"; } > "$dir/$(basename "$f")"
    fi
  done
  echo "✔ $tool → $dir ($MODE)"
}

# 1. Nettoyage des installations précédentes
echo "$TARGETS" | while IFS='|' read -r _tool _root dir; do clean_target "$dir"; done
[ -L "$HOME/.local/bin/agentctl" ] && rm -f "$HOME/.local/bin/agentctl"
if [ "$UNINSTALL" = 1 ]; then echo "✔ Désinstallé"; exit 0; fi

# 2. Génération des formats par outil
python3 "$KIT/adapters/build.py"

# 3. Installation dans les outils détectés
echo "$TARGETS" | while IFS='|' read -r tool root dir; do
  if [ -d "$root" ] || [ "$ALL" = 1 ]; then
    install_target "$tool" "$dir"
  else
    echo "· $tool non détecté ($root absent) — ignoré (--all pour forcer)"
  fi
done

# 4. CLI agentctl dans le PATH
chmod +x "$KIT/bin/agentctl"
mkdir -p "$HOME/.local/bin"
ln -sfn "$KIT/bin/agentctl" "$HOME/.local/bin/agentctl"
echo "✔ agentctl → ~/.local/bin/agentctl"
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "⚠ Ajoute ~/.local/bin au PATH : echo 'export PATH=\"\$HOME/.local/bin:\$PATH\"' >> ~/.zshrc" ;;
esac
echo "Agents génériques (autres outils) : $KIT/dist/generic/"
