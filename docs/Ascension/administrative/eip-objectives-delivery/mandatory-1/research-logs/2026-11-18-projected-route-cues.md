---
id: 6984f4a2-cb23-406e-9f4a-294b76edbe3c
---

:::success
**Version:** 1.0 **Présentation orale :** fiche retenue
:::

---

# \[RL-02\] Projected Route Cues : quel repère visuel aide vraiment à lire un bloc ?

- **Repéré par la veille le :** 2026-11-18
- **Date d'analyse :** 2027-01-01
- **Auteur :** Gianni TUERO (Pôle : IA)
- **Thématique :** Affichage de la bêta, interaction humain-machine
- **Source :** Y. Uranishi, T. Hamamoto, C. Liu, G. Yamamoto, M. Kobayashi, P. Ratsamee, H. Takemura, *Projected Route Cues for Bouldering: Effects of Circular, Linear, and Combined Highlighting on Route Observation and Climbing*, arXiv, 17 novembre 2026
- **Lien :** [arXiv 2611.22093](https://arxiv.org/abs/2611.22093)

---

## 1\. Synthèse technique

Les auteurs projettent des repères sur un mur de bloc et comparent quatre conditions : des cercles autour des prises de la voie, des lignes reliant les prises (une couleur par membre), les deux combinés, et aucun repère. 96 personnes, dont 61 débutants complets, grimpent chacune quatre voies, une par condition.

- **Les cercles sont les plus efficaces.** Le temps avant le premier essai passe de 83 s à 39 s (moyenne géométrique).
- **Les lignes induisent en erreur.** Elles entraînent plus d'utilisation de prises hors voie que les cercles, surtout quand une ligne passe sur une prise qui n'est pas de la voie.
- **Préférence et efficacité diffèrent.** Les participants préfèrent la version combinée, mais aucun avantage mesurable sur les cercles seuls n'est détecté.

Limites données par les auteurs : un seul mur, quatre voies faciles, surtout des novices, une pièce sombre et des étiquettes de voie volontairement difficiles à suivre. Les repères sont projetés sur le mur, pas affichés sur un téléphone.

---

## 2\. Apport pour le point dur d'Ascension (Mode Fantôme)

- **Problème ciblé :** Une bêta juste mais illisible ne sert à rien. Notre rendu dessinait seulement le squelette : aucune prise n'était marquée, et il fallait deviner laquelle la main visait.
- **Ce qu'on en retient :** Marquer directement chaque prise, et ne pas relier les prises par des lignes. Les auteurs proposent aussi de montrer la prochaine prise utile, sans l'avoir évalué.
- **Impact sur nos critères de succès :** Aucun sur le calcul de la bêta. Le gain attendu porte sur la compréhension des images étape par étape.

---

## 3\. Décision & Plan d'action

- **Statut :** **Adopté**
- **Justification :** C'est une étude contrôlée qui répond exactement à une question de conception du Mode Fantôme. Le changement est petit et n'ajoute aucune dépendance. Le transfert d'un mur à un écran de téléphone reste une hypothèse.
- **Action concrète :** Dans `apps/ai/src/worker/_4_pathfinding/_4_pathfinding.py`, `render_pathfinding` entoure en blanc chaque prise utilisée par la bêta. La prise que le membre vient de saisir a un cercle plus épais, de la couleur de l'étape. Aucune ligne ne relie les prises. Un test vérifie qu'une prise hors bêta n'est pas marquée.
- **Avant / après :** Avant, chaque image montrait le squelette seul. Maintenant, on voit les prises de la bêta (cercle blanc fin), la prise qui vient d'être saisie (cercle épais de la couleur du squelette) et, par absence de cercle, les prises que la bêta n'utilise pas. Le calcul de la bêta et la détection des prises n'ont pas changé.
- **Limites actuelles :**
  - Les cercles existent seulement dans les images produites par la commande `worker pathfinding --render`. Ils ne sont pas encore dans l'application mobile.
  - Le squelette n'est pas toujours bien posé : à l'étape 9 ci-dessous, une main n'est pas sur sa prise. Ce défaut du calcul de posture existait avant ce changement.
  - Nous n'avons pas mesuré le gain sur des grimpeurs. Les chiffres cités sont ceux de l'étude.
- **Suite :** L'application mobile dessine le fantôme elle-même à partir du JSON : elle devra suivre la même règle. À vérifier pendant la bêta avec de vrais grimpeurs.
- **Conclusion :** Pour montrer une bêta, il faut entourer les prises et ne pas les relier. Cette règle est appliquée dans le rendu du worker IA. Il reste à la porter sur mobile et à la valider avec des grimpeurs.

![Trois étapes d'une bêta sur les prises jaunes : les prises utilisées sont entourées en blanc, et la prise qui vient d'être saisie a un cercle plus épais de la couleur du squelette](../../../../resources/research-logs/rl-04-render-circles.jpg)

*Nouveau rendu sur notre photo de test, étapes 1, 5 et 9 sur 13.*
