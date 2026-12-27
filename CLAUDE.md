# Règles de développement

Elles s'appliquent à tout le monde, humains et assistants. L'organisation du code est décrite dans [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

1. **Jamais de son sans ordre.** Ne jamais ajouter de bruitage ni de musique si le propriétaire du projet ne l'a pas demandé explicitement. Seuls sons autorisés, tous demandés par lui : le fichier qu'un admin choisit avec `/screamer` ; depuis la 0.16, les musiques de `assets/musique` et les deux bruitages de `assets/sons` (clic de souris, caractère écrit), joués par `scripts/core/jukebox.gd` ; depuis la 0.18, la voix des joueurs proches, par `scripts/core/voice.gd`.
2. **Commandes.** Toute nouvelle commande du chat est réservée aux admins et leur est ouverte d'office : elle s'ajoute à la liste de `scripts/core/commands.gd`.
3. **Textes.** Pas de contour autour des textes, mais une lueur : `Fonts.glow` et `Fonts.halo`.
4. **Ressources.** Rien qui soit repris d'un autre jeu ou d'un mod : seulement des créations du projet, ou des ressources sous licence compatible dont la source est notée.
5. **Bugs.** Un bug corrigé s'accompagne d'un test qui échouait avant la correction.
6. **Inventaires.** Le jeu ne gère jamais l'inventaire des joueurs : il ne leur donne rien, ne leur retire rien et ne vide rien de lui-même. Tout part d'un geste du joueur (ramasser, se servir, jeter, utiliser un objet), et ce qu'il porte le suit d'une phase à l'autre, même après une chute ou une capture. Seules les commandes d'admin font exception.
