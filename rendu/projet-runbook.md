# Runbook d'astreinte — OréadeTrack

VIP du site : 192.168.56.100 · Serveurs : n1 (.11), n2 (.12) · Supervision : adm (.10)
Les commandes pcs se lancent en root sur n1. Toujours noter l'heure avant d'agir.

## Alerte : la VIP ne répond plus — sévérité Désastre
Ce que ça veut dire : le site ne répond plus aux clients.
Impact client probable : service coupé.
Premières vérifications :
1. `curl -s http://192.168.56.100/health` (depuis adm) = `ok`
2. `pcs status` = 2 nœuds Online, groupe Started
3. `ip -4 addr show enp0s8` (nœud actif) = la VIP est présente
Actions autorisées : `pcs resource enable oreade_web` ou `pcs resource cleanup oreade_web`.
À ne pas faire : redémarrer une VM, lancer nginx à la main.

## Alerte : cluster dégradé - sévérité Moyenne
Ce que ça veut dire : un serveur a quitté le cluster, le service n'a plus de secours.
Impact client probable : aucun pour l'instant.
Premières vérifications :
1. `pcs status` = `Online: [ n1 n2 ]`
2. `ping -c2 n1` et `ping -c2 n2` (depuis adm) = les deux répondent
3. `systemctl status corosync pacemaker` (nœud absent) = active
Actions autorisées : `pcs node unstandby <nœud>`, `pcs cluster start` sur le nœud absent.
À pas faire : déplacer le service, détruire le cluster.

## Alerte : nombre de porteurs de la VIP différent de 1 - sévérité Haute
Ce que ça veut dire : aucun serveur ne porte la VIP, ou les deux la portent (split-brain).
Impact client probable : service coupé ou données incohérentes.
Premières vérifications :
1. `zabbix_get -s 192.168.56.11 -k cluster.vip.local` puis `.12` → un 1 et un 0
2. `pcs status` sur n1 ET n2 = les deux voient le même état
3. `nft list ruleset` sur n1 ET n2 = aucune règle de blocage
Actions autorisées : aucune ; relever les sorties avec l'heure.
À ne surtout pas faire : redémarrer un nœud, supprimer la VIP à la main.

## Alerte : bascule de la VIP détectée - sévérité Avertissement
Ce que ça veut dire : le service a changé de serveur.
Impact client probable : aucun
Premières vérifications :
1. Une maintenance était-elle prévue ?
2. `pcs status` = 2 nœuds Online
3. `pcs resource failcount show` = « No failcounts »
Actions autorisées : fermer le problème dans Zabbix avec un commentaire.
À ne surtout pas faire : remettre le service sur l'ancien serveur sans raison.

## Ajout après ORE-2041
Si un client signale une erreur alors que tout est vert :
1. `curl -s -o /dev/null -w '%{http_code}' http://192.168.56.100/` (page d'accueil, pas /health) → 200
2. Sur le nœud actif : `tail /var/log/nginx/error.log` → la cause exacte de l'erreur
3. `ansible-playbook site.yml --check --diff --limit <nœud>` → aucun écart avec le code

## Ajout après ORE-2042 (split-brain)
- Comparer « pcs status » sur n1 ET n2 : deux DC différents, chacun voyant l'autre OFFLINE = split-brain.
- « tcpdump -ni enp0s8 udp port 5405 » : le trafic Corosync doit passer dans les deux sens.
- Rétablir dans l'ordre : 1) un seul porteur (pcs node standby, ou pcs cluster stop --force sur le nœud
  fautif), 2) supprimer la cause, 3) réintégrer le nœud, 4) vérifier les données déposées des deux côtés.
