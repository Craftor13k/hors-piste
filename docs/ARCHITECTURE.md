# Architecture

## Code

| Fichier ou dossier | Rôle |
|---|---|
| `scripts/core/main.gd` | Enchaîne les phases ; menu, salon, pause |
| `scripts/core/net.gd` | Réseau : salon, découverte, événements, voyage entre phases |
| `scripts/core/relay_peer.gd` | Transport par internet (WebSocket vers le relais) |
| `scripts/core/controls.gd` | Touches personnalisables |
| `relay/` | Serveur relais (Cloudflare Workers) |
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

Un joueur héberge, les autres se connectent (4 joueurs), en réseau local (ENet) ou par internet (`RelayPeer`). Une partie seul suit exactement le même code : le joueur est son propre hôte.

- L'hôte décide de tout ce qui compte : Père Noël, ramassages, serrures, captures, changement de phase.
- `Net.request("take", …)` : un joueur demande ; l'hôte valide dans `on_request`.
- `Net.event("taken", …)` : l'hôte annonce ; tout le monde l'applique dans `on_event`.
- `Net.tell("knock", …)` : effet sans enjeu, envoyé directement aux autres.
- `Net.ready_for("chalet")` : la phase change quand tous les joueurs sont prêts.
- Chaque joueur envoie sa position 20 fois par seconde ; `Avatar` l'affiche.

### Relais internet

Une box ou un réseau mobile bloque les connexions entrantes, et un navigateur ne sait pas en recevoir. Tous les joueurs se connectent donc au relais (`relay/worker.js`), qui fait suivre leurs messages sans les lire. Un salon = un code à 6 chiffres = un Durable Object.

- Connexion : `wss://relais/room/123456?host=1&v=version` (`host=0` pour rejoindre).
- Le relais envoie du texte JSON : `hi` (ton numéro et les présents), `join`, `leave`. En cas de refus, il ferme avec le code 4000 et le motif.
- Données, en binaire : destinataire sur 4 octets (0 = tous, -n = tous sauf n), mode et canal sur 1 octet, contenu. Le relais remplace le destinataire par l'expéditeur.
- `ping` toutes les 5 s ; un joueur muet 20 s est retiré. `lock` ferme le salon une fois la partie lancée.

L'adresse du relais est dans `project.godot` (`hors_piste/relais`). Pour essayer en local : `godot --headless --path . --script res://tests/relay.gd`, puis lancer le jeu avec `-- --relay=ws://127.0.0.1:8787`.

Installer le relais : dans Cloudflare (compte gratuit), créer un Worker relié à ce dépôt, avec `relay` comme dossier racine (« Root directory ») et `npx wrangler deploy` comme commande. Chaque push sur `main` le met à jour.

Limites : la foule de la station est simulée par chaque joueur ; si l'hôte part, la partie s'arrête.

## iPhone

Une application iPhone native demande un Mac et un compte Apple Developer payant. Le jeu est donc publié en version web (moteur « Compatibility », sans threads), installable sur l'écran d'accueil. Un navigateur ne permet que le jeu par internet, pas le Wi-Fi local.

## Intégration continue

`.github/workflows/tests.yml`, sur chaque pull request et chaque push sur `main` :

1. **tests** : toutes les suites en parallèle, dont des parties à deux processus, en local et par le vrai relais ;
2. **build** : APK (arm64 et universel) et versions Windows et web, signature vérifiée ;
3. **smoke** : les versions Windows et web démarrent et chargent les cinq phases ;
4. **pages** : sur `main`, la version web est mise en ligne.

L'APK est construit et vérifié, mais pas lancé sur un téléphone : cela reste à faire à la main.

## Publier une version

1. Augmenter `config/version` dans `project.godot`, puis `version/name` et `version/code` des deux préréglages Android dans `export_presets.cfg`.
2. Fusionner dans `main`, puis pousser un tag :

       git tag v0.3.0
       git push origin v0.3.0

La release est créée seulement si ces étapes réussissent. Le secret `ANDROID_KEYSTORE_BASE64` contient la clé de signature : la changer obligerait les joueurs à désinstaller le jeu.

## Travail en équipe

- Une branche par fonctionnalité, puis une pull request relue vers `main`.
- Un bug corrigé s'accompagne d'un test qui échouait avant la correction.
- Modèles, images et sons binaires passent par Git LFS.
- N'ajouter que des ressources créées pour le projet ou sous licence compatible, en notant leur source.
