---
id: 7d957df6-d63a-465b-8629-ab60873d0e06
---

:::warning
**Version:** 0.1
:::

---

# Qualité du code : mesures, règles et dette technique

Ce document suit la qualité du code des trois applications d'Ascension pour l'**Objectif Obligatoire 2**. Il contient la mesure de départ, les règles d'analyse avec leurs exceptions, et le journal de la dette technique. La mesure finale de mai 2027 complétera le même tableau.

---

## 1\. Mesure de départ

Mesure faite le **1er janvier 2027** sur le commit `6e26f4fd` de `dev`. Le code des trois applications y est identique à celui du 31 décembre 2026 (`faff3cce`) : seules des versions de dépendances Go et d'images Docker les séparent.

### 1.1 Outils exécutés par la CI

| Application | Outil | Erreurs | Avertissements |
| --- | --- | --- | --- |
| `apps/server` (Go) | `go vet` | 0 | 0 |
| `apps/server` (Go) | `gofmt` | 0 fichier à reformater | Sans objet |
| `apps/mobile` (Dart) | `flutter analyze` | 0 | 0 |
| `apps/mobile` (Dart) | `dart format` | 0 fichier à reformater sur 92 | Sans objet |
| `apps/ai` (Python) | `ruff check` | 0 | 0 |

### 1.2 Mesures complémentaires, hors CI

Ces outils vont plus loin que la CI actuelle et montrent ce qu'elle ne voit pas.

| Application | Outil | Résultat |
| --- | --- | --- |
| `apps/server` | `golangci-lint`, règles par défaut | **17 signalements** : 8 `errcheck`, 9 `staticcheck` |
| `apps/ai` | `ruff format --check` | **56 fichiers à reformater** sur 83 |
| `apps/server` | Tests ignorés pour un bug connu (`knownbug`) | **24 cas**, décrits en section 3 |

- **`errcheck` (8) :** une erreur renvoyée n'est pas lue. 3 sont dans le code de production : `internal/service/advice.go`, `internal/service/pose_analysis.go` et `internal/outbound/postgres/transaction.go`. Les 5 autres sont dans les tests et leurs outils.
- **`staticcheck` (9) :** toujours la règle `ST1011`, un champ de type `time.Duration` dont le nom finit par `MS`.

### 1.3 Refaire la mesure

Versions utilisées : Go 1.27.5, golangci-lint 2.16.0, Flutter 3.47.9, ruff 0.17.5.

```bash
# apps/server
go vet ./...
gofmt -l .
golangci-lint run --max-issues-per-linter 0 --max-same-issues 0 ./...

# apps/mobile
flutter analyze
dart format --output=none --set-exit-if-changed .

# apps/ai
uv run ruff check src tests
uv run ruff format --check src tests
```

### 1.4 Évolution

| Mesure | Départ (janvier 2027) | Finale (mai 2027) |
| --- | --- | --- |
| `go vet` | 0 | À mesurer |
| `golangci-lint` | 17 | À mesurer |
| `flutter analyze` | 0 | À mesurer |
| `ruff check` | 0 | À mesurer |
| `ruff format` | 56 fichiers | À mesurer |
| Bugs connus ignorés par les tests | 24 | À mesurer |

---

## 2\. Règles d'analyse

### 2.1 Règles actives

| Application | Règles | Ce qu'elles apportent |
| --- | --- | --- |
| `apps/server` | `go vet` et `gofmt`, réglages standards | Erreurs probables (formats, copies de verrous, code mort) et mise en forme unique |
| `apps/mobile` | `flutter_lints`, 30 règles dans `analysis_options.yaml` et plugin `riverpod_lint` | Fuites (`cancel_subscriptions`, `close_sinks`), erreurs asynchrones (`unawaited_futures`, `use_build_context_synchronously`), règles Riverpod, style homogène |
| `apps/ai` | Règles par défaut de `ruff` et `ruff format` | Erreurs Python (noms inconnus, imports inutiles) et mise en forme unique |

Dans `apps/mobile`, `missing_required_param` et `missing_return` sont relevés au niveau **erreur**.

### 2.2 Exceptions

| Exception | Où | Raison |
| --- | --- | --- |
| `todo: ignore` | `apps/mobile` | Un `TODO` est un rappel, pas un défaut. Il n'en reste aucun dans `lib/` |
| `*.g.dart`, `*.freezed.dart`, dossiers de plateforme | `apps/mobile` | Code généré, jamais modifié à la main |
| `src/shared/models.py` | `apps/ai` | Généré depuis `schemas/` |
| `training/` | `apps/ai` | Projets séparés, avec leur propre environnement |
| 10 `noqa: BLE001` | `apps/ai` | Un worker doit attraper toute erreur d'un job pour le marquer en échec, sans s'arrêter |

Les exceptions `invalid_annotation_target: ignore` (`apps/mobile`, `freezed` inutilisé dans `lib/`) et `# noqa: TRY002` (`apps/ai`, `services/rabbitmq.py`, remplacé par `ConnectionError`) ont été retirées le 2 janvier 2027. La règle `BLE001` n'est pas active dans la configuration actuelle : ces 10 `noqa` n'ont donc pas d'effet aujourd'hui. Aucune exception n'est posée dans le code de `apps/server` ni de `apps/mobile`.

---

## 3\. Journal de la dette technique

Les efforts sont des **estimations**, en jours de travail d'un développeur. Une ligne réglée reste dans le tableau, avec sa date et sa pull request.

| N° | Dette | Conséquence | Pourquoi pas encore | Effort | État |
| --- | --- | --- | --- | --- | --- |
| D1 | `GET /v1/analysis/:id` ne vérifie pas le propriétaire | Un utilisateur connecté qui a l'identifiant lit une analyse privée | Trouvé par les tests, pas encore planifié | 0,5 j | [À faire en priorité](status:danger) |
| D2 | Des erreurs métier ne sont pas traduites en statut HTTP : mauvais mot de passe, e-mail déjà pris, ressource inconnue | L'API répond `500` au lieu de `401`, `404`, `409` ou `422`. Le mobile ne peut pas afficher le bon message | Change les réponses lues par le mobile : à coordonner | 1 j | [À faire](status:warning) |
| D3 | `PUT /v1/users/:id` échoue si un champ manque | La mise à jour partielle d'un utilisateur répond `500` | Route d'administration, peu utilisée | 0,5 j | [À faire](status:warning) |
| D4 | `PUT /v1/profile` ne valide pas les valeurs et ne peut pas effacer un champ | Des valeurs hors limites arrivent jusqu'à la base | Même cause que D3 : la gestion des champs absents | 0,5 j | [À faire](status:warning) |
| D5 | L'URL de téléchargement annonce une mauvaise date d'expiration | Visible seulement si les durées d'envoi et de téléchargement diffèrent. Elles sont égales par défaut | Sans effet avec les réglages par défaut | 0,25 j | [À faire](status:neutral) |
| D6 | Un filtre SQL sur une valeur nulle ne trouve jamais rien | Un futur filtre « sans erreur » serait toujours vide | Aucune route ne l'utilise | 0,25 j | [À faire](status:neutral) |
| D7 | L'erreur des transactions de détection des jobs bloqués est ignorée (`errcheck`) | Un échec de la tâche planifiée passe inaperçu | Invisible sans `golangci-lint` | 0,25 j | [À faire](status:warning) |
| D8 | `golangci-lint` n'est pas dans la CI | Les 17 signalements peuvent augmenter sans alerte | Il faut d'abord traiter D7 et choisir les règles | 0,5 j | [À faire](status:warning) |
| D9 | GitHub Actions reformate le code au lieu de refuser un code mal formaté. Pour Python, `ai:lint` corrige même avant de vérifier | Une erreur de forme arrive sur `dev` sans faire échouer la CI | Les tâches `format` servent aussi en local | 0,5 j | [À faire](status:warning) |
| D10 | `ruff format` n'est pas utilisé | 56 fichiers Python sans mise en forme commune | `src/` et `tests/` reformatés le 2 janvier 2027 (57 fichiers reformatés, 84/84 conformes) | 0,25 j | [Réglé le 02/01/2027](status:success) |
| D11 | Pas de vérification de types en Python | Une erreur de type n'apparaît qu'à l'exécution | Issue [#407](https://github.com/Ascension-EIP/Ascension/issues/407) assignée à Gianni (`xJundo`) | 2 j | [À faire](status:neutral) |
| D12 | `riverpod_lint` et `custom_lint` sont installés mais pas activés dans `analysis_options.yaml` | Les règles propres à Riverpod ne sont pas vérifiées | `riverpod_lint: ^3.1.0` activé via `plugins:` dans `analysis_options.yaml` le 2 janvier 2027 (`flutter analyze` : 0 erreur, 0 avertissement) | 0,5 j | [Réglé le 02/01/2027](status:success) |

D1 à D6 viennent des 24 cas `knownbug` : chaque test décrit le comportement attendu et s'active quand le bug est corrigé. Pour les voir échouer :

```bash
RUN_KNOWN_BUGS=1 go test ./...
```

---

## 4\. Prochaines étapes

1. Corriger D1, puis D2.
2. Ajouter `golangci-lint` à la CI (D7 puis D8).
3. Mettre en place la vérification de types Python (D11, issue [#407](https://github.com/Ascension-EIP/Ascension/issues/407)).
4. Refaire la mesure en mai 2027 et remplir la section 1.4.
