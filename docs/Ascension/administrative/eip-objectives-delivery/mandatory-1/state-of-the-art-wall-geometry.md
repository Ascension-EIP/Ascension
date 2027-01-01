---
id: 5a603967-6d50-474b-96a5-b387082c028e
---

:::warning
**Version:** 1.0
:::

---

# État de l'art : retrouver la géométrie du mur à partir d'une seule photo

- **Date :** 2027-01-02
- **Auteur :** Gianni TUERO (Pôle : IA)
- **Point dur concerné :** [Mode Fantôme](./hard-problem-characterization-and-technology-watch.md)

Cette note compare trois façons de retrouver la forme et l'échelle d'un mur d'escalade sur une photo. Elle désigne les deux approches à départager avec le prototype de décision.

---

## 1\. Le problème

Le Mode Fantôme doit savoir si un grimpeur peut atteindre une prise. Il lui faut donc des **distances en centimètres** et l'**inclinaison de chaque pan**, alors que la photo ne donne que des pixels. Si une distance est fausse, la bêta est fausse, même avec un algorithme de recherche parfait.

Deux questions se posent :

- **La forme :** inclinaison du mur et cassures entre les pans. La photo seule peut la donner, grâce à la perspective.
- **L'échelle :** la taille réelle. La photo seule **ne peut pas** la donner de façon exacte : un mur de 4 m vu à 4,50 m et sa maquette de 40 cm vue à 45 cm donnent la même image. Il faut une longueur connue, ou un modèle qui devine d'après ce qu'il reconnaît.

Nos contraintes : un téléphone sans capteur de profondeur, aucune mesure demandée à l'utilisateur, et un calcul sur CPU (3 CPU, 4 Go).

---

## 2\. Les trois approches

### 2.1 Approche A : un modèle de profondeur seul

C'est la solution actuelle. **MoGe-2** [1] devine un point 3D en mètres pour chaque pixel, ainsi que le zoom de l'appareil (la focale). On ajuste ensuite un seul plan sur le mur.

- **Avantage :** aucune information à fournir.
- **Limite :** l'échelle est devinée, et un mur à plusieurs pans devient un seul plan moyen.

### 2.2 Approche B : un modèle de profondeur, calé par la hauteur du téléphone

Le modèle donne la forme, avec la vraie focale lue dans la photo. L'échelle vient de la **hauteur du téléphone**, estimée par la taille du grimpeur, connue dans son profil. Cette hauteur et l'angle sous lequel on voit le pied du mur donnent la distance au mur.

Utiliser la hauteur de la caméra pour fixer l'échelle est une méthode connue en conduite autonome [2] [3].

- **Avantage :** fonctionne même si les bords du mur sont irréguliers.
- **Limite :** le pied du mur doit être visible, et la forme dépend toujours du modèle.

### 2.3 Approche C : la géométrie de la perspective, sans modèle

La **métrologie à partir d'une seule vue** [4] [5] calcule des mesures avec les lignes de fuite et une longueur de référence. Les deux côtés d'un pan sont parallèles en vrai : leur point de fuite sur la photo donne son inclinaison. L'échelle vient aussi de la hauteur du téléphone. Chaque pan est calculé à partir du précédent.

- **Avantage :** aucun modèle, calcul immédiat, chaque pan a son propre angle.
- **Limite :** il faut les quatre coins de chaque pan, et que les pans soient rectangulaires.

---

## 3\. Comparaison

| Critère | A. Modèle seul | B. Modèle + hauteur du téléphone | C. Perspective + hauteur du téléphone |
| --- | --- | --- | --- |
| **Entrées en plus de la photo** | Aucune | Focale, inclinaison du téléphone, taille du grimpeur, pied du mur | Les mêmes, plus les quatre coins de chaque pan |
| **Erreur sur les distances** (essai, section 4) | 29 à 47 % | 1 à 6 % | Moins de 1 % |
| **Plusieurs pans** | Non | Mal : la cassure est lissée | Oui |
| **Temps de calcul** (3 CPU) | Environ 10 s | Environ 10 s | Négligeable |
| **Mémoire du Mode Fantôme** | 3,8 Go sur 4 | 3,8 Go sur 4 | Pas de modèle à charger |
| **Complexité d'intégration** | Déjà en place | Moyenne : données du téléphone, détection du pied du mur | Moyenne à élevée : détection ou saisie des coins |
| **Licence** | Poids non commerciaux depuis le 11/12/2026 | La même avec MoGe-2 | Aucun modèle. OpenCV : Apache-2.0 |
| **Communauté** (02/01/2027) | MoGe : 3 348 étoiles, dernière activité le 14/12/2026 | La même | OpenCV : 92 427 étoiles, dernière activité le 30/12/2026 |
| **Maturité** | Article de 2025 | Assemblage à construire | Méthode publiée en 1999 |

Le temps et la mémoire viennent de nos [mesures de performance](../complementary-D/measurement-protocol.md), sur PC avec les limites de production.

### Licence de MoGe-2

Le 11 décembre 2026, les auteurs ont publié les poids de MoGe-2 sous licence **CC BY-NC-SA 4.0**, qui interdit l'usage commercial [6]. Avant cette date, la fiche du modèle PyTorch indiquait MIT, mais celle de la version ONNX que nous utilisons n'indiquait aucune licence. Nous avons figé cette ancienne version.

**Décision :** nous gardons MoGe-2. Ascension est développé dans un cadre scolaire et technique, sans exploitation commerciale. La licence n'est donc pas un critère éliminatoire ici. Ce choix serait à revoir si l'application devenait payante.

Une solution de remplacement existerait alors pour A et B : **Depth Anything 3 Metric** [7], sous licence Apache-2.0. Il a besoin de la focale, et il est dix fois plus gros (350 millions de paramètres contre 35). Nous ne l'avons pas essayé.

### Solutions non retenues dans la comparaison

- **Capteur LiDAR :** présent seulement sur une partie des téléphones.
- **UniDepthV2** [8] : dépôt sous licence non commerciale (CC BY-NC 4.0).
- **Plusieurs photos ou une vidéo :** le produit part d'une seule photo.

**GeoCalib** [9] n'est pas une quatrième approche, mais un complément : il estime la focale et la verticale depuis la photo. Il peut servir si le téléphone ne les fournit pas. Son code est sous Apache-2.0 et ses poids sous CC BY 4.0.

---

## 4\. Premier essai

### 4.1 Méthode

Nous n'avons pas encore de photo de mur avec des distances mesurées. L'essai utilise donc **trois murs générés en 3D**, dont les distances et les angles sont connus exactement : vertical, dévers de 30°, et deux pans (0° puis 35°).

![Trois murs artificiels côte à côte : un mur vertical, un mur en dévers de 30 degrés et un mur à deux pans, avec des prises vertes et trois repères rouges sur chacun](../../../resources/state-of-the-art/synthetic-walls.jpg)

_Images de synthèse. Les repères rouges servent à mesurer les distances._

Pour refaire l'essai, depuis `apps/ai` :

```bash
uv run python scripts/render_synthetic_walls.py
uv run python scripts/wall_geometry_trial.py
```

### 4.2 Résultats avec des données exactes

Erreur sur trois distances d'environ 2 à 3 m, et angle trouvé :

| Mur (angle réel) | A | B | C |
| --- | --- | --- | --- |
| Vertical (0°) | -41 %, 2° | -1 à -2 %, 2° | 0 %, 0° |
| Dévers (30°) | -46 à -47 %, 28° | +1 à +2 %, 28° | 0 %, 30° |
| Deux pans (0° puis 35°) | -29 à -32 %, 11° puis 26° | -4 à -6 %, 10° puis 25° | 0 %, 0° puis 35° |

Sur le mur à deux pans, l'angle de A et de B est lu séparément dans chaque pan. Le système actuel, lui, ne donne qu'un seul angle : 26°.

Le résultat parfait de C est attendu : on lui donne les coins exacts. Il montre que le calcul est juste, pas que la méthode sera parfaite en salle.

### 4.3 Résultats avec des données imparfaites

Erreur la plus forte sur les trois murs :

| Erreur introduite | B | C |
| --- | --- | --- |
| Hauteur du téléphone fausse de 10 cm | 13 % | 7 % |
| Téléphone penché de 2° sans le savoir | 17 % | 15 % |
| Focale fausse de 5 % | 6 % | 1 % |
| Coins décalés d'environ 5 pixels | Non concerné | 2 % |

### 4.4 Ce que l'essai nous apprend

- **L'échelle est le premier problème** : A se trompe de 29 à 47 %, même quand son angle est bon.
- **Une première version de B a échoué.** Nous avions calé l'échelle sur le sol vu par le modèle, sans lui donner la focale : l'erreur montait jusqu'à 64 %. Il faut la vraie focale et le pied du mur.
- **L'inclinaison du téléphone compte plus que sa hauteur.** Il faut donc lire l'accéléromètre au moment de la photo.
- **B lisse les cassures entre les pans.** C les respecte.

### 4.5 Limites de l'essai

- Les images sont artificielles. Un modèle entraîné sur de vraies photos peut mieux ou moins bien réussir en salle.
- Le pied du mur et les coins ont été **donnés** à B et à C. Rien ne les détecte encore.
- Les pans sont plats et rectangulaires, sans volume, et le téléphone est bien en face.

---

## 5\. Hypothèse de travail

**Nous pensons que l'approche C est la meilleure à ce stade**, avec des coins proposés automatiquement puis corrigés par l'utilisateur, comme pour les prises. Elle traite les murs à plusieurs pans, ne dépend d'aucun modèle et libère du temps et de la mémoire.

Elle sera mise en défaut si les coins sont souvent hors de la photo, ou si les pans ne sont pas rectangulaires. Dans ces cas, B reste utilisable tant que le pied du mur est visible.

Le prototype de décision comparera donc **B et C**, avec A comme référence, sur les mêmes photos :

| Mesure | Seuil visé |
| --- | --- |
| Erreur sur les distances | Moins de 10 % |
| Erreur sur l'angle de chaque pan | Moins de 5° |
| Temps de calcul | Moins de 20 s pour tout le Mode Fantôme (p95) |
| Photos exploitables | À mesurer : part des photos où la méthode donne un résultat |

Les seuils de 10 % et de 5° sont une proposition à valider par l'équipe.

**À réunir avant le prototype :**

1. Des photos de vrais murs, avec au moins deux distances et l'angle de chaque pan mesurés.
2. La focale et l'inclinaison du téléphone. Le worker accepte déjà l'inclinaison, mais l'application ne l'envoie pas encore.

---

## 6\. Sources

Toutes consultées le 2 janvier 2027. Les articles [1] à [5], [8] et [9] ont été consultés par leur résumé ou leur notice, pas lus en entier.

1. R. Wang et al., _MoGe-2: Accurate Monocular Geometry with Metric Scale and Sharp Details_, 3 juillet 2025. [arXiv 2507.02546](https://arxiv.org/abs/2507.02546)
2. D. Zhou, Y. Dai, H. Li, _Ground Plane based Absolute Scale Estimation for Monocular Visual Odometry_, 3 mars 2019. [arXiv 1903.00912](https://arxiv.org/abs/1903.00912)
3. B. Wagstaff, J. Kelly, _Self-Supervised Scale Recovery for Monocular Depth and Egomotion Estimation_, 8 septembre 2020. [arXiv 2009.03787](https://arxiv.org/abs/2009.03787)
4. A. Criminisi, I. Reid, A. Zisserman, _Single View Metrology_, ICCV, 1999. [doi 10.1109/ICCV.1999.791253](https://doi.org/10.1109/ICCV.1999.791253)
5. A. Criminisi, I. Reid, A. Zisserman, _Single View Metrology_, International Journal of Computer Vision, novembre 2000. [doi 10.1023/A:1026598000963](https://doi.org/10.1023/A:1026598000963)
6. Microsoft, dépôt MoGe, section « License » modifiée le 11 décembre 2026. [Dépôt GitHub microsoft/MoGe](https://github.com/microsoft/MoGe)
7. ByteDance Seed, _Depth Anything 3_, 13 novembre 2025, et fiche du modèle `DA3METRIC-LARGE`. [arXiv 2511.10647](https://arxiv.org/abs/2511.10647), [Dépôt GitHub Depth-Anything-3](https://github.com/ByteDance-Seed/Depth-Anything-3)
8. L. Piccinelli et al., _UniDepthV2: Universal Monocular Metric Depth Estimation Made Simpler_, 27 février 2025. [arXiv 2502.20110](https://arxiv.org/abs/2502.20110), [licence du dépôt](https://github.com/lpiccinelli-eth/UniDepth/blob/main/LICENSE)
9. A. Veicht et al., _GeoCalib: Learning Single-image Calibration with Geometric Optimization_, 10 septembre 2024. [arXiv 2409.06704](https://arxiv.org/abs/2409.06704), [Dépôt GitHub cvg/GeoCalib](https://github.com/cvg/GeoCalib)
