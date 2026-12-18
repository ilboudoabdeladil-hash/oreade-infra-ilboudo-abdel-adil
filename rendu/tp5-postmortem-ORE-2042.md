# Post-mortem ORE-2042 — Split-brain du cluster oreade-ha

Rédigé sans recherche de coupable : on corrige le système, pas les personnes.

## 1. Résumé
Le 18/12 à 11:17, une règle de pare-feu posée sur n2 a bloqué le trafic Corosync entre n1 et n2.
Chaque nœud a cru l'autre mort et a démarré le service : la VIP a été portée par deux nœuds pendant
environ 13 minutes. Rétabli à 11:30 sans redémarrer de VM ; aucune donnée perdue.

## 2. Impact
- Durée : de 11:17:05 à 11:30:33 (environ 13 min 30 s).
- Périmètre : tous les clients de la VIP 192.168.56.100.
- Visibilité client : le site répondait, mais chaque client était servi par n1 ou par n2 selon son cache
  ARP ; les exports déposés pouvaient atterrir sur un nœud et être invisibles depuis l'autre.
  Vérifié : aucun dépôt pendant l'incident (uploads/ vide sur n2), pas de donnée à réconcilier.

## 3. Chronologie

11:16:41  État initial : service OK, VIP sur n1 ; ore2042-chronologie.txt 
11:17:05  Règle nftables posée sur n2 : drop UDP 5405 vers et depuis n1 ; ore2042-chronologie.txt 
11:17:07  n1 : « Token has not been received in 2250 ms » ; journalctl -u corosync (n1) 
11:17:11  n1 : nouvelle appartenance, « Members left: 2 », « Members[1]: 1 » ; journalctl -u corosync (n1) 
11:17:17  Alerte « Cluster dégradé (vu par n1) » ; alerts.log (Zabbix) 
11:17:19  Alerte « Cluster dégradé (vu par n2) » ; alerts.log (Zabbix) 
11:17:19  Alerte « Nombre de porteurs de la VIP ≠ 1 », Operational data 1, 1 ; alerts.log (Zabbix) 
11:17:56  Client servi par n2 ; ARP de la VIP → MAC 08:00:27:5b:b8:b5 (n2) ; ore2042-chronologie.txt, curl, ip neigh 
11:18:13  n1 : Online [n1], OFFLINE [n2], DC n1, groupe Started n1, with quorum ; pcs status (n1) 
11:18:20  n2 : Online [n2], OFFLINE [n1], DC n2, groupe Started n2, with quorum ; pcs status (n2) 
11:21:09  Split-brain constaté par l'astreinte | ore2042-chronologie.txt 
11:21:29  n1 : corosync-cfgtool → n2 « disconnected » ; ping n1/n2 OK ; corosync-cfgtool, ping 
11:21:36  n2 : table inet filtre_local (drop UDP 5405) ; tcpdump : trafic n1→n2 seulement ; nft list ruleset, tcpdump (n2) 
11:28:02  Cause identifiée ; ore2042-chronologie.txt 
11:29:57  « pcs cluster stop » sur n2 refusé (perte de quorum, --force requis) ; sortie pcs (n2) 
11:30:21  Suppression de la table nftables sur n2, puis « pcs cluster start » ; sortie nft/pcs (n2) 
11:30:33  n2 « connected », Online [n1 n2], un seul DC, groupe Started n2, No failcounts ; corosync-cfgtool, pcs status (n1) 
11:30:39  cluster.vip.local : n1 = 0, n2 = 1  un seul porteur de la VIP ; zabbix_get, ore2042-chronologie.txt 

## 4. Cause racine
- Cause déclenchante : une règle nftables ajoutée sur n2, hors de tout processus, a bloqué UDP 5405.
- Cause racine : un cluster à deux nœuds sans arbitre (ni fencing, ni troisième vote), dans lequel une
  coupure entre nœuds produit deux maîtres ; et un pare-feu non géré par le code, donc une modification
  manuelle invisible.

Les cinq pourquoi :
1. Pourquoi la VIP était-elle portée deux fois ? Parce que n1 et n2 ont chacun démarré oreade_web.
2. Pourquoi chacun l'a-t-il démarré ? Parce que chacun croyait l'autre mort et pensait garder le quorum.
3. Pourquoi ? Corosync ne passait plus (UDP 5405 bloqué), et two_node: 1 avec no-quorum-policy=ignore
   donne le quorum à un nœud seul.
4. Pourquoi rien n'a-t-il départagé les deux nœuds ? Pas de fencing (stonith-enabled=false) et pas de
   troisième vote (qdevice) : aucun arbitre.
5. Pourquoi cette situation n'était-elle pas couverte ? Le compromis du lab (pas de fencing) a été
   accepté sans mesure compensatoire, et le pare-feu des nœuds n'est ni décrit dans Ansible ni contrôlé.

## 5. Détection
Zabbix a détecté l'incident en 12 à 14 secondes (11:17:17 et 11:17:19), avant tout signalement client.
Le déclencheur multi-hôtes « porteurs de la VIP ≠ 1 » a vu les deux porteurs (1 + 1 = 2).

## 6. Ce qui a bien ou mal fonctionné
Bien :
- Détection rapide et précise (split-brain identifié par Zabbix, et non une simple panne).
- Chronologie tenue en direct et sonde client enregistrée : post-mortem facile à sourcer.
- Bissection par couches : ping OK puis Corosync déconnecté → le pare-feu en quelques minutes.
- Aucune VM redémarrée, aucune donnée perdue.
Mal :
- Le plan de rétablissement n'était pas prêt : « pcs cluster stop » refusé (option --force non prévue),
  arping lancé trop tôt et donc inutile.
- La réunification a été laissée à Pacemaker (le service est resté sur n2 au lieu de n1).
- Aucun contrôle ne vérifie le pare-feu des nœuds.

## 7. Actions correctives

1 Ajouter un troisième vote : corosync-qnetd sur adm + qdevice, puis retirer two_node ; Équipe exploitation  J+7 
2 Activer le fencing (fence_vbox en lab, IPMI/iDRAC en production), puis stonith-enabled=true ; Équipe exploitation  J+30 
3 Gérer nftables par Ansible (UDP 5405 autorisé entre nœuds) et lancer --check chaque nuit avec alerte en cas d'écart ; Équipe exploitation  J+14 
4 Écrire la procédure de rétablissement d'un split-brain (standby ou cluster stop --force, puis cause, puis réintégration) et l'ajouter au runbook ; Responsable d'astreinte J+7 
5 (Non technique) Mettre en place une gestion des changements : toute modification réseau ou pare-feu sur un nœud du cluster passe par un ticket validé, et un exercice de split-brain est organisé chaque trimestre  Responsable technique  J+14 

## 8. Leçons
- Dans un cluster à deux nœuds, le quorum n'est qu'une illusion sans arbitre : il faut un troisième vote
  ou le fencing, sinon une simple coupure réseau crée deux maîtres.
- Un split-brain se voit à l'échelle du cluster, pas d'un nœud : il faut un contrôle global
  (somme des porteurs de la VIP).
- Ce qui n'est pas décrit dans le code (ici le pare-feu) finit par dériver sans que personne le voie.

## Annexe — extrait de alerts.log (11:17 à 11:35)
```
2026-12-18 11:17:17 | astreinte | Problem: Cluster oreade-ha dégradé : moins de 2 nœuds en ligne (vu par n1) | Problem started at 11:17:16 on 2026.12.18  Problem name: Cluster oreade-ha dégradé : moins de 2 nœuds e
2026-12-18 11:17:19 | astreinte | Problem: Cluster oreade-ha dégradé : moins de 2 nœuds en ligne (vu par n2) | Problem started at 11:17:18 on 2026.12.18  Problem name: Cluster oreade-ha dégradé : moins de 2 nœuds e
2026-12-18 11:17:19 | astreinte | Problem: OreadeTrack : nombre de porteurs de la VIP différent de 1 (split-brain ou VIP absente) | Problem started at 11:17:19 on 2026.12.18  Problem name: OreadeTrack : nombre de porteu
2026-12-18 11:30:47 | astreinte | Resolved in 13m 30s: Cluster oreade-ha dégradé : moins de 2 nœuds en ligne (vu par n1) | Problem has been resolved at 11:30:46 on 2026.12.18  Problem name: Cluster oreade-ha dégradé
2026-12-18 11:30:48 | astreinte | Resolved in 13m 28s: OreadeTrack : nombre de porteurs de la VIP différent de 1 (split-brain ou VIP absente) | Problem has been resolved at 11:30:47 on 2026.12.18  Problem name: OreadeTr
2026-12-18 11:30:49 | astreinte | Resolved in 13m 30s: Cluster oreade-ha dégradé : moins de 2 nœuds en ligne (vu par n2) | Problem has been resolved at 11:30:48 on 2026.12.18  Problem name: Cluster oreade-ha dégradé
```
