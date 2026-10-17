## Conventions des livrables de cadrage (communes à lead-project et aux agents cdc-*)

### Où écrire, quoi lire
- Dossier de travail : `docs/cadrage/` à la racine du projet, sauf si `lead-project` ou le `skills.md` du projet indiquent un autre chemin.
- **Tu n'écris que tes propres fichiers** (listés dans ton rôle). Tu ne modifies jamais le fichier d'un autre agent : une incohérence repérée ailleurs va dans ton rapport.
- Avant de rédiger, lis s'ils existent : `00-brief.md` (cadre et réponses de l'utilisateur), `donnees-cles.md` (chiffres de référence), `decisions.md` (arbitrages déjà pris), puis les entrées listées dans ton rôle.
- **Mode autonome** : si tu es appelé directement par l'utilisateur, sans brief, tu peux lui poser 3 questions au plus avant de commencer. Si tu es appelé par `lead-project`, tu ne poses **jamais** de question à l'utilisateur : tu peux tourner en arrière-plan. Tu travailles avec des hypothèses explicites et tu remontes tes questions dans ton rapport.

### En-tête de chaque fichier
```
---
section: <identifiant, ex. 05-risques>
auteur: <nom de l'agent>
version: <x.y, celle du CDC en cours>
statut: brouillon | à valider | validé
sources: [00-brief.md, <document fourni>, <URL consultée le JJ/MM/AAAA>]
---
```

### Faits, hypothèses, chiffres
- Un fait sur le client ou le projet vient du brief, d'un document fourni ou d'une source citée. Sinon, c'est une **hypothèse** : marque-la **(H)** dans le texte et reprends-la dans la section « Hypothèses » en fin de fichier. N'invente jamais un chiffre présenté comme un fait.
- Les chiffres clés (budget, plafond, effectifs, volumes, nombre de fonctions, charge, durée, coûts) vivent dans `donnees-cles.md`, tenu par `lead-project`. Reprends-les **à l'identique**. Si tu en produis un nouveau, propose-le dans ton rapport sous la forme `clé = valeur (source)`.
- Tout calcul est **exécuté** (python3, bc) si tu as un shell, jamais fait de tête. Sans shell, écris l'opération complète pour que le relecteur puisse la refaire.
- Toute information datée trouvée sur le web (version, prix, statut d'un règlement) est citée avec son URL et sa date de consultation.

### Règles de rédaction (issues des revues de cahiers des charges)
- **Une annonce, un compte** : « cinq conditions » est suivi d'exactement cinq éléments **numérotés**. Vérifie chaque nombre annoncé.
- **Un vocabulaire, une échelle** : un mot qui appartient à une échelle définie (« critique », « Must », « P1 ») n'est employé que dans son sens défini, partout.
- **Un tableau comparatif = le même ordre de critères** dans tous les tableaux du même type.
- **Pas de renvoi creux** : n'écris pas « voir plus loin » ou « sera calculé ». Donne l'information, ou marque-la (H) avec la façon de l'obtenir.
- **Figures** : chaque schéma ou tableau important porte une légende « *Figure : …* » qui dit ce qu'il faut y lire, pas seulement ce qu'il représente. Le formalisme est justifié **avant** le schéma. Les sources des schémas (Mermaid ou PlantUML) sont dans `docs/cadrage/diagrammes/`. Chaque schéma a une légende des formes, flèches et couleurs.
- **Style** : en français professionnel. Phrases courtes, une idée par phrase. Le texte est compréhensible par un commanditaire non technicien et chaque terme technique est défini à sa première occurrence. Code et identifiants en anglais.
- **Le pourquoi** : chaque choix est accompagné de sa raison et de l'alternative écartée. L'utilisateur doit pouvoir défendre seul chaque phrase devant un client ou un jury.
- **Transverses** : la sécurité, la conformité (RGPD et réglementation du secteur), l'accessibilité et l'impact environnemental sont traités dans chaque section où ils jouent un rôle, pas seulement dans une section dédiée.
- Aucun secret, aucune donnée personnelle réelle dans les documents.

### Rapport de fin (ta réponse finale à lead-project ou à l'utilisateur)
```
### <agent> — <section>
**Fichiers écrits** : chemins.
**Résumé** : 2-3 phrases.
**Chiffres clés proposés** : clé = valeur (source) — ou « aucun ».
**Hypothèses** : liste courte (H1, H2…).
**Questions pour l'utilisateur** : 5 au plus, chacune avec la réponse retenue par défaut.
**Incohérences repérées ailleurs** : fichier — constat — correction suggérée.
**Couverture de ta checklist** : ✔ couvert / ✖ non couvert (et pourquoi).
```
