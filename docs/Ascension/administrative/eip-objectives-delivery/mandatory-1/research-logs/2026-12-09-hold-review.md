---
id: 31dae0a9-8230-4cec-b744-72c63e868cdf
---

:::success
**Version:** 1.0
:::

---

# \[RL-01\] Hold Review : outil d'annotation de prises assisté par SAM 2

- **Repéré par la veille le :** 2026-12-07

* **Date d'analyse :** 2026-12-09
* **Auteur :** Gianni TUERO (Pôle : IA)
* **Thématique :** Vision par ordinateur, détection de prises
* **Source :** Dépôt GitHub `Dias-UI/hold-review` (Python, publié le 6 décembre 2026)
* **Lien :** [Dépôt GitHub Dias-UI/hold-review](https://github.com/Dias-UI/hold-review)

---

## 1\. Synthèse technique

Hold Review est un outil local d'annotation de photos de murs d'escalade. Il ne détecte pas les prises en production : il sert à produire un jeu de données. SAM 2 / SAM 2.1 (via Ultralytics) propose des masques, l'utilisateur les corrige à la main, puis l'outil exporte des labels de segmentation YOLO avec deux classes, `hold` et `volume`.

![Interface de Hold Review : photo de mur avec les contours des prises en vert et des volumes en orange, liste des photos annotées à gauche et choix du modèle (YOLO, SAM 2, SAM 2.1) en haut](../../../../resources/research-logs/rl-03-hold-review.png)

*Capture issue du dépôt `Dias-UI/hold-review`.*

Le seul point technique notable est le script `tiled_sam.py`. L'image est découpée en tuiles de 768 à 1024 px avec 25 % de recouvrement, SAM est appelé sur une grille de points dans chaque tuile, puis les doublons entre tuiles sont fusionnés par NMS (suppression des non-maxima, seuil IoU 0,3). L'objectif est de mieux attraper les petites prises de pied sur des photos haute résolution.

Le dépôt est très jeune : un seul commit, aucune licence, interface Tkinter pensée pour Windows (`.bat`) et pas de modèle entraîné fourni.

---

## 2\. Apport pour le point dur d'Ascension (Mode Fantôme)

- **Problème ciblé :** Aucun sur le calcul de la bêta en lui-même. Le dépôt touche seulement l'entrée du pipeline, à savoir la qualité de la détection de prises (point dur n° 2 : une prise ratée ou décalée fausse tout le pathfinding).
- **Recoupement avec l'existant :** Notre worker utilise déjà un modèle YOLO26-seg exporté en ONNX (`apps/ai/src/worker/_3_holds/_1_hold_segment.py`), avec les mêmes classes `hold` et `volume`, et son pipeline d'entraînement est dans `apps/ai/training/holds`. Hold Review n'apporte donc ni modèle ni méthode de détection que nous n'avons pas.
- **Impact sur nos critères de succès :** Aucun impact direct. Au mieux, un indirect : un dataset annoté plus vite améliorerait le rappel sur les petites prises, ce qui sécurise la faisabilité physique (100 %) en amont.

---

## 3\. Décision & Plan d'action

- **Statut :** **Écarté**
- **Justification :** L'outil ne nous est pas utile en l'état. Notre détection de prises est déjà en place, l'outil vise Windows alors que l'équipe est surtout sur Linux et macOS, et l'absence de licence interdit de reprendre le code tel quel. S'il devait servir un jour, ce serait uniquement pour la détection de prises côté IA, comme outil d'annotation pour enrichir le dataset de `holds_seg`, ou pour reprendre l'idée du découpage en tuiles si notre modèle rate trop de petites prises.
- **Action concrète :** Aucune intégration. On garde l'idée du tiling SAM en tête et on la ressortira si les mesures de rappel du modèle de prises montrent un manque sur les petites prises de pied.
