# Contrôle conçu : « Saurez-vous qu'une bascule a eu lieu cette nuit ? »

## 1. Pourquoi
Une bascule est invisible pour le client : le service continue sur l'autre nœud.
Mais cela veut dire qu'un nœud a eu un problème. Sans ce contrôle, on peut tourner
longtemps sur un seul nœud sans le savoir.

## 2. Item et déclencheur
- Item : cluster.vip.local sur n1 et n2 (vaut 1 si le nœud porte la VIP), toutes les 30 s.
- Déclencheur : change(/n1/cluster.vip.local)<>0 or change(/n2/cluster.vip.local)<>0
  Il se déclenche quand la VIP change de nœud.
- Le problème reste ouvert jusqu'à ce qu'on le ferme à la main : une bascule de la nuit
  est encore visible le matin par exemple.
- Sévérité : Avertissement. Le service marche toujours, inutile de réveiller quelqu'un,
  mais il faut regarder dans la journée.

## 3. Preuve
- 22:12:34 : pcs node standby n1, le service passe sur n2.
- 22:12:47 : le problème apparaît dans Zabbix.
- Le problème reste ouvert, puis je le ferme à la main avec un commentaire.

## 4. Faux positif
Une bascule volontaire déclenche aussi l'alerte.
Solution : déclarer une période de maintenance dans Zabbix pendant les interventions,
et fermer le problème avec un commentaire.
