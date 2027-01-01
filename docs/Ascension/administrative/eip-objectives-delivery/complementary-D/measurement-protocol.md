---
id: 7ea1b069-e7cc-4f50-a559-34fa8917be2f
---

:::success
**Version:** 1.0
:::

---

# Protocole de mesure des performances

Ce protocole permet à n'importe quel membre de l'équipe de refaire les mesures des [3 indicateurs retenus](./axis-and-indicators.md) et d'obtenir un résultat comparable. Il sert à la baseline de février et aux boucles d'optimisation de mars et de mai.

---

## 1\. Environnement

Le worker en production tourne sur un VPS de 8 vCPU, limité à **3 CPU et 4 Go de mémoire sans swap** ([docker-compose.coolify.yml](../../../../../apps/ai/docker-compose.coolify.yml)). Une mesure sans cette limite est trop optimiste : elle ne compte pas.

| Machine | Rôle | Conditions |
| --- | --- | --- |
| **PC de développement** | Comparer avant / après une optimisation | AMD Ryzen AI 9 HX 370, 30 Go de RAM, Linux. Limite de 3 CPU et 4 Go, 8 threads visibles (`taskset -c 0-7`), branché sur secteur |
| **VPS OVHcloud** | Vérifier les cibles de fin d'année | 8 vCPU, 22 Go de RAM, mêmes limites. Aucun build Jenkins en cours |

Une comparaison avant / après se fait toujours sur **la même machine**. Les limites CPU vues par le script, le processeur, le commit et les versions des bibliothèques sont écrits dans chaque rapport.

---

## 2\. Jeu de données

Le jeu est fixe et se trouve dans [apps/ai/resources/benchmark](../../../../../apps/ai/resources/benchmark/CREDITS.md).

| Pipeline | Données | Détail |
| --- | --- | --- |
| Pose 2D | 5 vidéos d'escalade | 1080p, 25 images par seconde, 19 à 25 s. Téléchargées depuis Wikimedia Commons, vérifiées par SHA-1 |
| Détection des prises | 10 photos de murs | De 960 x 1280 à 3024 x 4032 pixels, versionnées |
| Mode Fantôme | 5 voies | 18 à 20 prises, départ et arrivée marqués, grimpeur de 175 cm (envergure 178 cm), versionnées |

Changer un fichier du jeu rend les anciennes mesures non comparables : il faut alors refaire la baseline.

---

## 3\. Ce qui est mesuré

- **Temps :** `time.perf_counter()` autour de chaque étape du pipeline. Le total est la somme des étapes. L'attente RabbitMQ, la base de données et le stockage ne sont pas inclus.
- **Mémoire :** pic de mémoire physique (`VmHWM` de Linux), remis à zéro avant chaque pipeline. Il inclut le chargement du modèle.
- **Profil :** `cProfile` sur une exécution supplémentaire de l'élément le plus lent. Elle n'entre pas dans les temps, car le profilage ralentit le code.
- **Répétitions :** 1 passage d'échauffement non compté, puis **5 répétitions** de chaque élément.
- **Statistiques :** médiane, p95 et maximum sur toutes les exécutions du pipeline.

---

## 4\. Étapes

1. Se placer sur le commit à mesurer et fermer les programmes lourds.
2. Préparer l'environnement, les modèles et les vidéos :

   ```bash
   moon run ai:install ai:setup ai:setup-benchmark
   ```

3. Lancer un pipeline à la fois, dans un processus séparé, avec les limites de production :

   ```bash
   cd apps/ai
   export LOG_LEVEL=warning
   for pipeline in pose holds pathfinding; do
     systemd-run --user --scope -q \
       -p CPUQuota=300% -p MemoryMax=4G -p MemorySwapMax=0 \
       taskset -c 0-7 \
       uv run --no-sync python scripts/benchmark.py \
       --only "$pipeline" --repetitions 5 --profile
   done
   ```

4. Vérifier que l'en-tête de chaque rapport indique `8 threads, limited to 3 CPUs`.
5. Copier `report.md` et `runs.csv` dans un dossier daté de `measurements/`, sous le nom du pipeline, puis les commiter.

Ne jamais lancer deux mesures en même temps : elles se partageraient les CPU. `moon run ai:benchmark` lance les 3 pipelines sans limite : c'est un contrôle rapide, pas une mesure officielle.

---

## 5\. Outils en place

| Besoin | Outil | Sortie |
| --- | --- | --- |
| Temps par étape | [scripts/benchmark.py](../../../../../apps/ai/scripts/benchmark.py) | `runs.csv`, `summary.json`, `report.md` |
| Goulot d'étranglement | `cProfile`, option `--profile` | `profile-<pipeline>.txt` |
| Mémoire | Pic de mémoire physique, intégré au script | Colonne `Peak RSS (MB)` du rapport |
| Conditions de production | `systemd-run` (limites cgroup, même mécanisme que Docker) et `taskset` | En-tête du rapport |

---

## 6\. Vérification de la reproductibilité

Le protocole a été exécuté deux fois de suite sur le PC de développement, dans la nuit du 1er au 2 janvier 2027. Chaque pipeline a tourné dans un nouveau processus.

| Pipeline | Mesure | Run 1 | Run 2 | Écart |
| --- | --- | --- | --- | --- |
| Pose 2D (RTF) | Médiane | 0,539x | 0,533x | -1,1 % |
| Pose 2D (RTF) | p95 | 0,573x | 0,569x | -0,6 % |
| Détection des prises | Médiane | 2,55 s | 2,56 s | +0,5 % |
| Détection des prises | p95 | 3,12 s | 2,91 s | -6,8 % |
| Mode Fantôme | Médiane | 11,93 s | 11,63 s | -2,5 % |
| Mode Fantôme | p95 | 13,44 s | 12,04 s | -10,5 % |

Le pic de mémoire varie de moins de 1 % : environ 0,86 Go pour la pose, 0,97 Go pour les prises et 3,8 Go pour le Mode Fantôme.

**Conclusion :** les médianes sont reproductibles à 2,5 % près. Le p95 est plus sensible au bruit. Un autre calcul a tourné sur un cœur séparé pendant une partie du run 1 (prises et Mode Fantôme), ce qui peut expliquer son p95 plus élevé.

**Règle de lecture :** un gain n'est retenu que s'il dépasse le bruit mesuré ici, avec une marge : plus de **5 %** sur la médiane et plus de **15 %** sur le p95.

Rapports et mesures brutes :

- Run 1, avec les profils : [pose](./measurements/2027-01-01-run-1/pose.md), [prises](./measurements/2027-01-01-run-1/holds.md), [Mode Fantôme](./measurements/2027-01-01-run-1/pathfinding.md)
- Run 2 : [pose](./measurements/2027-01-01-run-2/pose.md), [prises](./measurements/2027-01-01-run-2/holds.md), [Mode Fantôme](./measurements/2027-01-01-run-2/pathfinding.md)

---

## 7\. Limites

- **Le protocole n'a pas encore été exécuté sur le VPS.** Les processeurs sont différents : les temps ci-dessus ne prouvent pas que les cibles y sont atteintes.
- Les deux runs ont été faits par la même personne sur la même machine. Il reste à les faire refaire par un autre membre.
- Les rapports indiquent `uncommitted changes` : le script de mesure et des modèles régénérés par l'outillage n'étaient pas encore commités. Le code des pipelines est celui du commit `c48d4d49`.
- Le Mode Fantôme utilise 3,8 Go pour une limite de 4 Go. Un worker qui a déjà chargé les autres modèles pourrait dépasser la limite : point à examiner lors du diagnostic.
