#!/usr/bin/env bash
# Boîte à idées Claude — côté Claude Code.
# Ne demande que bash et curl (présents avec Claude Code sur Windows, Mac et Linux).
#
#   boite.sh demarrage            hook de démarrage : notification s'il y a des prompts en attente
#   boite.sh guetter [depuis]     en arrière-plan : réveille Claude quand un prompt « Claude » arrive
#   boite.sh liste                prompts en attente (JSON)
#   boite.sh recents [n]          derniers prompts, tous statuts (JSON)
#   boite.sh maj <ids> <statut> [note]
#                                 statut : en_attente | en_cours | fait | ignore | pas_pour_claude
#                                 ids séparés par des virgules

DOSSIER="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="$DOSSIER/config.env"
INTERVALLE="${BOITE_INTERVALLE:-60}"

if [ -f "$CONFIG" ]; then
  # shellcheck disable=SC1090
  . "$CONFIG"
fi

if [ -z "${BOITE_URL:-}" ] || [ -z "${BOITE_CLE:-}" ]; then
  # Pas configuré : on ne bloque jamais le démarrage de Claude Code.
  [ "$1" = "demarrage" ] && exit 0
  echo "Boîte à idées non configurée : remplis $CONFIG (voir README)." >&2
  exit 1
fi

appel() {
  # appel action [clé=valeur ...]  — GET, les valeurs sont encodées par curl.
  # Chaque valeur passe par un fichier temporaire : sous Windows, le curl de Git Bash
  # reçoit ses arguments dans l'ancien encodage Windows et abîmerait les accents ;
  # un fichier, lui, est lu octet par octet, en UTF-8.
  local action="$1"; shift
  local args=(--data-urlencode "k=$BOITE_CLE" --data-urlencode "action=$action")
  local fichiers=() kv nom f code
  for kv in "$@"; do
    nom="${kv%%=*}"
    f="$(mktemp)"
    printf '%s' "${kv#*=}" > "$f"
    fichiers+=("$f")
    args+=(--data-urlencode "$nom@$f")
  done
  curl -sSL -G --max-time 30 "$BOITE_URL" "${args[@]}"
  code=$?
  [ ${#fichiers[@]} -gt 0 ] && rm -f "${fichiers[@]}"
  return $code
}

maintenant_iso() { date -u +%Y-%m-%dT%H:%M:%SZ; }

case "$1" in
  demarrage)
    # Silencieux en cas de panne réseau : Claude Code démarre quand même.
    sortie="$(appel attente format=hook presence=1 2>/dev/null)" || exit 0
    case "$sortie" in
      \{*) printf '%s\n' "$sortie" ;;
    esac
    exit 0
    ;;

  guetter|ecoute)
    # Tourne jusqu'à ce qu'un prompt « Claude » arrive, l'affiche, puis sort
    # avec le code 2 (ce code réveille Claude quand le script est lancé par le
    # hook de démarrage ; lancé par Claude en arrière-plan, la fin du script
    # le réveille de toute façon).
    # Argument optionnel : ne prendre que les prompts arrivés depuis cette heure (ISO).
    depuis="${2:-$(maintenant_iso)}"
    while true; do
      sleep "$INTERVALLE"
      texte="$(appel prendre format=texte "depuis=$depuis" 2>/dev/null)" || continue
      case "$texte" in
        ""|ERREUR*) continue ;;
      esac
      printf '%s\n' "$texte"
      exit 2
    done
    ;;

  liste)
    appel attente presence=1
    echo
    ;;

  recents)
    appel recents "n=${2:-15}"
    echo
    ;;

  maj)
    [ -n "$2" ] && [ -n "$3" ] || { echo "Usage : boite.sh maj <ids> <statut> [note]" >&2; exit 1; }
    appel maj "ids=$2" "statut=$3" "note=${4:-}"
    echo
    ;;

  *)
    sed -n '2,12p' "$0"
    exit 1
    ;;
esac
