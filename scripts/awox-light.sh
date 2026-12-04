#!/bin/sh
# Pilotage de la lampe AwoX StriimLIGHT (SLW10-14, plateforme MozartII)
# via son API REST sur le port 34000.
#
# Usage :
#   AWOX_IP=<adresse-de-la-lampe> ./awox-light.sh status
#   AWOX_IP=<adresse-de-la-lampe> ./awox-light.sh on
#   AWOX_IP=<adresse-de-la-lampe> ./awox-light.sh off
#   AWOX_IP=<adresse-de-la-lampe> ./awox-light.sh bright 40
#
# Aucune adresse par défaut : donnez celle de VOTRE lampe, et posez une
# réservation DHCP sur son adresse MAC pour qu'elle ne change pas.
set -eu

if [ -z "${AWOX_IP:-}" ]; then
  echo "ERREUR: renseignez AWOX_IP (adresse de la lampe sur le reseau local)." >&2
  echo "        exemple: AWOX_IP=<adresse-de-la-lampe> $0 status" >&2
  exit 2
fi

BASE="http://$AWOX_IP:34000/Light/Capability"
CMD="${1:-status}"

post() { # $1=chemin relatif  $2=json
  curl -s -m 5 -X POST -H 'Content-Type: application/json' -d "$2" "$BASE/$1" \
    || { echo "ERREUR: $AWOX_IP injoignable (lampe hors tension / adresse changee ?)" >&2; exit 2; }
  echo
}

case "$CMD" in
  on)     post SwitchPower.json '{"state":true}' ;;
  off)    post SwitchPower.json '{"state":false}' ;;
  bright)
    LEVEL="${2:?usage: awox-light.sh bright <0-100>}"
    case "$LEVEL" in *[!0-9]*) echo "niveau invalide: $LEVEL" >&2; exit 1 ;; esac
    [ "$LEVEL" -le 100 ] || { echo "niveau hors bornes: $LEVEL" >&2; exit 1; }
    post WhiteBrightness.json "{\"brightness\":$LEVEL}"
    ;;
  status)
    curl -s -m 5 "$BASE/LightStatus.json" \
      || { echo "ERREUR: $AWOX_IP injoignable" >&2; exit 2; }
    echo
    ;;
  *)
    echo "usage: $0 on|off|status|bright <0-100>" >&2
    exit 2
    ;;
esac
