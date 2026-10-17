# shellcheck shell=bash
# =============================================================================
# slots.sh — limite le nombre d'agents actifs (5 par défaut, tous projets).
# Un slot = un dossier .state/slots/<n>. mkdir est atomique : deux agents
# lancés en même temps ne peuvent pas obtenir le même slot.
# Le numéro de slot sert aussi au décalage des ports Docker (slot × 100).
# =============================================================================

# Renvoie le slot détenu par une clé "<projet>/<tâche>", sinon code 1.
slot_of_key() {
  local dir
  for dir in "$SLOTS_DIR"/*; do
    [ -f "$dir/key" ] || continue
    if [ "$(cat "$dir/key")" = "$1" ]; then
      basename "$dir"
      return 0
    fi
  done
  return 1
}

# Réserve un slot pour la clé $1 (idempotent) et l'affiche. Code 1 si plein.
acquire_slot() {
  local key="$1" n=1 existing
  mkdir -p "$SLOTS_DIR"
  if existing="$(slot_of_key "$key")"; then
    printf '%s\n' "$existing"
    return 0
  fi
  while [ "$n" -le "$AGENTCTL_MAX_SLOTS" ]; do
    if mkdir "$SLOTS_DIR/$n" 2>/dev/null; then
      printf '%s\n' "$key" > "$SLOTS_DIR/$n/key"
      printf '%s\n' "$n"
      return 0
    fi
    n=$((n + 1))
  done
  return 1
}

# Enregistre des métadonnées "clé=valeur" pour l'affichage (agentctl list).
slot_set_meta() {
  local n="$1"; shift
  : > "$SLOTS_DIR/$n/meta"
  while [ $# -gt 0 ]; do
    printf '%s\n' "$1" >> "$SLOTS_DIR/$n/meta"
    shift
  done
}

slot_get_meta() {
  sed -n "s/^$2=//p" "$SLOTS_DIR/$1/meta" 2>/dev/null | head -n1
}

release_slot() {
  local n
  n="$(slot_of_key "$1")" || return 0
  rm -rf "${SLOTS_DIR:?}/$n"
}

count_slots() {
  local dir c=0
  for dir in "$SLOTS_DIR"/*; do
    [ -f "$dir/key" ] && c=$((c + 1))
  done
  printf '%s\n' "$c"
}
