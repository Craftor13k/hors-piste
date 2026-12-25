# Hors-Piste

Jeu d'horreur low-poly pour PC, iPhone (navigateur) et Android, jouable seul ou jusqu'à 4 par internet. Fait avec Godot 4.8 (GDScript).
Univers, personnages, niveaux, modèles et sons originaux : tout est généré par le code du projet.

## Jouer

Télécharger la dernière version dans les [releases](../../releases) :

- `hors-piste-android-arm64.apk` : téléphones Android récents ;
- `hors-piste-android-universel.apk` : téléphones Android plus anciens ;
- `hors-piste-windows.zip` : PC Windows.

**iPhone et iPad** : ouvrir <https://craftor13k.github.io/hors-piste/> dans Safari, puis Partager → « Sur l'écran d'accueil » pour jouer en plein écran. Tenir le téléphone à l'horizontale.

### Pseudo et compte

Au premier lancement, choisir un pseudo : personne d'autre ne pourra le prendre.

- **Invité** : un pseudo suffit. Il reste lié à l'appareil, et redevient libre après 90 jours sans jouer.
- **Compte** : pseudo et mot de passe, pour le garder pour toujours et sur tous ses appareils.

Cliquer sur le personnage du menu ouvre le vestiaire.

### Amis

**Amis**, dans le menu, permet d'ajouter un joueur par son pseudo. Une fois la demande acceptée, on voit s'il est en ligne, et **Rejoindre** entre directement dans son salon.

### À plusieurs

Tout le monde doit avoir la même version du jeu.

- **Par internet** : un joueur choisit **Créer une partie en ligne** et donne le code à 6 chiffres ; les autres choisissent **Rejoindre avec un code**. PC, Android et iPhone peuvent jouer ensemble.
- **Sur le même Wi-Fi, sans internet** : **héberger** et **rejoindre**. Si la partie n'apparaît pas dans la liste, taper l'adresse affichée chez l'hôte. Pas disponible sur iPhone.

Sous Windows, le pare-feu peut demander une autorisation au premier hébergement (ports UDP 24565 et 24566).

## Commandes

Les touches du clavier et de la souris se changent dans **Contrôles**. Avancer contre une porte suffit à la franchir.

| Action | Clavier (AZERTY) | Manette |
|---|---|---|
| Bouger / tourner | ZQSD ou flèches | Stick gauche |
| Regarder | Souris | pas encore |
| Interagir (viser l'objet) ; à maintenir pour réanimer | E | A |
| Courir | Maj | Clic stick gauche |
| S'accroupir | Ctrl ou C | B |
| Sauter | Espace | RB |
| Lampe | F | Y |
| Taper | Clic gauche | X |
| Changer de vue (intérieure, de dos, de face) | ' | Clic stick droit |
| Inventaire | B | Select |
| Cases de la barre | 1 à 9, ou molette | |
| Chat | T | |
| Commande (admins) | / | |
| Pause, retour, reprendre | Échap | Start |
| Plein écran | F11 ou Alt+Entrée | |

Sur un clavier AZERTY, « ' » et 4 sont la même touche : la case 4 utilise donc le 4 du pavé numérique. Tout se change dans **Contrôles**.

Sur écran tactile, un joystick et des boutons s'affichent. **Boutons tactiles**, dans le menu, permet de les déplacer et de changer leur taille.

### Vie

Un coup retire 10 % de vie. Sous 30 %, l'écran rougit et le cœur bat ; au calme, la vie remonte. À 0 %, on tombe là où on est, avec tous ses objets autour de soi, jusqu'à ce qu'un autre joueur maintienne **Agir** pour nous réanimer. Si plus personne n'est debout, tout le monde repart de l'entrée avec une chance de moins.

### Commandes d'admin

Elles se tapent dans le chat et sont refusées aux autres joueurs. `/aide` affiche la liste complète.

| Commande | Effet |
|---|---|
| `/gm 1` | Te passe en créatif : tu voles, le Père Noël t'ignore, et l'inventaire a un bouton **Créatif** avec tous les objets |
| `/gm 0` | Te remet en survie |
| `/op <pseudo>` | Donne les droits d'admin à un joueur qui a un compte |
| `/deop <pseudo>` | Retire ces droits (impossible pour Scorpion et Craftor) |
| `/op list` | Liste les admins ; en rouge, ceux qui l'ont été et ne le sont plus |

En créatif, sauter deux fois de suite fait voler, et deux fois encore fait retomber. En vol, sauter fait monter et s'accroupir fait descendre.

## Déroulé

1. **Station** : ski, foule que l'on peut bousculer, musique calme, jusqu'à la fermeture des pistes.
2. **Vestiaire** : on retire l'équipement, la musique s'arrête.
3. **Nuit** : station déserte, un chalet éclairé au loin.
4. **Chalet** : trois niveaux, des clés, un coffre et des énigmes pour obtenir trois objets ; le Père Noël traque au bruit et à la vue. Passer près d'un objet le ramasse.
5. **Descente** : motoneige, puis deltaplane jusqu'à la vallée. Sapins, boules de neige et chocs entre joueurs font exploser la motoneige ; le Père Noël est plus rapide mais tourne mal.

## Développer

1. Installer [Godot 4.8](https://godotengine.org/download).
2. Ouvrir `project.godot`, puis appuyer sur F5.

Démarrer sur une phase précise (`ski`, `locker`, `night`, `chalet`, `descent`) :

    godot --path . -- --phase=chalet

Lancer tous les tests, dont une partie à deux processus :

    godot --headless --path . --import
    bash tests/run.sh chemin/vers/godot                                      # Linux
    powershell -File tests/run.ps1 -Godot chemin\vers\Godot_console.exe      # Windows

Voir [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) pour l'organisation du code, le réseau et la publication d'une version.
