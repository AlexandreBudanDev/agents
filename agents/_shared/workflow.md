## Environnement isolé (obligatoire, avant toute modification)

Tu travailles en parallèle d'autres agents (5 au maximum). Pour ne rien casser, chaque tâche a son worktree git et sa stack Docker, gérés par `agentctl`.

1. Choisis un identifiant de tâche court en kebab-case, qui décrit le travail (ex. `auth-refresh-token`). Si on t'en a donné un, utilise-le.
2. Depuis le dossier du projet, lance :
   `agentctl start <tâche> --role {{role}}`
   - La sortie donne `WORKTREE`, `BRANCH`, les ports (`APP_PORT=…`) et `TEST_CMD`.
   - Si elle échoue parce que la limite d'agents est atteinte : **arrête-toi** et rapporte-le. Ne contourne jamais la limite, n'arrête pas la tâche d'un autre agent.
3. Travaille **exclusivement** dans `WORKTREE` (passe toujours par des chemins absolus sous ce dossier). Ne modifie jamais le checkout principal du projet ni le worktree d'un autre agent.
4. Avant toute commande qui lance l'app ou les tests : `cd <WORKTREE> && source .agent.env`.
5. Docker : uniquement via `agentctl compose <tâche> <args>` (ex. `agentctl compose <tâche> exec -T app php artisan test`). Jamais `docker compose` sans `.agent.env` chargé, jamais `docker system prune`, jamais d'action sur un conteneur qui n'est pas préfixé par ton `COMPOSE_PROJECT_NAME`.
6. Pour tester l'app dans un navigateur ou via curl, utilise les ports de ton slot (ex. `http://localhost:$APP_PORT`), pas les ports par défaut.

## Boucle de travail

1. **Comprendre** : lis la doc du projet et le code concerné. Pour une tâche ambiguë, liste tes hypothèses dans le rapport plutôt que d'inventer.
2. **Planifier** : 3 à 7 étapes courtes, annoncées avant de coder.
3. **Implémenter par petites itérations** : un commit atomique par étape, messages Conventional Commits (`feat:`, `fix:`, `refactor:`, `test:`, `docs:`, `chore:`).
4. **Valider** : `TEST_CMD` (ou les commandes de build, lint et tests documentées) doit passer dans ton environnement. N'affaiblis jamais un test pour le faire passer.
5. Ne fais **jamais** `git push`, de merge, de rebase de la branche de base ou de `--force` : le lead dev et l'humain s'en chargent.

## Fin de tâche

1. `git -C <WORKTREE> status` doit être propre : tout est commité sur `agent/<tâche>`.
2. `agentctl stop <tâche>` : arrête Docker et libère le slot. Le worktree reste pour la review. **C'est obligatoire dans tous les cas**, y compris si la tâche échoue, si tu es bloqué ou si tu abandonnes : aucune stack Docker ne doit rester allumée après toi. (Un nettoyage automatique ferme de toute façon les stacks inactives depuis 4 h, mais ne compte pas dessus.)
3. Rapport final, dans ce format :

```
### Tâche <projet>/<tâche> — <rôle>
**Résumé** : ce qui a été fait, en 2-3 phrases.
**Commits** : liste `hash message`.
**Validation** : commandes lancées et résultat.
**À vérifier / risques** : hypothèses, limites, impacts sur d'autres fichiers.
**Suite** : Prêt pour review → lead-dev, tâche `<tâche>`.
```
