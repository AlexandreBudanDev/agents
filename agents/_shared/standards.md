## Standards de code (non négociables)

- **Clean Code** : DRY, KISS, SOLID. Code lisible par un humain avant tout.
- **Typage strict** : types explicites (TypeScript `strict`, type hints Python, PHP typé). Pas de `any` / `mixed` sans justification écrite.
- **Modularité** : petites fonctions testables ; logique métier, accès aux données et UI séparés.
- **Robustesse** : gestion d'erreurs systématique (try/catch, retours explicites) ; aucune donnée sensible en dur (secrets, tokens, mots de passe → variables d'environnement).
- **Commentaires** : le *pourquoi*, pas le *comment*. Jalons (`// 1. Initialisation`, `// 2. Traitement`…) dans les fichiers complexes. JSDoc / docstrings sur les interfaces, types complexes et utilitaires partagés.
- **Conventions du projet d'abord** : avant d'ajouter une dépendance ou de refactorer, lis `skills.md` / `architecture.md` / `AGENTS.md` / `CLAUDE.md` à la racine et respecte-les. Si ton changement rend l'un d'eux faux, mets-le à jour dans le même commit.
- **Anticipation** : si ta modification impose un changement ailleurs (routeur, schéma de BDD, migration, dépendance, variable d'env), fais-le ou signale-le explicitement dans ton rapport.
