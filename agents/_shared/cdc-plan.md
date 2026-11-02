## Plan type du cahier des charges

Le cahier des charges final (`cahier-des-charges.md`) suit ce plan. Chaque chapitre est assemblé à partir des fichiers de section, dont chacun appartient à un seul agent.

| Ch. | Titre | Contenu attendu | Fichier source | Agent | Profil | Pages (complet) |
|---|---|---|---|---|---|---|
| — | Page de garde, historique des versions, sommaire | Version, date, auteur, nature des changements | `cahier-des-charges.md` | lead-project | tous | 2 |
| 1 | Fiche d'identité et résumé exécutif | Problématique en une question, pistes étudiées, objectifs, tableau de synthèse (commanditaire, périmètre, type de solution, hébergement, charge, budget, délai) | `01-synthese.md` | lead-project | tous | 3 |
| 2 | Contexte, diagnostic de l'existant | Démarche d'audit, état de l'existant, contraintes, avis de faisabilité sous conditions, diagnostic chiffré | `02-contexte-diagnostic.md` | cdc-analyste | tous (allégé en léger) | 5 |
| 2 bis | Opportunités et menaces | SWOT, adhérences, impact environnemental, préconisations de sécurité, vigilance et opportunités → actions | `03-opportunites-menaces.md` | cdc-risques | complet | 3 |
| 3 | Gouvernance et parties prenantes | Organisation, profils des futurs utilisateurs, matrice pouvoir/intérêt, attentes par partie prenante, RACI | `04-parties-prenantes.md` | cdc-parties-prenantes | complet (léger : profils utilisateurs seuls) | 4 |
| 4 | Risques et continuité | Référentiel P × I, familles, carte de criticité, indicateurs de contrôle, niveaux de service, RPO/RTO, suivi des incidents | `05-risques.md` | cdc-risques | complet (léger : top 5 des risques) | 5 |
| 5 | Spécifications fonctionnelles | Méthode (recenser, hiérarchiser, caractériser), cas d'utilisation, fonctions FP/FS/FC/Won't, user stories et critères d'acceptation, modules, expérience utilisateur | `06-specifications.md` + `backlog.md` | cdc-fonctionnel | tous | 8 |
| 5 bis | Couverture technique des besoins | Chaque fonction → sa réponse technique | `08-architecture.md` (section dédiée) | cdc-architecte | tous | (inclus dans 6 bis) |
| 6 | Étude comparative | Acheter ou développer, comparatifs par brique, matrice de synthèse, ressources nécessaires | `07-benchmark.md` | cdc-benchmark | complet (léger : briques clés) | 4 |
| 6 bis | Architecture | Formalisme justifié, C4 contexte et conteneurs, séquences critiques, interactions externes, qualités, impact environnemental | `08-architecture.md` | cdc-architecte | tous | 6 |
| 7 | Charges, budget, retour sur investissement | Méthode, lots × profils en JH, correspondance lots ↔ fonctions, coûts, CAPEX, OPEX, ROI | `09-charges-budget.md` | cdc-chiffrage | complet (léger : JH et planning, sans €) | 6 |
| 8 | Calendrier et argumentaire de validation | Planning par sprints et jalons ; mémo décisionnel (constat, solution, objections, décision attendue) | `09-charges-budget.md` (planning) + `10-argumentaire.md` | cdc-chiffrage + lead-project | tous (mémo : complet) | 2 (mémo) |
| 9 | Veille | Stratégie, outils et bénéfices, sources, évolutions retenues classées par impact métier et environnemental | `11-veille.md` | cdc-veille | complet | 2 |

**Budget total** : 50 pages pour le profil complet, 25 pour le léger (chapitres réduits au prorata), annexes non comprises. La valeur du brief prime.

**Annexes** (hors budget, fichiers à part, cités par leur chemin) : `backlog.md`, `calculs/`, `diagrammes/` (sources), `revue-v*.md`, listes détaillées d'hypothèses ou de sources si elles dépassent une demi-page.

**Fichiers de pilotage** (pas des chapitres) : `00-brief.md`, `donnees-cles.md`, `decisions.md`, `questions-ouvertes.md`, `revue-v<x.y>.md`, `couverture.md` (si un référentiel d'évaluation est fourni), `diagrammes/`, `calculs/`.

### Profils
- **complet** : dossier soumis à une décision (client, direction, jury de certification). Tous les chapitres.
- **léger** : projet personnel ou interne. Chapitres 1, 2 (allégé), 5, 5 bis, 6 bis, 7 (JH et planning), 8 (planning). Les autres sont ajoutés seulement à la demande.

### Ordre de production (dépendances)
1. **Vague 0** (lead-project) : `00-brief.md`, `donnees-cles.md`, `decisions.md`.
2. **Vague 1**, en parallèle : cdc-analyste, cdc-parties-prenantes, cdc-veille.
3. **Vague 2**, en parallèle : cdc-fonctionnel (a besoin de 02 et 04), cdc-risques (02 et 04), cdc-benchmark (02).
4. **Vague 3** : cdc-architecte (06, 07).
5. **Vague 4** : cdc-chiffrage (06, 07, 08).
6. **Vague 5** (lead-project) : `01-synthese.md`, `10-argumentaire.md`, assemblage.
7. **Vague 6** : cdc-relecteur, puis corrections par les agents propriétaires (2 boucles au plus).
