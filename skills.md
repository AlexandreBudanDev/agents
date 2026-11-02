# Kit d'agents IA — projets perso

Agents de développement **et de gestion de projet** partagés par tous les projets de `~/Travail/Personnel`, utilisables depuis **Claude Code, Gemini CLI et GitHub Copilot CLI**. Un format générique sert aussi pour les autres outils. Chaque agent de dev travaille dans **son propre worktree git** et **sa propre stack Docker**, avec **5 agents actifs au maximum** en même temps. Un **lead dev** relit leur travail et publie sa review en Markdown, ainsi que sur une PR GitHub quand c'est possible.

> Ce fichier est la source de vérité du kit. Mets-le à jour dans le même commit que tout changement qui le rend faux.

## 1. Démarrage rapide

```bash
cd ~/Travail/Personnel/agents
./install.sh                 # génère les agents et les installe dans claude / gemini / copilot
agentctl doctor              # vérifie git, docker (OrbStack), gh, python3

cd ~/Travail/Personnel/<projet>
agentctl init                # crée .agents.conf (ports détectés), à compléter
agentctl doctor              # signale ce qui empêcherait 2 agents de tourner en parallèle
```

Ensuite, dans ton outil, depuis le dossier du projet :

| Outil | Lancer un agent | Plusieurs en parallèle |
| --- | --- | --- |
| Claude Code | « utilise l'agent `dev-backend` pour … » ou `@dev-backend …` | « lance 3 agents `dev` en parallèle : tâche A, B, C » |
| Gemini CLI | `@dev-backend …` (`/agents` pour la liste) | « lance dev-frontend et dev-backend en parallèle sur … » |
| Copilot CLI | `/agent dev-backend` puis la consigne | une session de terminal par agent |
| Autre (Junie, Antigravity…) | colle `dist/generic/<agent>.md` comme instructions | une session par agent |

Puis, pour la review : « `lead-dev`, revois la tâche `auth-refresh-token` », ou « revois toutes les tâches en attente ».

**Cadrage d'un nouveau projet** (cahier des charges complet) : dans le dossier du projet, « `lead-project`, cadre ce projet », ou « `lead-project`, révise le CDC : <changement> ».

| Outil | Comment lancer `lead-project` pour qu'il délègue |
| --- | --- |
| Claude Code | `@lead-project …` (les sous-agents peuvent lancer des sous-agents), ou `claude --agent lead-project` pour en faire l'agent principal |
| Copilot CLI | `/agent lead-project` (outil `agent`) |
| Gemini CLI | un sous-agent Gemini ne peut pas en appeler d'autres : `@lead-project` travaille alors en **mode séquentiel** (il applique lui-même chaque `dist/generic/cdc-*.md`, plus lent). Pour du parallèle, demande à la session principale de suivre `dist/generic/lead-project.md` |

**Jira et Canva** (indépendants du cadrage) : « `jira-pilot`, crée le backlog depuis `docs/cadrage/backlog.md` », « `jira-pilot`, compte rendu du sprint 3 », « `canva-designer`, fais le support de l'oral à partir du CDC ». Ils utilisent le connecteur MCP de l'outil (Atlassian, Canva). Sans connecteur, ils produisent un CSV d'import Jira ou un script de diapos.

## 2. Les agents

| Agent | Rôle | Modèle (Claude) |
| --- | --- | --- |
| `dev` | Full-stack polyvalent, **à lancer N fois** sur des tâches différentes | hérité |
| `dev-backend` | API, logique métier, BDD, migrations, sécurité serveur | hérité |
| `dev-frontend` | Vue/Nuxt/React, composants, état, accessibilité | hérité |
| `dev-tests` | Tests unitaires / intégration / e2e, reproduction de bugs | hérité |
| `dev-devops` | Docker, Compose, CI/CD, scripts, configuration | hérité |
| `lead-dev` | Review et architecture. Ne code pas, rend un verdict | `opus` |

Tous les agents de dev partagent le même workflow (`agents/_shared/workflow.md`) et les mêmes standards de code (`agents/_shared/standards.md`).

### Cadrage (cahier des charges)

`lead-project` mène l'entretien, orchestre les agents `cdc-*` par vagues, arbitre et assemble `docs/cadrage/cahier-des-charges.md`. Ces agents n'utilisent ni worktree ni Docker : ils écrivent seulement dans `docs/cadrage/` du projet, chacun ses propres fichiers.

| Agent | Produit | Modèle (Claude) |
| --- | --- | --- |
| `lead-project` | Brief, données clés, décisions, synthèse, argumentaire Go/No-Go, assemblage, versions | `opus` |
| `cdc-analyste` | Demande, audit de l'existant, contraintes, faisabilité (`02`) | hérité |
| `cdc-parties-prenantes` | Acteurs, profils utilisateurs, Mendelow, attentes, RACI (`04`) | hérité |
| `cdc-risques` | SWOT et suites (`03`), référentiel P × I, indicateurs, SLA, RPO/RTO (`05`) | hérité |
| `cdc-fonctionnel` | Cas d'utilisation, MoSCoW FP/FS/FC, user stories, UX (`06`) + `backlog.md` | hérité |
| `cdc-benchmark` | Acheter ou développer, comparatifs par brique, ressources (`07`), sources web datées | hérité |
| `cdc-architecte` | C4, séquences, interactions externes, couverture technique, sobriété (`08`) | `opus` |
| `cdc-chiffrage` | JH par lot et par profil, CAPEX/OPEX, ROI, planning (`09`) + `calculs/chiffrage.py` | hérité |
| `cdc-veille` | Stratégie, outils, sources, évolutions réelles classées par impact (`11`) | hérité |
| `cdc-relecteur` | Revue indépendante : complétude, recalculs, cohérence, 🔴/🟠/⚪ (`revue-v*.md`) | `opus` |

Le plan type, les vagues, les profils (complet / léger) et le **budget de pages par chapitre** (50 pages en complet, 25 en léger, annexes à part) sont dans `agents/_shared/cdc-plan.md`. Les règles de rédaction communes, issues des revues du CDC NovaPulse, sont dans `agents/_shared/cadrage.md`. Le modèle du brief est `templates/cadrage/brief.md`. Les référentiels d'évaluation sont dans `templates/referentiels/` (par exemple `rncp39583-bloc1.md`).

### Outillage de projet (indépendant du cadrage)

| Agent | Rôle | Garde-fous |
| --- | --- | --- |
| `jira-pilot` | Backlog Jira depuis n'importe quelle source, sprints, liens GitHub, comptes rendus de sprint (`docs/pilotage/`) | lit avant d'écrire (pas de doublon, label `src-…`) ; plan validé au-delà de 5 tickets ; jamais de suppression ; repli CSV |
| `canva-designer` | Support de présentation Canva : plan minuté, diapos autoportantes, notes courtes, vérification du rendu, suivi (`docs/presentations/`) | plan validé avant génération ; copie avant refonte ; repli en script de diapos |

## 3. Cycle de vie d'une tâche

```
 agent dev                                   lead-dev                         toi
 ─────────                                   ────────                         ───
 agentctl start <tâche> --role <rôle>
   → slot n/5, worktree agent/<tâche>,
     Docker <projet>-a<n>, ports +n×100
 code + commits dans le worktree
 TEST_CMD ✔
 agentctl stop <tâche>  (slot libéré,  ──▶  agentctl review <tâche>
   worktree conservé)                       agentctl start/run/stop (tests)
                                            reviews/<projet>/<tâche>.md  ──▶  lecture du rapport
                                            agentctl pr <tâche> --review …──▶  PR GitHub + review
                                                                              merge (toi seul)
 si 🔁 : agentctl start <tâche> (reprise) ◀─────── consigne de correction
```

Nettoyage après merge : `agentctl stop <tâche> --remove`. Cette commande supprime le worktree et les volumes Docker, et garde la branche.

### Fermeture des stacks Docker

Une stack ne doit tourner que pendant le travail effectif d'un agent :

1. **Fin de tâche** : chaque agent fait `agentctl stop <tâche>`, même en cas d'échec ou d'abandon (règle du workflow commun). Le lead dev fait de même après ses tests.
2. **Filet de sécurité automatique** : à chaque `agentctl start`, et via `agentctl gc`, le kit ferme :
   - les stacks des slots **orphelins** (worktree supprimé) ;
   - les stacks des agents **inactifs** depuis `AGENTCTL_IDLE_HOURS` (4 h par défaut : aucun fichier modifié ni commit) ;
   - les stacks **fantômes** `<projet>-a<n>` qui tournent sans slot actif. Seuls les projets connus du kit sont concernés ; tes propres stacks ne sont jamais touchées.
3. **Manuel** : `agentctl stop --all` arrête tous les agents d'un coup.

Les volumes sont conservés à l'arrêt, ce qui permet de reprendre une tâche avec sa BDD. Seuls `--purge` et `--remove` les suppriment.

## 4. Isolation : comment ça marche

| Ressource | Isolation |
| --- | --- |
| Code | worktree `workspaces/<projet>/<tâche>` sur la branche `agent/<tâche>`, **hors du dépôt** (le contexte de build Docker du projet n'est pas pollué) |
| Conteneurs, réseaux, volumes | `COMPOSE_PROJECT_NAME=<projet>-a<slot>` : chaque agent a sa propre BDD |
| Ports | chaque variable `${XXX_PORT:-défaut}` du compose est décalée de `slot × 100` (slot 2 : `APP_PORT` 80 → 280, `FORWARD_DB_PORT` 3306 → 3506). Les variables exportées priment sur le `.env` : **le compose du projet n'est jamais modifié** |
| Fichiers locaux | `.env`, `.env.local`… (`COPY_FILES`) sont copiés dans le worktree à la création |
| Concurrence | 5 slots globaux (`.state/slots/<n>`, réservation atomique par `mkdir`). Le 6ᵉ agent est refusé et ne contourne pas la limite |
| Ton environnement | slot 0 implicite : tes ports par défaut ne sont jamais utilisés par un agent |

**Conditions pour qu'un projet soit parallélisable** (vérifiées par `agentctl doctor`) :
- pas de `container_name:` fixe (exemple : `PEA-management/docker-compose.yml`, à retirer) ;
- des ports hôtes paramétrés : `'${APP_PORT:-8080}:80'` plutôt que `'8080:80'` (Laravel Sail le fait déjà) ;
- un port déclaré sans port hôte (`- "5432"`) est aussi compatible : Docker en choisit un libre.

## 5. Référence `agentctl`

| Commande | Effet |
| --- | --- |
| `start <tâche> [--role R] [--base REF] [--no-docker] [--no-setup]` | Réserve un slot, crée ou reprend le worktree, `SETUP_CMD` (à la création), `docker compose up -d --build`, `POST_UP_CMD`. Affiche `WORKTREE`, ports, `TEST_CMD` |
| `stop <tâche> [--purge] [--remove [--force]]` | `docker compose down` et libération du slot. `--purge` : volumes ; `--remove` : worktree + volumes |
| `compose <tâche> <args…>` | `docker compose` avec l'environnement de l'agent |
| `run <tâche> -- <cmd>` | Commande shell dans le worktree avec `.agent.env` chargé |
| `env <tâche>` | Affiche `.agent.env` |
| `list` | Agents actifs, tous projets confondus |
| `tasks` | Tâches du projet : état, nombre de commits, verdict de review |
| `agents` | Agents installés par `install.sh` dans chaque outil (lien ou copie) |
| `review <tâche>` | Contexte pour le lead dev : base, commits, fichiers, chemins du rapport et du template |
| `pr <tâche> [--review F] [--draft]` | Push, PR (`gh`) et review publiée en commentaire |
| `stop --all` | Arrête tous les agents actifs (tous projets) |
| `gc [--idle-hours N]` | Ferme les stacks orphelines, fantômes ou inactives depuis N h (auto à chaque `start`) |
| `init` / `doctor` | Config projet / diagnostic |

Variables d'environnement : `AGENTCTL_MAX_SLOTS` (5), `AGENTCTL_IDLE_HOURS` (4, 0 = désactivé), `AGENTCTL_AUTO_GC` (1), `AGENTCTL_PORT_STEP` (100), `AGENTCTL_WORKSPACES`, `AGENTCTL_REVIEWS`, `AGENTCTL_STATE_DIR`, `DOCKER_BIN`.

### `.agents.conf` (racine de chaque projet, optionnel)

Fichier shell sourcé, généré par `agentctl init` (modèle : `templates/agents.conf`) : `BASE_REF`, `COMPOSE_FILES`, `PORT_VARS`, `COPY_FILES`, `SETUP_CMD`, `POST_UP_CMD`, `TEST_CMD`, `DOCKER`. **Aucun secret dedans.** Exemple pour `azygo-api` (Laravel Sail) :

```bash
SETUP_CMD="composer install"
POST_UP_CMD="docker compose exec -T laravel.test php artisan migrate --seed"
TEST_CMD="docker compose exec -T laravel.test php artisan test"
```

## 6. Structure du kit

```
agents/
├── skills.md                 # ce fichier
├── install.sh                # build + installation (liens) dans ~/.claude, ~/.gemini, ~/.copilot
├── bin/agentctl              # CLI (bash 3.2, compatible macOS)
├── lib/                      # modules : common, slots, worktree, docker, cleanup, commands
├── agents/                   # SOURCE UNIQUE des agents (format neutre)
│   ├── _shared/              # workflow.md, standards.md (inclus via {{include: …}})
│   │                         # + cadrage.md, cdc-plan.md (agents de cadrage)
│   └── dev*.md, lead-dev.md, lead-project.md, cdc-*.md, jira-pilot.md, canva-designer.md
├── adapters/build.py         # source neutre → formats Claude / Gemini / Copilot / générique
├── templates/                # agents.conf, review.md, cadrage/brief.md, referentiels/*.md
├── tests/test_agentctl.sh    # tests de bout en bout (Docker simulé)
├── tests/test_build.py       # tests du générateur (build dans une copie temporaire)
├── dist/        (généré)     # sorties par outil
├── workspaces/  (ignoré)     # worktrees des agents
├── reviews/     (ignoré)     # rapports du lead dev : reviews/<projet>/<tâche>.md
└── .state/      (ignoré)     # slots actifs
```

## 7. Conventions

- **Format neutre d'un agent** (`agents/<nom>.md`). Le frontmatter contient `name` (identique au nom du fichier), `description` (sert au routage automatique, donc précise), `capabilities` (parmi `read, search, edit, shell, web, delegate, mcp`) et `model` (`default | strong | fast`). Le corps est en Markdown ; il peut utiliser `{{include: _shared/x.md}}`, `{{role}}` et `{{kit_dir}}` (chemin absolu du kit, pour lire un modèle ou une définition à l'exécution).
- **`delegate`** : lancer d'autres agents (Claude `Agent`, Copilot `agent` ; rien pour Gemini, où un sous-agent ne peut pas en appeler d'autres).
- **`mcp`** : besoin des connecteurs (Jira, Canva…). Leurs noms d'outils varient selon la configuration de chaque outil : le champ `tools` est donc **omis** et l'agent hérite de tous les outils de la session. À réserver aux agents qui en ont besoin, avec des garde-fous écrits dans leur corps.
- **Ajouter un agent** : créer `agents/<nom>.md`, puis `./install.sh`. **Ajouter un outil** : une entrée dans `TOOLS` de `adapters/build.py`.
- **Ne jamais éditer `dist/`** ni les fichiers installés dans `~/.claude/agents` etc. : ce sont des liens vers `dist/`, régénérés à chaque `./install.sh`.
- Branches des agents : `agent/<tâche>`. Commits : Conventional Commits. Les agents ne poussent jamais : seul `agentctl pr` (lancé par le lead dev) le fait.
- Scripts shell compatibles bash 3.2 : pas de tableaux associatifs, pas de `mapfile`, pas de `${var,,}`.

## 8. Commandes de développement du kit

```bash
tests/test_agentctl.sh        # tests agentctl (dépôt factice, Docker simulé)
python3 tests/test_build.py   # tests du générateur (ne touche pas dist/)
python3 adapters/build.py     # régénère dist/ sans installer
./install.sh --copy           # si un outil ne suit pas les liens symboliques
./install.sh --uninstall
```

## 9. Limites connues

- Docker doit tourner (OrbStack). Sans Docker, `start` crée quand même le worktree (`--no-docker`).
- Un service qui écoute *dans* le conteneur sur un port lui aussi décalé (ex. `${VITE_PORT}:${VITE_PORT}` dans Sail) doit lire ce port depuis l'environnement pour que le décalage fonctionne.
- Les dépendances (`vendor/`, `node_modules/`) sont réinstallées par worktree via `SETUP_CMD` : c'est plus lent au premier lancement, mais ça évite les conflits.
- `{{kit_dir}}` est résolu au moment du build : si tu déplaces le kit, relance `./install.sh`.
- Gemini CLI : `lead-project` lancé comme sous-agent travaille en séquentiel (voir § 1).
- Claude Code propose aussi `isolation: worktree` en natif. Le kit utilise volontairement son propre mécanisme, identique pour tous les outils et couplé à Docker.
