# Hors-Piste

Jeu d'horreur low-poly pour PC et Android, jouable seul ou jusqu'à 4 sur le même Wi-Fi. Fait avec Godot 4.8 (GDScript).
Univers, personnages, niveaux, modèles et sons originaux : tout est généré par le code du projet.

## Jouer

Télécharger la dernière version dans les [releases](../../releases) :

- `hors-piste-android-arm64.apk` : téléphones Android récents ;
- `hors-piste-android-universel.apk` : téléphones Android plus anciens ;
- `hors-piste-windows.zip` : PC Windows.

### À plusieurs

1. Tous les appareils sont sur le même Wi-Fi, avec la même version du jeu.
2. Un joueur choisit **Héberger une partie**, les autres **Rejoindre une partie**.
3. Si la partie n'apparaît pas dans la liste, taper l'adresse affichée chez l'hôte.

Sous Windows, le pare-feu peut demander une autorisation au premier hébergement (ports UDP 24565 et 24566).

## Commandes

| Action | Clavier (AZERTY) | Manette |
|---|---|---|
| Bouger / tourner | ZQSD ou flèches | Stick gauche |
| Regarder | Souris | pas encore |
| Interagir (viser l'objet) | E | A |
| Courir | Maj | Clic stick gauche |
| S'accroupir | Ctrl ou C | B |
| Lampe | F | Y |
| Pause | Échap | Start |
| Plein écran (PC) | F11 ou Alt+Entrée | |

Sur écran tactile, un joystick et des boutons s'affichent.

## Déroulé

1. **Station** : ski, foule que l'on peut bousculer, musique calme, jusqu'à la fermeture des pistes.
2. **Vestiaire** : on retire l'équipement, la musique s'arrête.
3. **Nuit** : station déserte, un chalet éclairé au loin.
4. **Chalet** : labyrinthe fermé, trois objets à trouver, le Père Noël traque au bruit et à la vue.
5. **Descente** : motoneige, puis deltaplane jusqu'à la vallée.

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
