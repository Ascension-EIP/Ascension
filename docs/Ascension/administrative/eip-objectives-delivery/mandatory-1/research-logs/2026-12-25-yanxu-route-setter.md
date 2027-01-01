---
id: 174e1e77-ee3d-4b9c-a090-00470c083049
---

:::success
**Version:** 1.0
:::

---

# \[RL-05\] Yanxu : ouverture automatique de blocs vérifiée par un grimpeur simulé

- **Repéré par la veille le :** 2026-12-25
- **Date d'analyse :** 2027-01-01
- **Auteur :** Gianni TUERO (Pôle : IA)
- **Thématique :** Pathfinding, biomécanique, simulation
- **Source :** Dépôt GitHub `Arthur-yy/yanxu-route-setter`
- **Lien :** [Dépôt GitHub Arthur-yy/yanxu-route-setter](https://github.com/Arthur-yy/yanxu-route-setter)

---

## 1\. Synthèse technique

Yanxu résout le problème inverse du nôtre : à partir d'un mur, d'une difficulté et d'un style, il crée jusqu'à trois blocs. Un grimpeur simulé teste ensuite chaque mouvement. L'outil donne une bêta pas à pas, une difficulté estimée, la charge sur 17 parties du corps, et vérifie si des grimpeurs de 160, 175 et 185 cm passent le bloc. L'auteur précise qu'aucun humain n'a encore grimpé un bloc généré.

---

## 2\. Apport pour le point dur d'Ascension (Mode Fantôme)

- **Problème ciblé :** Vérifier qu'une bêta change vraiment avec la taille du grimpeur. Notre critère demande au moins 20 % d'étapes différentes entre 1 m 60 et 1 m 85, sur une voie de 12 à 20 prises.
- **Mesure faite chez nous :** Nous avons repris l'idée de tester plusieurs tailles sur `apps/ai/resources/voie.jpg` (envergure égale à la taille, préférence `easy`, groupes de couleur détectés et non corrigés).

| Groupe détecté | Prises | Mouvements à 160 cm | Mouvements à 185 cm | Mouvements différents |
| --- | --- | --- | --- | --- |
| Jaune | 12 | 15 | 12 | 20 % |
| Vert | 9 | 9 | 9 | 0 % |
| Orange | 5 | 10 | 8 | 20 % |
| Bleu | 5 | 6 | 6 | 0 % |

- **Lecture :** Le groupe jaune est le seul assez long pour le critère, et il l'atteint tout juste. Une seule photo ne permet pas de conclure.

---

## 3\. Décision & Plan d'action

- **Statut :** **Écarté**
- **Justification :** Le dépôt n'a pas de licence, donc son code n'est pas réutilisable, et il suppose un mur dont la géométrie exacte est connue. Nous partons d'une photo. Seule l'idée du test à plusieurs tailles nous sert, et elle ne demande aucun code de Yanxu.
- **Action concrète :** Aucune intégration. La mesure est à refaire sur plusieurs voies de 12 à 20 prises avant d'affirmer que le critère est atteint.
