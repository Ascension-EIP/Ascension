---
id: 5d614d1e-4ebb-472d-84ec-80aba63e03ad
---

:::success
**Version:** 1.0
:::

---

# \[RL-06\] Rock SAM : sélection de prises au clic avec MobileSAM

- **Repéré par la veille le :** 2026-12-28
- **Date d'analyse :** 2027-01-01
- **Auteur :** Gianni TUERO (Pôle : IA)
- **Thématique :** Vision par ordinateur, sélection de prises
- **Source :** Dépôt GitHub `dustss/rock-sam-highlighter` (Python, licence MIT)
- **Lien :** [Dépôt GitHub dustss/rock-sam-highlighter](https://github.com/dustss/rock-sam-highlighter)

---

## 1\. Synthèse technique

Rock SAM est un outil local pour surligner une voie sur une photo. L'utilisateur clique sur une prise, MobileSAM en trouve le contour, et le reste de l'image est assombri. Un second clic annule la sélection, et un mode « point négatif » retire une zone prise par erreur. L'outil ne sélectionne volontairement pas toutes les prises d'une même couleur : ce choix est laissé à l'utilisateur.

---

## 2\. Apport pour le point dur d'Ascension (Mode Fantôme)

- **Problème ciblé :** L'étape de correction. Dans notre parcours, l'IA détecte et regroupe les prises par couleur, puis l'utilisateur retire celles qui sont fausses et entoure celles qui manquent.
- **Recoupement avec l'existant :** Pour **retirer** une prise, aucun modèle n'est utile : son contour est déjà connu. Pour **ajouter** une prise ratée, SAM donnerait un contour précis en un clic, là où l'utilisateur l'entoure à la main.
- **Impact sur nos critères de succès :** Faible. Le pathfinding utilise le centre et la surface de la prise, et un contour approximatif donne déjà une bonne estimation des deux.

---

## 3\. Décision & Plan d'action

- **Statut :** **Écarté**
- **Justification :** Il faudrait servir un second modèle et faire un aller-retour réseau à chaque clic, pour un contour à peine meilleur que celui tracé à la main.
- **Action concrète :** Aucune intégration. À rouvrir si les testeurs trouvent pénible d'entourer les prises manquantes.
