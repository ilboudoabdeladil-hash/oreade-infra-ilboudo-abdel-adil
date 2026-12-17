# TP4 — Réponses

## 1. Les deux situations détectées par le déclencheur split-brain
Expression : last(/n1/cluster.vip.local)+last(/n2/cluster.vip.local)<>1
Normalement un seul nœud porte la VIP : la somme vaut 1.
- Somme = 0 : aucun nœud ne porte la VIP, le service est coupé
  (ce que j'ai observé lors du test avec pcs resource disable).
- Somme = 2 : les deux nœuds portent la VIP, c'est un split-brain.

## 2. « enabled » de l'agent et « enabled » de nginx
- L'agent Zabbix est enabled : il doit tourner sur tous les nœuds, tout le temps,
  pour remonter leur état.
- nginx est disabled : c'est Pacemaker qui le démarre, sur un seul nœud.
  S'il démarrait au boot, il tournerait sur les deux nœuds et le cluster perdrait le contrôle.
