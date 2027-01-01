---
id: 95f6c217-feae-4656-bd9b-46c0958fd313
---

:::success
**Version:** 1.0
:::

---

# \[RL-03\] Planification discrète et continue sur espaces stratifiés

- **Repéré par la veille le :** 2026-12-07
- **Date d'analyse :** 2027-01-01
- **Auteur :** Gianni TUERO (Pôle : IA)
- **Thématique :** Pathfinding, planification de contacts
- **Source :** P. T. Kyaw, J. Kelly, *Discrete-Continuous Planning on Stratified Configuration Spaces*, arXiv, 4 décembre 2026
- **Lien :** [arXiv 2612.06656](https://arxiv.org/abs/2612.06656)

*Analyse faite sur le résumé de l'article, pas sur le texte complet.*

---

## 1\. Synthèse technique

Certains problèmes mêlent des décisions discrètes (poser ou lever un pied) et des mouvements continus (déplacer le corps). Les planificateurs classiques demandent d'écrire à la main la liste des décisions possibles. Les auteurs déduisent ces décisions des contraintes elles-mêmes : chaque ensemble de contacts actifs forme une « strate », et une décision est un passage entre deux strates voisines. Leur planificateur par échantillonnage cherche les contacts et les mouvements en même temps, ce qui donne des chemins faisables par construction. Les expériences sont présentées comme préliminaires.

---

## 2\. Apport pour le point dur d'Ascension (Mode Fantôme)

- **Problème ciblé :** C'est une vraie limite de notre solveur. Nous choisissons d'abord les prises (A\* dans `_2_beta.py`), puis nous calculons la posture (`_3_pose.py`). Les limites d'allonge sont vérifiées par paires de membres, jamais sur le corps entier : certaines étapes placent donc un membre à côté de sa prise.
- **Impact sur nos critères de succès :** Traiter contacts et posture ensemble viserait directement la faisabilité physique (100 %).

---

## 3\. Décision & Plan d'action

- **Statut :** **Écarté**
- **Justification :** Nos décisions discrètes sont déjà connues, puisque les prises sont détectées : le principal apport de la méthode ne nous sert pas. Une recherche par échantillonnage nous ferait aussi perdre un résultat reproductible et la garantie de trouver la bêta la moins chère pour notre modèle de coût.
- **Action concrète :** Aucune intégration. On garde le diagnostic. Une correction plus simple serait de rejeter dans l'A\* les états dont la posture n'atteint pas ses prises.
