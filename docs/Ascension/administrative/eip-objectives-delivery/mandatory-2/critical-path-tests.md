---
id: 87515fda-43dd-4edb-a288-6f26978f4c25
---

:::warning
**Version:** 0.1
:::

---

# Parcours critique : tests, couverture et régressions attrapées

Ce document décrit le parcours critique d'Ascension, les tests qui le protègent, sa couverture et les régressions que ces tests ont attrapées, pour l'**Objectif Obligatoire 2**. La mesure sera refaite avant le 31 mars 2027.

---

## 1\. Le parcours critique

Le parcours critique va de l'envoi d'une vidéo au résultat de son analyse. S'il casse, l'application ne peut plus analyser une escalade, et le produit ne sert plus à rien.

```mermaid
flowchart LR
    A["1. URL d'envoi<br/>API Go"] --> B["2. Envoi de la vidéo<br/>mobile vers S3"]
    B --> C["3. Envoi confirmé<br/>API Go"]
    C --> D["4. Analyse créée<br/>et message publié"]
    D --> E["5. Extraction de la pose<br/>worker IA"]
    E --> F["6. Calcul des métriques<br/>worker IA"]
    F --> G["7. Résultat lu<br/>API Go"]
```

_Résumé : l'API donne une URL d'envoi, le mobile envoie la vidéo sur le stockage S3 puis le confirme. L'API crée l'analyse et publie un message dans RabbitMQ. Le worker extrait la pose, calcule les métriques et enregistre le résultat, que l'API renvoie au mobile._

L'application ne calcule pas encore de note : l'étape de « scoring » de l'objectif correspond aux métriques et aux mouvements de l'étape 6. Les conseils du LLM sont hors du parcours critique, car leur échec ne touche pas l'analyse.

| Étape | Code | Tests principaux |
| --- | --- | --- |
| 1 et 3. URL d'envoi et confirmation | `service/video.go`, `handler/video.go` | `TestVideoUploadLifecycle`, `TestVideoUploadURLInvalidBodies` |
| 2. Stockage S3 | `outbound/rustfs/` | `TestPresignedUploadURL`, `TestFileExist` |
| 4. Création et publication | `service/pose_analysis.go`, `outbound/rabbitmq/` | `TestCreateAndGetAnalysis`, `TestPublishPoseDetectRequestedReachesTheWorkerQueue` |
| 5. Extraction de la pose | `worker/handlers/pose_detect_request.py`, `worker/_1_mediapipe/` | `test_detect_success_stores_the_result_then_completes`, `test_two_videos_in_a_row_and_progress` |
| 6. Métriques et mouvements | `_3_pose_metrics.py`, `_4_pose_movements.py` | `test_pose.py`, `test_pose_movements.py` |
| 7. Lecture du résultat | `handler/pose_analysis.go` | `TestCreateAndGetAnalysis` |
| 4 à 6, de bout en bout | Worker réel, RabbitMQ, PostgreSQL et S3 réels | `test_nominal_flow` |

---

## 2\. Couverture

Mesure faite le **2 janvier 2027** sur le commit `d35d22fd` de `dev`. Tous les tests passent.

| Application | Tests | Couverture totale | Couverture du parcours critique |
| --- | --- | --- | --- |
| `apps/server` | Unitaires et intégration (PostgreSQL 18, RabbitMQ) | 82,9 % | **89,3 %** (457 instructions) |
| `apps/ai` | Unitaires et fonctionnels | 98 % | **97 %** (707 instructions) |
| `apps/ai` | Les mêmes, plus les tests de bout en bout | 98 % | **99 %** (707 instructions) |

Le périmètre est celui des fichiers listés dans les commandes de la section 2.2. Le code mobile n'est pas mesuré ici.

### 2.1 Ce qui n'est pas couvert

- **Suppression d'une analyse :** `DELETE /v1/analysis/:id` n'a aucun test. C'est le plus gros manque des fichiers mesurés, même si cette route ne fait pas partie du parcours.
- **Étapes 1 à 7 en une seule fois :** aucun test ne lance l'API et le worker ensemble. `test_nominal_flow` démarre à l'étape 4, et le test d'intégration de RabbitMQ vérifie que le message de l'API arrive dans la file du worker.
- **Bout en bout hors CI :** les tests de bout en bout du worker se lancent à la main, avec `moon run ai:e2e`. La CI exécute les autres.

### 2.2 Refaire la mesure

Il faut un PostgreSQL 18 et un RabbitMQ jetables. Sans les deux variables, les tests d'intégration sont ignorés et la couverture baisse.

```bash
# apps/server
export TEST_DATABASE_DSN='postgres://test:test@127.0.0.1:55432/postgres?sslmode=disable'
export TEST_RABBITMQ_URL='amqp://guest:guest@127.0.0.1:55672/'
go test -coverpkg=./... -coverprofile=coverage.out -covermode=atomic ./...
go tool cover -func=coverage.out | tail -1

# Part du parcours critique
CRITICAL='handler/(video|pose_analysis)\.go|service/(video|pose_analysis)\.go|postgres/(video|pose_analysis)\.go|outbound/(rustfs|s3|rabbitmq)/'
awk -v only="$CRITICAL" 'NR > 1 && $1 ~ only { n[$1] = $2; if ($3 > 0) hit[$1] = 1 }
  END { for (b in n) { t += n[b]; if (hit[b]) c += n[b] } printf "%.1f%% of %d statements\n", 100 * c / t, t }' coverage.out
```

```bash
# apps/ai
uv run pytest -m 'not e2e and not integration' --cov=src --cov-report=term
uv run coverage report --include='src/worker/handlers/pose_detect_request.py,src/worker/handlers/failure.py,src/worker/_1_mediapipe/*,src/services/postgresql.py,src/services/rabbitmq.py,src/services/rustfs.py,src/common/utils/broker.py,src/common/utils/errors.py'
```

---

## 3\. Régressions attrapées par les tests

Dans les trois cas, la CI était rouge et la correction est arrivée avant le merge. Les dates sont en UTC.

### 3.1 Le worker ne pouvait plus lire une vidéo

| | |
| --- | --- |
| **Détectée le** | 1er novembre 2026, commit `932ec25a`, branche `refactor/ai` |
| **Ce qui cassait** | Étape 5. Les bibliothèques système de MediaPipe manquaient dans la CI et dans l'image Docker du worker : la première vidéo échouait avec `libGLESv2.so.2: cannot open shared object file` |
| **Tests en échec** | `test_two_videos_in_a_row_and_progress`, `test_render_option_writes_a_video` |
| **Correction** | `c6e7a5b3`, 2 novembre 2026 : bibliothèques ajoutées à la CI et à l'image |
| **Preuve** | [Exécution en échec](https://github.com/Ascension-EIP/Ascension/actions/runs/41299401405), PR #223 mergée après la correction |

```text
FAILED tests/functional/test_cli.py::test_render_option_writes_a_video - AssertionError: worker pose-skeleton failed:
FAILED tests/test_pose.py::test_two_videos_in_a_row_and_progress - OSError: libGLESv2.so.2: cannot open shared object file: No such file or directory
```

### 3.2 La table des analyses renommée sans le worker

| | |
| --- | --- |
| **Détectée le** | 5 décembre 2026, commit `d3e7a66b`, PR #385 |
| **Ce qui cassait** | Étapes 5 et 6. Le serveur renommait la table `analyses` en `pose_analyses`, mais les requêtes du worker utilisaient encore l'ancien nom : aucun résultat n'aurait pu être enregistré |
| **Test en échec** | `test_doc_examples_validate`, qui compare les exemples du schéma de base documenté aux modèles du worker |
| **Correction** | `89edf784`, 9 décembre 2026 : requêtes du worker et tests adaptés |
| **Preuve** | [Exécution en échec](https://github.com/Ascension-EIP/Ascension/actions/runs/47503386377), PR #385 mergée après la correction |

```text
>       section = DOC.read_text().split("### 6.3 `analyses`")[1].split("### 6.4")[0]
E       IndexError: list index out of range
FAILED tests/test_schemas.py::test_doc_examples_validate - IndexError: list index out of range
```

Le test a échoué parce que la section `analyses` de la documentation avait changé de nom, pas parce qu'une requête avait échoué. L'alerte était donc indirecte. Les tests de bout en bout auraient montré l'erreur elle-même, mais ils ne tournent pas dans la CI.

### 3.3 Les textes de secours affichaient leurs variables

| | |
| --- | --- |
| **Détectée le** | 3 décembre 2026, commit `0e452de6`, PR #380 |
| **Ce qui cassait** | Hors du parcours critique. Une traduction manquante affichait `{name}` au lieu du prénom dans l'application mobile |
| **Test en échec** | `AppLocalizations fallback logic test` |
| **Correction** | `4c8f4eb1`, 4 décembre 2026 : variables remplacées aussi dans les textes de secours |
| **Preuve** | [Exécution en échec](https://github.com/Ascension-EIP/Ascension/actions/runs/47171244677), PR #380 mergée après la correction |

```text
test/widget_test.dart: AppLocalizations fallback logic test [E]
  Expected: 'common.hello Alex'
    Actual: 'common.hello {name}'
```

### 3.4 Échecs écartés

Ces échecs de la CI ne sont pas des régressions du produit :

- **`test_llm.py`**, sur les mises à jour de dépendances de décembre et janvier : le faux objet du test n'a pas l'attribut `history`.
- **`record_screen_test.dart`**, le 26 novembre : le test n'attendait pas la fin d'une animation.
- **`test_thirty_hand_holds_and_thirty_foot_holds_resolve_under_two_seconds`**, le 26 novembre : le test dépendait de la vitesse de la machine. Il a été remplacé depuis.

GitHub efface les journaux après 90 jours : ceux d'avant octobre 2026 ne sont plus lisibles, et ceux cités ici disparaîtront entre fin janvier et début mars 2027. Les extraits ci-dessus en gardent la trace.

---

## 4\. Comportement en cas d'erreur

| Cas | Ce que fait le système | Test |
| --- | --- | --- |
| Requête invalide | L'API répond `400`, rien n'est créé | `TestCreatePoseAnalysisInvalidBodies` |
| Vidéo d'un autre utilisateur ou pas encore envoyée | L'analyse est refusée, aucun message n'est publié | `TestCreatePoseAnalysisRefusesOtherAndPendingVideos` |
| RabbitMQ indisponible à la publication | L'analyse passe en `failed`, l'API répond `500` | `TestTriggerAnalysisFailsWhenTheJobCannotBePublished` |
| Message invalide reçu par le worker | Il part dans la file `poses.detect.dlq`. L'analyse reste `pending`, puis le cron la passe en `failed` après 15 minutes | `test_invalid_payload_goes_to_the_dead_letter_queue`, `TestPoseAnalysisStaleDetectionOnPostgres` |
| Vidéo absente du stockage | L'analyse passe en `failed`, le message part dans la file d'erreurs | `test_missing_object_fails_the_job_and_is_dead_lettered` |
| Stockage momentanément indisponible | Le worker réessaie, puis l'analyse passe en `failed` | `test_transient_storage_error_is_retried_inside_then_failed_once` |
| Vidéo illisible | Échec définitif, sans nouvel essai | `test_unreadable_video_is_permanent` |
| LLM indisponible | Seul le conseil échoue, l'analyse reste en `success` | `test_llm_failure_fails_only_the_advice` |

À chaque échec définitif, le worker écrit l'erreur complète dans ses journaux. Seul un message court, sans détail technique, est enregistré dans la base.

### 4.1 Limites connues

- **Codes de réponse :** plusieurs refus de l'API répondent `500` au lieu de `404`, `409` ou `422`. Ces cas ont déjà un test, ignoré avec `knownbug` tant que le bug n'est pas corrigé.
- **Worker arrêté en pleine analyse :** le cron ne traite que les analyses `pending`. Une analyse restée en `running` n'est jamais passée en `failed` par le cron.

---

## 5\. Suite prévue

| Action | Pourquoi |
| --- | --- |
| Lancer les tests de bout en bout du worker dans la CI | La régression 3.2 aurait été vue directement |
| Tester `DELETE /v1/analysis/:id` | Plus gros manque de couverture des fichiers mesurés |
| Refaire la mesure avant le 31 mars 2027 | Échéance de l'objectif |
