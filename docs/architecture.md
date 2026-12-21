---
title: Architecture
sidebar_position: 3
---

# Architecture Mobile Astrea

## Objectif

Cette page documente l'architecture locale de l'application mobile Flutter `Astrea-EIP/app-mobile`.

## Règles Fondamentales

- L'interface utilisateur mobile, les parcours interactifs et l'intégration des fonctionnalités matérielles appartiennent à ce dépôt.
- La logique métier backend et l'état des environnements de déploiement n'appartiennent pas à ce dépôt.
- Les normes transversales d'ingénierie sont maintenues dans le handbook central (`Astrea-EIP/docs`).

---

## Organisation Modulaire (Feature-First)

Le projet adopte une organisation **Feature-First / Clean Architecture** modulaire :

```
lib/
├── core/
│   ├── network/                # Client HTTP Astrea (token anonyme) et constantes d'API
│   ├── router/                 # Navigation centralisée (go_router) : routes typées et garde
│   ├── theme/                  # Fondations Figma, design tokens, typographie, accessibilité
│   ├── widgets/                # Composants transversaux partagés
│   └── consent_texts.dart      # Libellés du consentement (accord, retrait) partagés entre les écrans
├── features/
│   ├── auth/                   # Connexion / inscription, session conservée entre deux lancements
│   │   ├── data/
│   │   │   ├── models/         # AuthSession, AuthRegistration, AuthException
│   │   │   ├── repositories/   # AuthRepository (contrat) & MockAuthRepository
│   │   │   └── storage/        # TokenStorage (contrat), SecureTokenStorage & InMemoryTokenStorage
│   │   └── presentation/
│   │       ├── bloc/           # AuthBloc, événements, états
│   │       ├── screens/        # AuthScreen (connexion / inscription) et SplashScreen
│   │       └── widgets/        # Formulaires, en-tête logo, bandeau d'erreur, case de consentement
│   ├── itinerary/              # Calcul d'itinéraire via l'API backend
│   │   └── data/
│   │       ├── models/         # CreateItineraryRequest, ItineraryResponse, PointResponse, ItineraryException
│   │       └── repositories/   # ItineraryRepository (contrat) & HttpItineraryRepository
│   ├── map/                    # Carte de base (maplibre_gl, style vectoriel CARTO Positron comme le prototype) centrée sur la position (geolocator)
│   │   ├── data/               # UserLocation, LocationException, LocationRepository (contrat) & GeolocatorLocationRepository
│   │   └── presentation/       # MapBloc (permission, GPS, position), MapScreen, écrans de repli et alertes de carte (MapAlert)
│   ├── onboarding/             # Module profil d'accessibilité utilisateur
│   │   ├── data/
│   │   │   ├── models/         # Modèles de données immuables & validation métier
│   │   │   └── repositories/   # Contrat, implémentation HTTP & mock
│   │   └── presentation/
│   │       ├── bloc/           # Gestion de l'état (BLoC, événements, états)
│   │       ├── screens/        # Écrans PageView et écran de confirmation
│   │       └── widgets/        # Composants visuels atomiques & accessibles
│   └── settings/               # Paramètres (écran provisoire en attendant leur contenu)
└── main.dart                   # Point d'entrée de l'application & injection de dépendances
```

---

## Intégration Backend (`api-back`)

Le client réseau cible l'API ASP.NET Core [`Astrea-EIP/api-back`](https://github.com/Astrea-EIP/api-back) (REST/JSON, préfixe de version `/v0/`).

```mermaid
sequenceDiagram
    participant App as AstreaApiClient
    participant API as api-back
    App->>API: GET /v0/auth/anonymous
    API-->>App: 202 { "accessToken": "..." }
    App->>API: POST /v0/itinerary (header access-token)
    alt token inconnu (redémarrage de l'API)
        API-->>App: 401
        App->>API: GET /v0/auth/anonymous
        App->>API: POST /v0/itinerary (nouveau token)
    end
    API-->>App: 201 { "points": [ { "lat", "lng" } ] }
```

- **`ApiConstants`** : URL de base lue depuis `--dart-define=API_BASE_URL` (défaut `http://10.0.2.2:5217`, alias de l'hôte pour l'émulateur Android), chemins d'endpoints et nom du header `access-token`.
- **`AstreaApiClient`** : obtient et met en cache en mémoire le token anonyme, l'envoie dans le header `access-token`, et rejoue la requête une fois après un `401`. Toute réponse `2xx` est acceptée (le code exact, `200`, `201` ou `202`, n'est pas imposé). Chaque appel expire après 10 s (`TimeoutException`) pour ne jamais bloquer l'interface si l'API est injoignable.
  - **Un seul token à la fois** : les appels simultanés (pré-chargement en arrière-plan et première requête d'itinéraire) partagent la même requête de token en cours, car le back ne purge jamais ses tokens. Après un `401`, seul le token réellement utilisé est invalidé, pour ne pas écraser un token plus récent obtenu par une requête concurrente.
  - **Erreurs** : toute réponse non-`2xx` lève une `ApiException` dont `message` est le champ `error` du corps `{ "error": "..." }` du back (repli sur `HTTP <code>` si le corps n'est pas ce JSON) et `errorId` l'identifiant de support renvoyé sur les `500`.
- **`HttpProfileRepository`** : implémentation de production de `ProfileRepository`. L'API n'expose pas encore d'endpoint profil : le profil reste **en mémoire** (perdu au redémarrage). Le token est pré-chargé **en arrière-plan** (sans attente) : une API lente ou injoignable ne ralentit ni ne bloque l'onboarding, et le token est redemandé au premier appel d'itinéraire.
- **`HttpItineraryRepository`** : construit un `CreateItineraryRequest` depuis l'`AccessibilityProfile` et appelle `POST /v0/itinerary`. Aucun écran ne l'utilise encore. Il traduit les erreurs du back en exceptions métier (`ItineraryException`, `features/itinerary/data/models/itinerary_exceptions.dart`) :

| Statut du back | Exception | Sens |
|---|---|---|
| `400` | `InvalidItineraryRequestException` | Requête invalide ou adresse introuvable |
| `422` | `NoRouteFoundException` | Point hors couverture de la carte, ou aucun itinéraire pour ce profil : cas métier attendu, pas un plantage |
| `5xx` | `ItineraryServerException` | Erreur inattendue du back (avec `errorId`) |
| autre (`401` persistant, `404`...) | `ApiException` | Remontée telle quelle |

  Le `message` de chaque exception est le texte `error` du back, que l'interface pourra afficher ou traduire.

### Correspondance profil mobile → API

| `MobilityType` (mobile) | `mobility_profile` (API) |
|---|---|
| `manualWheelchair`, `electricWheelchair` | `1` Wheelchair |
| `walkingWithAssistance` | `2` Crutches (équivalent le plus proche) |
| `pedestrian`, `stroller` | `0` Pedestrian (l'API n'a pas de profil poussette) |

| Donnée mobile | Champ API |
|---|---|
| `dimensions.widthCm` (Wheelchair) | `wheelchair_width` en **mètres** (`widthCm / 100`, plage API `]0 ; 2]`) |
| `!preferences.avoidStairs` (Crutches) | `can_climb_stairs` |

Non renseignés pour l'instant car non collectés par l'onboarding : `physical_strength`, `is_accompanied`, `path_preferences`. Le profil `Blind` (`3`) n'a pas d'équivalent côté mobile.

---

## Navigation (`core/router/`)

La navigation est centralisée avec [`go_router`](https://pub.dev/packages/go_router) : aucun écran ne pousse de route à la main (`Navigator.push`), et `main.dart` branche le routeur via `MaterialApp.router`.

- **`AppRoute`** (`app_routes.dart`) : énumération de toutes les routes, seule source des chemins et des noms. On navigue par nom typé, jamais par chaîne : `context.goNamed(AppRoute.map.name)`.

| Route | Chemin | Écran |
|---|---|---|
| `splash` | `/splash` | `SplashScreen` (session et profil en cours de résolution) |
| `auth` | `/auth` | `AuthScreen` |
| `onboarding` | `/onboarding` | `OnboardingScreen` |
| `map` | `/map` | `MapScreen` |
| `settings` | `/settings` | `SettingsScreen` (provisoire) |

- **`AppRouter`** (`app_router.dart`) : crée le `GoRouter` et sa **garde** (`redirect`). Elle déduit l'écran à afficher de l'état de la session (`AuthBloc`) et du profil (`ProfileBloc`), et se réévalue à chaque changement de l'un d'eux : une déconnexion ou une session expirée ramène toujours à l'écran d'accès, sans route obsolète dans la pile.

| Situation | Destination |
|---|---|
| Splash affiché depuis moins de 0,8 s (`minSplashDuration`), ou token en cours de vérification | `/splash` |
| Non connecté (`unauthenticated`, `submitting`, `failure`) | `/auth` |
| Connecté, profil en cours de recherche | `/splash` |
| Connecté, sans profil | `/onboarding` |
| Connecté avec profil, sur `/splash` ou `/auth` | `/map` |
| Connecté avec profil, sur `/onboarding`, `/map` ou `/settings` | reste sur place (l'écran de succès de l'onboarding suit la soumission) |

- **Synchronisation session → profil** (`main.dart`) : chaque nouvelle session déclenche `ProfileLookupRequested` ; une déconnexion déclenche `ProfileResetRequested`, pour ne jamais garder le profil de l'utilisateur précédent. « Connexion réussie. » y est aussi annoncé aux lecteurs d'écran.

---

## Module Authentification (`features/auth/`)

L'écran d'accès permet de **se connecter** ou de **créer un compte**, puis conserve la session entre deux lancements de l'application.

> **Le backend n'expose pas encore de routes d'authentification.** `MockAuthRepository` simule les réponses : les comptes vivent en mémoire (perdus au redémarrage) et aucun compte n'est pré-créé. Seul le token est conservé sur l'appareil. Le mot de passe n'est jamais stocké.

### Parcours

```mermaid
graph TD
    Start[Lancement] --> Splash[Splash en dégradé · 0,8 s minimum]
    Splash --> Check{Token stocké valide ?}
    Check -- non --> Auth[AuthScreen : Se connecter / Créer un compte]
    Check -- oui --> Profile{Profil d'accessibilité existant ?}
    Auth -->|succès| Profile
    Profile -- non --> Onboarding[Onboarding du profil]
    Profile -- oui --> Map[Carte]
    Onboarding --> Map
```

### Couche données (`features/auth/data/`)

- **`AuthSession`** (token, e-mail, nom affiché) et **`AuthRegistration`** (nom, e-mail, mot de passe, date de naissance).
- **`AuthException`** : erreurs métier au message déjà en français (`invalidCredentials`, `emailAlreadyUsed`, `sessionExpired`). Toute autre exception est traitée comme une panne technique.
- **`AuthRepository`** : contrat `login`, `register`, `restoreSession(token)` et `logout`. `MockAuthRepository` en est l'implémentation actuelle : les tokens sont auto-descriptifs (`mock.<expiration>.<charge>`, valables 30 jours), donc un token stocké reste valide après un redémarrage même si les comptes en mémoire ont disparu.
- **`TokenStorage`** : `SecureTokenStorage` s'appuie sur `flutter_secure_storage` (Keystore Android, Keychain iOS). Une clé illisible est traitée comme « déconnecté ». `InMemoryTokenStorage` sert aux tests.

### Gestion de l'état (`features/auth/presentation/bloc/`)

```mermaid
graph LR
    UI[AuthScreen / AppRouter] -->|AuthLoginSubmitted / AuthRegisterSubmitted| Bloc[AuthBloc]
    Bloc -->|login / register / restoreSession| Repo[AuthRepository]
    Bloc -->|write / read / delete| Store[TokenStorage]
    Bloc -->|AuthState| UI
```

- **Événements** : `AuthStarted` (restaure la session depuis le token stocké), `AuthLoginSubmitted`, `AuthRegisterSubmitted`, `AuthLogoutRequested`, `AuthErrorCleared` (efface l'erreur quand on change d'onglet).
- **États** (`AuthStatus`) : `checking` (démarrage), `unauthenticated`, `submitting`, `authenticated`, `failure` (avec `errorMessage`).
- **Token invalide** : il est supprimé du stockage. **Panne technique** au démarrage (réseau…) : le token est conservé pour le prochain lancement.
- **Déconnexion** : le token local est supprimé avant tout appel réseau, elle ne dépend donc jamais de l'API. Aucun bouton de déconnexion n'existe encore dans l'interface.

### Écrans (`features/auth/presentation/`)

- **`SplashScreen`** : splash en dégradé affiché par la route `/splash` pendant la vérification du token (0,8 s minimum, réglable via `minSplashDuration`) et la recherche du profil. Le choix de l'écran suivant revient à la garde du routeur (voir [Navigation](#navigation-corerouter)) : **la carte si un profil d'accessibilité existe, l'onboarding sinon**.
- **`AuthScreen`** : un seul écran, deux modes via `AstreaSegmentedControl`, fidèle aux frames Figma « Parcours 1 — Compte ».
  - *Se connecter* : e-mail, mot de passe, lien « Mot de passe oublié ? ».
  - *Créer un compte* : prénom et nom, e-mail, mot de passe, date de naissance (`JJ / MM / AAAA`, séparateurs ajoutés pendant la saisie), consentement au traitement de la localisation et du profil de mobilité.
  - Les erreurs de validation s'affichent sous chaque champ, l'erreur d'authentification dans un bandeau annoncé aux lecteurs d'écran (`liveRegion`).
  - « Continuer avec Google » et « Mot de passe oublié ? » affichent « bientôt disponible » : ces parcours sont hors périmètre.
- **Validation** (`AuthValidators`), alignée sur le [contrat des comptes](https://github.com/Astrea-EIP/api-back/pull/114) proposé par le backend (`RegisterRequest`) : e-mail de forme valide (254 caractères maximum), nom de 1 à 80 caractères, mot de passe de 8 à 128 caractères, date de naissance réelle et **strictement dans le passé** (le backend attend `AAAA-MM-JJ`). À la connexion, seule la présence du mot de passe est vérifiée.
  - Le serveur reste la source de vérité : ces contrôles évitent seulement un aller-retour réseau. Le contrat est encore au statut « proposé » : à revoir s'il évolue.
- **Consentement** : le contrat prévoit de le demander à l'enregistrement du **profil** (`consent: true` sur `PUT /v0/users/me/profile`) et non à l'inscription. La case reste dans le formulaire d'inscription, conformément à la maquette Figma actuelle, et sera déplacée avec le branchement du profil.

### Accessibilité

- Les liens textuels ont une cible tactile de 44 dp de haut sur toute la largeur, tout en gardant l'espacement exact de la maquette.
- Les champs désactivés pendant l'envoi, le bouton principal affiche un indicateur de chargement, et « Connexion réussie. » est annoncé aux lecteurs d'écran.

### Identité visuelle

- **Logo** : `assets/images/astrea_logo.png` (en-tête de l'écran d'accès) et `astrea_pedestrian.png` (splash).
- **Icône de l'application** : générée depuis le logo officiel, en icône adaptative Android (fond dégradé + piéton) avec repli classique, et en jeu complet iOS.
- **Écran de lancement Android** : dégradé avec le piéton avant Android 12. À partir d'Android 12, le système n'accepte qu'une couleur de fond unie : le vert de la marque, suivi du splash Flutter en dégradé avec le piéton à la même position.

---

## Module Profil d'Accessibilité (Onboarding)

### 1. Modèles de Données (`features/onboarding/data/models/`)

- **`MobilityType`** : Énumération des modes de déplacement (`manualWheelchair`, `electricWheelchair`, `walkingWithAssistance`, `pedestrian`, `stroller`).
  - Détermine conditionnellement le besoin de dimensions via `requiresDimensions`.
  - Fournit des libellés et descriptions détaillés 100% en français.
- **`WheelchairDimensions`** : Mensurations en centimètres de l'équipement :
  - `widthCm` (largeur : 0 à 200 cm),
  - `lengthCm` (longueur : 0 à 250 cm),
  - `maxStepHeightCm` (hauteur max de marche/bordure franchissable : 0 à 50 cm).
  - Validation intrinsèque `isValid`.
- **`RoutePreferences`** : Préférences de routage personnalisées :
  - `dogFriendly` (chiens d'assistance / de compagnie),
  - `avoidStairs` (éviter impérativement les escaliers),
  - `avoidSteepSlopes` (éviter les pentes > 6%),
  - `avoidUnevenSurfaces` (éviter pavés, sols instables, graviers),
  - `preferElevators` (privilégier les ascenseurs fonctionnels).
- **`AccessibilityProfile`** : Modèle racine agrégeant le type de mobilité, les dimensions optionnelles et les préférences.

### 2. Gestion de l'État : Pattern BLoC (`features/onboarding/presentation/bloc/`)

La navigation multi-étapes et la validation en temps réel reposent sur `flutter_bloc` :

```mermaid
graph LR
    UI[OnboardingScreen UI] -->|ProfileMobilitySelected / ProfileDimensionsChanged / Profile...Toggled| Bloc[ProfileBloc]
    Bloc -->|Calcul validation & navigation conditionnelle| State[ProfileState]
    State -->|Mise à jour réactive| UI
    UI -->|ProfileSubmitted| Bloc
    Bloc -->|saveProfile| Repo[ProfileRepository]
```

#### Événements (`ProfileEvent`)
- `ProfileMobilitySelected` : Sélection du profil de mobilité.
- `ProfileDimensionsChanged` : Synchronisation des dimensions saisies.
- `ProfileDogFriendlyToggled`, `ProfileAvoidStairsToggled`, etc. : Bascule des filtres d'itinéraire.
- `ProfileNextStepRequested` : Avancement à l'étape suivante (validation préalable, saut automatique de l'étape dimensions pour les profils non-fauteuil).
- `ProfilePreviousStepRequested` : Retour en arrière respectant le saut conditionnel.
- `ProfileSubmitted` : Soumission du profil validé au repository.
- `ProfileResetRequested` : Réinitialisation de l'état du profil, déclenchée à la déconnexion.
- `ProfileLookupRequested` : Recherche du profil existant de l'utilisateur connecté (une recherche en échec est traitée comme « pas de profil »).

#### États (`ProfileState`)
- `currentStep` : Index de l'étape courante (0: Mobilité, 1: Dimensions, 2: Préférences, 3: Récapitulatif).
- `status` : Statut de soumission (`initial`, `loading`, `success`, `failure`).
- `lookupStatus` : Existence d'un profil enregistré (`unknown`, `loading`, `found`, `missing`), lue par la garde du routeur. Une soumission réussie passe à `found`.
- `isCurrentStepValid` : Validité temps réel pour activer/désactiver le bouton d'action principal.

---

## Design System & Conformité Accessibilité (WCAG 2.2 AA / RGAA)

Les tokens sont définis dans [`lib/core/design_tokens.dart`](../lib/core/design_tokens.dart) — source de vérité unique synchronisée avec les **Figma Foundations d'Astrea**. `app_theme.dart` expose uniquement des alias (`typedef AppColors = AstreaColors`, etc.) pour que tout le code UI existant continue de fonctionner sans modification.

| Token Figma | Valeur Hex | Usage & Règle d'Accessibilité |
|---|---|---|
| `primary` | `#4CAF50` | Fond vert des boutons interactifs |
| `primaryStrong` | `#2E7D32` | Texte et icônes verts sur fond clair (Ratio ≥ 4.5:1 garanti) |
| `onPrimary` | `#212529` | Texte sombre sur fond vert `primary` (Ratio certifié 5.55:1) |
| `accent` | `#FF9800` | Fond orange d'accentuation |
| `accentStrong` | `#B34700` | Éléments orange sur fond clair |
| `page` | `#FAF7F2` | Fond de page chaleureux et doux |
| `surface` | `#FFFFFF` | Fond des cartes et conteneurs |
| `border` / `borderStrong` | `#DDD8CE` / `#7C847F` | Séparateurs et bordures contrastées (≥ 3:1) |
| `error` | `#B3261E` | Alertes et retours d'erreur |
| `brandGradient` | `#43A047` → `#FFA726` | Dégradé décoratif continu appliqué sur le stepper |

### Règles d'Inclusivité Appliquées
1. **Ratio de Contraste** : Tous les textes et icônes d'action respectent un ratio de contraste supérieur ou égal à 4.5:1 (conforme RGAA critère 3.2 et WCAG AA).
2. **Cibles Tactiles** : Tous les boutons interactifs (`ElevatedButton`, cartes de sélection, switchs) disposent d'une hauteur minimale de 52 dp, dépassant le minimum de 48×48 dp requis par le RGAA.
3. **Mise à l'Échelle Typographique** : Conteneurs scrollables (`SingleChildScrollView`) et `FittedBox` prévenant tout dépassement de layout (`RenderFlex overflow`) lors de l'agrandissement de la police système jusqu'à 200%.

---

## Composants Réutilisables du Design System (`lib/core/widgets/`)

Pour garantir la maintenabilité et éviter toute duplication de code à travers les futures fonctionnalités de l'application (profil, réglages, guidage GPS, recherche de POI, filtres), un ensemble de composants génériques réutilisables est exposé via `package:astrea/core/widgets/widgets.dart` :

- **`AstreaButton`** : Bouton universel accessible conforme RGAA (hauteur min 52 dp, ratio contraste certifié 5.55:1, spinner de chargement intégré, gestion de texte flexible prévenant l'overflow).
  - `AstreaButton.primary` : Bouton vert d'action principale (`#4CAF50`).
  - `AstreaButton.outlined` : Bouton secondaire avec bordure contrastée.
  - `AstreaButton.secondary` : Bouton blanc à bordure contrastée de 1,5 px (`borderStrong`, ≥ 3:1), par exemple « Continuer avec Google ».
  - `AstreaButton.text` : Bouton discret pour actions secondaires.
- **`AstreaTextField`** : Champ de saisie de 48 dp (bordure forte de 1,5 px, rayon 10, placeholder atténué), avec état d'erreur (bordure et message en couleur `error`) et état de focus.
- **`AstreaSegmentedControl`** : Sélecteur segmenté de 52 dp, segment actif surélevé sur fond blanc (« Se connecter » / « Créer un compte »).
- **`AstreaToggleTile`** : Ligne d'option interactive avec pastille d'icône thématique, titre, sous-titre explicatif et interrupteur adaptatif nativement accessible.
- **`AstreaSelectableCard`** : Carte de sélection avec pastille colorée, description, badge d'état ('Sélectionné') et indicateur radio animé.
- **`AstreaSegmentedProgressBar`** : Stepper de progression à dégradé de marque continu (`#43A047` → `#FFA726`) via `ShaderMask`.
- **`AstreaAppBar`** : Barre supérieure standardisée avec titre 'Astrea', séparateur centré et sous-titre de contexte.

### Alertes de carte (`features/map/presentation/widgets/map_alert.dart`)

Composants Figma « PanneauAlerteCarte » et « PastilleAlerte » : ils signalent un problème sans masquer la carte. **Ils ne sont pas encore affichés sur la carte** : le branchement fera l'objet d'une issue dédiée.

- **`MapAlertType`** : les quatre cas de la maquette (`offline`, `serverError`, `locationDenied`, `noAccessibleRoute`), chacun avec son icône, ses textes et ses libellés d'action.
- **`MapAlert`** : bascule entre le panneau et la pastille. Le focus passe à la pastille après « Réduire l'alerte », puis revient au titre du panneau à la réouverture. La transition de 200 ms est supprimée quand l'appareil demande de réduire les animations.
- **`MapAlertPanel`** : carte à liseré dégradé (`GradientAccentCard`, bordure `borderStrong`) avec titre, message, action principale, action secondaire et lien facultatifs. Le panneau est annoncé aux lecteurs d'écran (`liveRegion`) et suit l'ordre de lecture de la maquette.
- **`MapAlertPill`** : pastille d'au moins 48 dp de haut, annoncée comme un bouton (« Hors ligne, toucher pour rouvrir »).

---

## Stratégie de Tests (203 tests automatisés · 100% de réussite)

La suite de tests automatisée couvre 100% de la chaîne de valeur :

1. **Tests Unitaires Thème** (`test/core/theme/app_theme_test.dart`) : Conformité des tokens de couleurs, espacements, rayons et typographie.
2. **Tests des Composants Réutilisables** (`test/core/widgets/astrea_widgets_test.dart`) : Comportement des boutons (primary, outlined, secondary, text, loading, disabled), tuiles de toggle, cartes sélectionnables, barre de progression et AppBar. `test/core/consent_texts_test.dart` vérifie les libellés du consentement.
3. **Tests Unitaires Modèles** (`test/features/onboarding/data/models/accessibility_profile_test.dart`) : Sérialisation JSON, valeurs limites des dimensions, égalité immuable.
4. **Tests Unitaires Repository** (`test/features/onboarding/data/repositories/profile_repository_test.dart`) : Persistance en mémoire et gestion des erreurs de communication.
5. **Tests Unitaires BLoC** (`test/features/onboarding/presentation/bloc/profile_bloc_test.dart`) : Transitions d'état, validation conditionnelle, flux d'erreurs et recherche du profil existant.
6. **Tests de Composants Métier** (`test/features/onboarding/presentation/widgets/`) :
   - `onboarding_progress_bar_test.dart` : Rendu du dégradé continu et des segments.
   - `mobility_type_card_test.dart` : Rendu des cartes, pastilles et sélection.
   - `preference_toggle_tile_test.dart` : Interactivité des interrupteurs adaptatifs.
   - `dimensions_step_form_test.dart` : Validation en direct des champs numériques.
7. **Tests d'Intégration Backend** (client HTTP simulé avec `MockClient`, aucun réseau réel) :
   - `test/core/network/astrea_api_client_test.dart` : lecture du token (`accessToken`), mise en cache, header `access-token`, rejeu unique après `401` (y compris `401` simultanés), token unique pour les appels simultanés, statuts `2xx`, lecture du corps d'erreur (`error`, `errorId`), expiration (timeout), `ApiException`.
   - `test/features/itinerary/data/repositories/itinerary_repository_test.dart` : correspondance des statuts `400`, `422` et `5xx` vers les exceptions métier.
   - `test/features/itinerary/data/models/itinerary_models_test.dart` : correspondance profil mobile → requête API, désérialisation des points.
   - `test/features/onboarding/data/repositories/http_profile_repository_test.dart` : sauvegarde du profil même si l'API est injoignable.
8. **Tests d'Intégration Parcours** (`test/features/onboarding/presentation/screens/`) :
   - `onboarding_screen_test.dart` : Parcours piéton complet (saut conditionnel d'étape), parcours fauteuil (saisie des dimensions, navigation retour), soumission et affichage du succès.
   - `onboarding_success_screen_test.dart` : Synthèse récapitulative et bouton de réinitialisation.
9. **Tests Authentification** (`test/features/auth/`, comptes de test déclarés dans `test_account.dart`) :
   - `data/repositories/auth_repository_test.dart` : connexion, mauvais mot de passe, e-mail inconnu, inscription (casse de l'e-mail), doublon, restauration d'un token après redémarrage, token expiré ou mal formé.
   - `presentation/auth_validators_test.dart` : règles de validation et longueurs du contrat (nom 1-80, e-mail ≤ 254, mot de passe 8-128), dates impossibles, du jour ou futures, formatage `JJ / MM / AAAA`.
   - `presentation/bloc/auth_bloc_test.dart` : démarrage avec et sans token, token invalide supprimé, panne technique, connexion, inscription, erreurs, déconnexion locale même si l'API échoue.
   - `presentation/screens/auth_screen_test.dart` (application complète avec son routeur) : contenu fidèle à la maquette, écarts de mise en page (champs de 48 dp, espacement de 12 dp), erreurs de validation, identifiants invalides, connexion et inscription complètes jusqu'à l'onboarding, changement d'onglet.
   - `test/widget_test.dart` : démarrage sur l'écran de connexion sans token, saut de la connexion avec un token valide.
10. **Tests des Alertes de Carte** (`test/features/map/presentation/widgets/map_alert_test.dart`) : contenu de chaque type, actions facultatives masquées, annonce et ordre de lecture, bordure contrastée et cibles de 48 dp, réduction en pastille et réouverture avec le focus, transition supprimée quand les animations sont réduites.
11. **Tests Navigation** (`test/core/router/app_router_test.dart`) : unicité des chemins et noms de `AppRoute`, toutes les décisions de la garde, durée minimale du splash, ouverture de la carte avec un profil, navigation par nom vers les paramètres et retour, routes protégées inaccessibles déconnecté, passage de l'onboarding à la carte, retour à l'écran d'accès à la déconnexion.

```bash
# Exécution de la suite de tests
flutter test

# Analyse statique du code
flutter analyze

# Vérification du formatage
dart format --set-exit-if-changed .
```
