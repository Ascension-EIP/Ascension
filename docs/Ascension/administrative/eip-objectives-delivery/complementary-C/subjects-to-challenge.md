---
id: a9f21dc5-0c5c-4cbd-a494-27263ee5f806
---

:::warning
**Version:** 1.0
:::

---

# Sujets techniques à faire challenger 

Cette note formalise les **3 sujets techniques prioritaires** que l'équipe Ascension souhaite soumettre au regard critique d'experts externes. Elle s'appuie sur les travaux préparatoires du [questionnaire initialement destiné à Lionel Reveret](./questionnaire-for-lionel-reveret.md), sur la clôture de cette première piste ([registre des échanges](./expert-outreach-and-exchanges.md)) et sur les blocages identifiés lors des suivis mentorat n°4 ([compte rendu 4](../../../resources/follow-up/mentoring/4.md)) et n°5 ([compte rendu 5](../../../resources/follow-up/mentoring/5.md)).

---

## Vue d'ensemble des sujets retenus

| #   | Sujet technique                                               | Pipeline concerné          | Profils d'experts ciblés                                           |
| --- | ------------------------------------------------------------- | -------------------------- | ------------------------------------------------------------------ |
| 1   | Pathfinding et génération de bêta sous contraintes            | Mode Fantôme               | Développeur algorithmique, ingénieur IA escalade, grimpeur confirmé |
| 2   | Estimation de la géométrie du mur à partir d'une seule photo  | Mode Fantôme & comparaison | Spécialiste vision par ordinateur, reconstruction 3D / profondeur  |
| 3   | Estimation de pose 2D et analyse de mouvement sans GPU        | Analyse de pose 2D         | Ingénieur computer vision, biomécanique / analyse sportive         |

---

## Sujet 1 : Pathfinding et génération de bêta (Mode Fantôme)

### Contexte

À partir d'une photo d'un mur vide (prises détectées automatiquement ou issues de la base de données **Kilter Board** annotée manuellement : environ 3 000 voies et 400 à 500 prises) et du **profil morphologique du grimpeur** (taille, envergure, longueurs des segments, éventuels membres manquants ou blessés), le Mode Fantôme doit calculer une séquence de mouvements réalisable (une « bêta ») et la restituer étape par étape.

### Ce dont nous ne sommes pas sûrs et ce qui nous fait hésiter

- **Complexité vs réalisme biomécanique :** comment intégrer de vraies règles d'escalade (distinction entre appui de pied et traction de main, maintien d'appuis suffisants, faisabilité du corps entier) sans faire exploser le temps de calcul (objectif : **< 20 s en p95**, **30 s max**).
- **Approche algorithmique :** nous hésitons entre investir sur un solveur déterministe avec fonction de coût et contraintes anthropométriques, ou introduire un modèle appris.
- **Validation sans vérité terrain unique :** en escalade, il n'existe pas une unique « bêta parfaite » pour une voie donnée, ce qui rend difficile la définition d'une métrique d'évaluation objective.

### Options encore ouvertes

- **Option A — Solveur déterministe pur :** recherche dans un graphe d'états guidée par une fonction de coût (équilibre, portée, transitions mains/pieds) et des règles géométriques strictes.
- **Option B — Modèle appris :** génération ou scoring de séquences de mouvements entraîné sur un jeu de données de voies réelles (ex. Kilter Board).
- **Option C — Approche hybride :** filtrage de faisabilité déterministe (contraintes morphologiques et règles de sécurité) combiné à un scoring appris ou heuristique pour classer les séquences plausibles.

### Questions formulées

1. Pour démarrer un calcul de bêta tenant compte de la morphologie du grimpeur, privilégieriez-vous un algorithme déterministe avec fonction de coût ou un modèle appris ? Quels travaux ou articles de référence nous recommanderiez-vous ?
2. Quelles contraintes minimales faut-il modéliser pour obtenir des mouvements crédibles (équilibre, centre de gravité, différence main/pied, croisés) sans dégrader fortement le temps de calcul ?
3. Comment éviter que des contraintes simplifiées par paires de membres produisent des postures globalement impossibles pour le corps entier ?
4. Comment évaluer et prouver de façon rigoureuse que les bêtas générées sont pertinentes malgré l'absence de solution unique (métriques, protocole de test avec de vrais grimpeurs) ?

---

## Sujet 2 : Estimation de la géométrie et de l'inclinaison du mur à partir d'une seule photo

### Contexte

Ascension est conçu pour fonctionner **sans matériel dédié** sur n'importe quel mur de salle, à partir d'une simple photo prise au smartphone. Or, sur un mur incliné, déversant ou composé de plusieurs pans (volumes, cassures de pente), la projection 2D fausse les distances réelles entre prises et peut rendre une bêta calculée physiquement infaisable.

### Ce dont nous ne sommes pas sûrs et ce qui nous fait hésiter

- **Précision réelle de la 3D monoculaire :** les modèles qui reconstruisent la profondeur ou la 3D à partir d'une seule image risquent d'introduire des erreurs supérieures à une simple hypothèse 2D plane.
- **Disponibilité matérielle :** le capteur LiDAR permettrait de lever l'ambiguïté géométrique, mais il n'est présent que sur une minorité de smartphones.
- **Alignement photo/vidéo :** pour comparer une vidéo de grimpe à une bêta calculée sur une photo, nous envisageons un recalage par points clés (**ORB/SIFT** puis homographie), mais sa robustesse en salle avec un téléphone tenu à la main reste incertaine.

### Options encore ouvertes

- **Option A — Hypothèse mur plan (2D) encadrée :** consigne de prise de vue de face, éventuellement complétée par une saisie manuelle de l'inclinaison globale par l'utilisateur.
- **Option B — Estimation de profondeur monoculaire / détection des cassures de pente :** inférer une carte de profondeur ou repérer les ruptures d'angle pour appliquer une pénalité sur les distances entre prises.
- **Option C — Utilisation opportuniste du LiDAR :** exploiter la profondeur matérielle lorsqu'elle est disponible, avec repli sur l'Option A ou B sur les autres appareils.
- **Option D — Segmentation du mur validée par l'utilisateur :** corriger la perspective à partir de la surface du mur détectée et ajustée manuellement.

### Questions formulées

1. À partir d'une unique photo smartphone, quelle approche offre le meilleur compromis robustesse/complexité entre hypothèse 2D plane, détection des cassures de pente et estimation de profondeur monoculaire ?
2. Dans quels cas l'estimation de profondeur monoculaire risque-t-elle d'introduire davantage de bruit qu'une approximation 2D, et comment détecter ces cas d'échec automatiquement ?
3. Sans repères géométriques standard sur un mur d'escalade, un recalage photo/vidéo via ORB/SIFT et homographie a-t-il de bonnes chances de fonctionner en salle ? Quelle alternative conseilleriez-vous ?
4. Quel degré de guidage utilisateur (angle de prise de vue, validation du pan de mur, saisie de l'inclinaison) est acceptable sans nuire à l'expérience mobile ?

---

## Sujet 3 : Estimation de pose 2D et analyse de mouvement sur vidéo smartphone (sans GPU)

### Contexte

Le pipeline d'analyse vidéo exécute **MediaPipe Pose** (33 points clés par frame) sur des workers IA **sans GPU**, avec un objectif de temps de traitement inférieur ou égal à la durée de la vidéo (**RTF ≤ 1,0x en p95**). L'application cible le bloc et la voie en salle, filmés avec un smartphone amateur.

### Ce dont nous ne sommes pas sûrs et ce qui nous fait hésiter

- **Occlusions de dos :** sur nos vidéos de test filmées de dos, MediaPipe perd régulièrement les poignets (peu visibles sur plus de la moitié des images). Nous hésitons entre ajuster les seuils, interpoler temporellement ou changer de modèle.
- **Choix du modèle sur CPU :** nous ne sommes pas certains que MediaPipe soit le meilleur compromis précision/vitesse pour l'escalade sur serveur sans GPU.
- **Fiabilité des métriques 2D :** la perspective et les angles de prise de vue amateurs limitent la validité de certains indicateurs techniques (angles articulaires, centre de gravité estimé).
- **Découpage en mouvements et fréquence d'échantillonnage :** nos seuils actuels sur la vitesse des poignets/chevilles sont simples, et un sous-échantillonnage autour de **3 images par seconde** a été évoqué en suivi mentorat pour gagner en performance.
- **Détection des prises (Mode Fantôme) :** nous hésitons aussi sur le coût d'annotation et la pertinence d'une segmentation complète des prises par rapport à de simples boîtes englobantes (**YOLO nano vs small**).

### Options encore ouvertes

- **Option A — Conserver MediaPipe Pose + post-traitement :** ajustement des seuils de confiance, filtrage/lissage temporel et interpolation des points occultés.
- **Option B — Changer de modèle d'estimation de pose CPU-friendly :** évaluer une alternative plus robuste aux postures d'escalade vues de dos.
- **Option C — Sous-échantillonnage temporel (~3 fps) :** réduire le nombre d'images traitées tout en conservant le découpage en mouvements.
- **Option D — Rester sur la 2D vs préparer la 3D monocaméra :** prioriser la fiabilité de la 2D avant d'envisager un passage à la 3D sur caméra unique.

### Questions formulées

1. Face à la perte fréquente des poignets de dos avec MediaPipe, vaut-il mieux baisser les seuils de détection, interpoler temporellement ou changer de modèle ? Quel modèle CPU recommanderiez-vous pour l'escalade et selon quel protocole comparer ?
2. Quels indicateurs techniques peuvent être mesurés de manière réellement fiable à partir d'une vidéo 2D grand public, et lesquels vaut-il mieux écarter à cause de la perspective ?
3. Des seuils simples sur la vitesse des poignets et des chevilles suffisent-ils pour découper des mouvements lents et variés en bloc/voie ? Quelle méthode plus robuste envisager ?
4. Le passage à une estimation de pose 3D à partir d'une seule caméra apporte-t-il un gain réel à ce stade, ou vaut-il mieux d'abord maîtriser intégralement la 2D ?
5. Pour la détection des prises, le gain d'une segmentation complète justifie-t-il l'effort d'annotation par rapport à des bounding boxes ? Quel ordre de grandeur de données annotées recommandez-vous pour démarrer ?
