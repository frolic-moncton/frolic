# Comment travailler sur Frolic

**Règle d'or : on ne pousse jamais directement sur `main`.**

## Le parcours d'une tâche

1. **Choisir.** Dans Projects, prends une tâche qui t'est assignée et passe-la à `In Progress`. Une seule à la fois.
2. **Créer la branche.** Ouvre la tâche. À droite, sous **Development**, clique sur **Create a branch**.
3. **Récupérer la branche.**

   ```bash
   git fetch origin
   git switch nom-de-la-branche
   ```

4. **Travailler**, puis enregistrer en petites étapes.

   ```bash
   git status
   git add chemin/du/fichier
   git commit -m "Ajoute le filtre Gratuit"
   git push
   ```

5. **Ouvrir une pull request.** Écris `Closes #12` dans la description, avec le numéro de ta tâche.
6. **Faire relire** par le membre indiqué dans [docs/ROLES.md](docs/ROLES.md).
7. **Fusionner** avec **Squash and merge**. La tâche se ferme toute seule.
8. **Revenir à jour.**

   ```bash
   git switch main
   git pull
   ```

## Avant de commencer chaque jour

```bash
git switch main
git pull
```

## À ne jamais publier

Mots de passe, clés, fichier `.env`, courriels d'utilisateurs, entente d'équipe. Si une clé est publiée par erreur, préviens l'équipe et **remplace la clé tout de suite**. La supprimer du code ne suffit pas, car elle reste dans l'historique.

## Avec l'IA

- Donne-lui une seule tâche à la fois.
- Lis et teste ce qu'elle produit avant de l'enregistrer.
- Ne lui donne jamais une clé ni une donnée personnelle.
