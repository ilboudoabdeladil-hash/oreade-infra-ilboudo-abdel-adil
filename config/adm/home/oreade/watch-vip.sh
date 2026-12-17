#!/bin/bash
# Sonde la VIP toutes les 0,5 s : heure, code HTTP (000 = pas de reponse), noeud qui repond
VIP=${1:-192.168.56.100}
while true; do
  r=$(curl -s -o /dev/null -D - --max-time 0.4 http://$VIP/health 2>/dev/null)
  code=$(echo "$r" | awk 'NR==1{print $2}'); code=${code:-000}
  node=$(echo "$r" | awk -F': ' 'tolower($1)=="x-served-by"{print $2}' | tr -d '\r')
  echo "$(date +%T.%3N) $code ${node:--}"
  sleep 0.5
done
