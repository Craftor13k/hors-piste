# Architecture

## Code

| Fichier ou dossier | Rôle |
|---|---|
| `scripts/core/main.gd` | Enchaîne les phases ; menu, salon, pause |
| `scripts/core/net.gd` | Réseau : salon, découverte, événements, voyage entre phases |
| `scripts/core/game.gd` | État du joueur local (objets, chances), signaux, touches |
| `scripts/core/sfx.gd` | Musiques et bruitages synthétisés |
| `scripts/core/low_poly.gd` | Maillages facettés, sapins, forêts, terrain |
| `scripts/core/figure.gd` | Personnages, animations et ragdolls |
| `scripts/core/fx.gd`, `snow_tracks.gd` | Particules et traces dans la neige |
| `scripts/core/interactable.gd` | Objet utilisable, à viser |
| `scripts/player/` | Joueur local (`player.gd`) et joueurs distants (`avatar.gd`) |
| `scripts/enemy/santa.gd` | IA : ronde, enquête, poursuite, recherche, capture |
| `scripts/world/` | Une phase par fichier, dérivée de `Level` ; décors dans `scenery.gd` |
| `scripts/ui/hud.gd` | Interface, viseur et commandes tactiles |

Le plan du chalet est un simple texte dans `maze.gd` : le modifier suffit à changer le niveau, et les tests vérifient que tout reste accessible.

## Multijoueur

Un joueur héberge, les autres se connectent (ENet, 4 joueurs). Une partie seul suit exactement le même code : le joueur est son propre hôte.

- L'hôte décide de tout ce qui compte : Père Noël, ramassages, serrures, captures, changement de phase.
- `Net.request("take", …)` : un joueur demande ; l'hôte valide dans `on_request`.
- `Net.event("taken", …)` : l'hôte annonce ; tout le monde l'applique dans `on_event`.
- `Net.tell("knock", …)` : effet sans enjeu, envoyé directement aux autres.
- `Net.ready_for("chalet")` : la phase change quand tous les joueurs sont prêts.
- Chaque joueur envoie sa position 20 fois par seconde ; `Avatar` l'affiche.

Limites : réseau local seulement ; la foule de la station est simulée par chaque joueur ; si l'hôte part, la partie s'arrête. Jouer par internet demandera un serveur.

## Intégration continue

`.github/workflows/tests.yml`, sur chaque pull request et chaque push sur `main` :

1. **tests** : onze suites en parallèle, dont deux processus qui jouent ensemble ;
2. **build** : APK (arm64 et universel) et version Windows, signature vérifiée ;
3. **smoke** : la version Windows exportée démarre et charge les cinq phases.

L'APK est construit et vérifié, mais pas lancé sur un téléphone : cela reste à faire à la main.

## Publier une version

1. Augmenter `config/version` dans `project.godot`, puis `version/name` et `version/code` des deux préréglages Android dans `export_presets.cfg`.
2. Fusionner dans `main`, puis pousser un tag :

       git tag v0.3.0
       git push origin v0.3.0

La release est créée seulement si les trois étapes réussissent. Le secret `ANDROID_KEYSTORE_BASE64` contient la clé de signature : la changer obligerait les joueurs à désinstaller le jeu.

## Travail en équipe

- Une branche par fonctionnalité, puis une pull request relue vers `main`.
- Un bug corrigé s'accompagne d'un test qui échouait avant la correction.
- Modèles, images et sons binaires passent par Git LFS.
- N'ajouter que des ressources créées pour le projet ou sous licence compatible, en notant leur source.
