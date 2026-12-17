#!/bin/bash
# Script d'alerte Zabbix : $1 = destinataire, $2 = sujet, $3 = message
echo "$(date '+%F %T') | $1 | $2 | $(echo "$3" | tr '\r\n' '  ')" >> /var/log/zabbix/alerts.log
