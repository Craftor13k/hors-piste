# Hors-Piste

Jeu d'horreur low-poly pour PC, iPhone (navigateur) et Android, jouable seul ou à plusieurs par internet, sans limite de joueurs. Fait avec Godot 4.8 (GDScript).
Univers, personnages, niveaux et modèles originaux : tout vient du projet, par son code ou des modèles de son propriétaire, sauf les musiques et deux bruitages.

## Jouer

Télécharger la dernière version dans les [releases](../../releases) :

- `hors-piste-android-arm64.apk` : téléphones Android récents ;
- `hors-piste-android-universel.apk` : téléphones Android plus anciens ;
- `hors-piste-windows.zip` : PC Windows.

**iPhone et iPad** : ouvrir <https://craftor13k.github.io/hors-piste/> dans Safari, puis Partager → « Sur l'écran d'accueil » pour jouer en plein écran. Tenir le téléphone à l'horizontale.

### Le POD

Le jeu s'ouvre dans un vaisseau, où l'on marche. Viser la manette et **Interagir** la prend en main : la souris choisit alors une planète par le hublot.

- **La jaune** (contour blanc) ouvre le menu des aventures. La première est **Hors-Piste**.
- **La bleue** (contour rouge) est encore interdite.

Échap lâche la manette. **Retour au POD**, dans le menu de Hors-Piste, y ramène.

### Pseudo et compte

Au premier lancement, choisir un pseudo.

- **Invité** : un pseudo suffit, mais il n'est pas réservé : un autre joueur peut porter le même.
- **Compte** : pseudo et mot de passe, pour être seul à le porter, sur tous ses appareils. **Profil** permet ensuite de changer l'un et l'autre.

Cliquer sur son personnage, au menu principal ou dans le menu pause, ouvre le vestiaire. Le faire glisser, à la souris ou au doigt, le fait tourner. Le vestiaire a trois pages :

- **Tenue** : skin normal, jean ou cuir ; bonnet, doudoune, moufles ou gants en cuir, bottes ; lunettes de soleil et brindille pour les admins ; sweat à capuche pour le compte Craftor.
- **Couleurs** : une roue pour teindre le cuir, le sweat, les gants et les bottes, et l'atelier. On y peint sa peau au pinceau (un rond rouge montre où ; les yeux et le motif restent), et l'on y pose des fleurs où l'on veut, sur la peau ou sur les habits.
- **Style** : le style cartoon et la couleur des boutons.

**Voir mon pseudo en troisième personne** est dans **Contrôles**.

### Classement

**Classement**, tout en bas du menu principal, montre le rang de chaque joueur : HT1, LT1, HT2, LT2, HT3, LT3, HT4, LT4, HT5 et LT5, du meilleur au dernier. Tout le monde commence en LT5. Le rang s'affiche derrière le pseudo : au-dessus de la tête, dans le chat et dans la liste des joueurs.

### Amis

**Amis**, dans le menu, permet d'ajouter un joueur par son pseudo. Une fois la demande acceptée, on voit s'il est en ligne, et **Rejoindre** entre directement dans sa partie, même déjà commencée.

### À plusieurs

Tout le monde doit avoir la même version du jeu.

- **Par internet** : **Jouer**, puis un joueur choisit **Créer une partie** et donne le code à 6 chiffres ; les autres choisissent **Rejoindre une partie**. PC, Android et iPhone peuvent jouer ensemble.
- **Partie publique** : l'interrupteur de **Créer une partie** la montre à tous dans **Chercher une partie**. Privée, il faut son code ; `/code` le rappelle en jeu.
- **Sans internet** : **Créer une partie** le détecte et crée une partie hors ligne, pour jouer seul ou sur le même Wi-Fi ; les autres font **Chercher une partie**. Avec internet, la partie créée est toujours en ligne. Si la partie n'apparaît pas dans la liste, taper l'adresse affichée chez l'hôte. Pas disponible dans un navigateur, donc pas sur iPhone.

**Inviter**, au salon et dans le menu pause, propose la partie à ses amis. Celui qui a créé la partie peut aussi taper `/invite`, `/kick`, `/ban`, `/unban` et `/whitelist` dans le chat.

On peut rejoindre une partie déjà commencée : `/code` et la liste des joueurs rappellent son code. Si l'hôte s'en va, le joueur présent depuis le plus longtemps prend sa place et la partie continue.

Sous Windows, le pare-feu peut demander une autorisation au premier hébergement (ports UDP 24565 à 24567).

## Commandes

Les touches du clavier et de la souris, la sensibilité et le champ de vision (FOV) se changent dans **Contrôles**. Avancer contre une porte suffit à la franchir.

| Action | Clavier (AZERTY) | Manette |
|---|---|---|
| Bouger / tourner | W ou Z, Q, S, D, ou flèches | Stick gauche |
| Regarder | Souris | Stick droit |
| Interagir (viser l'objet) ; à maintenir pour réanimer | Clic droit | A |
| Courir (ou avancer deux fois de suite) | X | Clic stick gauche |
| S'accroupir | Maj gauche | B |
| Glisser, allongé par terre | Maj gauche deux fois de suite | B deux fois |
| Sauter ; maintenir pour sauter en boucle | Espace | RB |
| Roulade au sol, dash en l'air | Tab | Y |
| Zoom (maintenir) ; molette : plus ou moins | V | LB |
| Phares d'un véhicule | - | |
| Capuche, avec le sweat | _ | |
| Descendre d'un véhicule | Maj gauche (s'accroupir) | B |
| Échanger l'objet tenu et celui de la seconde main | Z | |
| Liste des joueurs (maintenir) | È (P hors clavier français) | |
| Taper | Clic gauche | X |
| Changer de vue (intérieure, de dos, de face) | ' | Clic stick droit |
| Inventaire | B | Select |
| Carte | ² (sous Échap) | |
| Cases 1 à 9 de la barre | Souris 5, <, E, R, F, C, G, A, Souris 4 ; ou molette, ou chiffres | Croix gauche / droite |
| Dans l'inventaire : inventaire créatif (en créatif) ou sac de conversion (en survie) | Tab | |
| Jeter un objet | Dans l'inventaire, le glisser ailleurs que sur une case (ou cliquer dessus, puis à côté) | |
| Chat ; flèches haut et bas : messages précédents ; Tab : complète une commande ou un pseudo | T | |
| Chat de proximité, lu seulement par les joueurs à moins de 20 m | Y | |
| Parler aux joueurs proches (maintenir) | aucune, à choisir dans **Contrôles** | |
| Couper ou rétablir son micro | K | |
| Créatif / survie (admins) | F3 et F4 ensemble | |
| Commande (admins) | / | |
| Pause, retour, reprendre | Échap | Start |
| Plein écran | F11 ou Alt+Entrée | |

Sur un clavier AZERTY, « ' » et 4 sont la même touche : le chiffre 4 change donc la vue.

Le téléphone ou la manette vibre quand on tombe, prend un coup, meurt ou explose en motoneige (pas sur iPhone, où le navigateur ne le permet pas).

Sur écran tactile, un joystick et des boutons s'affichent. **Boutons tactiles**, dans le menu, permet de les déplacer et de changer leur taille.

La voix ne porte qu'à 25 m, et baisse avec la distance. Dans **Contrôles**, le micro peut s'ouvrir dès qu'on parle (par défaut), attendre qu'on maintienne « Parler », ou rester coupé. La touche K, ou l'interrupteur « Muet » du menu pause, le coupe et le rétablit à tout moment. Rien n'est enregistré.

### Détails de l'image

Dans **Contrôles**, le bouton « Détails » choisit entre trois modes :

- **Minimum** : pour un appareil lent. Image calculée plus petite, sans ombres ni traits d'encre, peu de particules.
- **Moyen** (par défaut) : allégé sur téléphone et dans un navigateur.
- **Ultra** : tout au maximum. Sur PC, relancer le jeu ajoute l'ombre des recoins, la lumière qui rebondit et la brume autour des lampes.

Le changement se voit tout de suite ; quelques détails du décor attendent l'étape suivante. Le jeu, lui, reste le même pour tous.

### Inventaire

- **Clic gauche** prend ou pose une pile ; **clic droit** en prend la moitié.
- **Maj + clic** équipe l'objet, sinon l'envoie dans la barre, sinon dans l'inventaire. Garder Maj et le clic enfoncés en passant sur d'autres objets fait de même pour chacun. Sur un objet de l'inventaire créatif, cela l'envoie dans la barre ; sur les siens, quand cet inventaire est ouvert, cela les supprime.
- **La touche d'une case de la barre**, en visant un objet, échange les deux ; sur un objet créatif, elle en remplit la case.
- **Sac de conversion** : ses 27 cases suivent le joueur d'une partie à l'autre.

Le jeu ne donne, ne retire et ne vide jamais rien de lui-même : ce que l'on porte nous suit partout, même après une capture.

### Carte

« ² » ouvre la carte : le lieu vu d'en haut ou, dans un bâtiment, l'étage où l'on est. Chaque joueur y est sa propre tête : un clic donne son pseudo. Un clic dans le vide pose un marqueur, un clic dessus l'enlève ; soi seul les voit. Glisser déplace, la molette zoome. Un joueur invisible ou en vanish n'y paraît pas, sauf pour ceux qui sont eux-mêmes en vanish.

### Marcher, rouler, s'asseoir

La marche, la course, le saut et le recul des coups suivent les nombres de Minecraft : 4,3 m/s en marchant, 5,6 en courant, 1,3 accroupi, un saut de 1,25 m. Accroupi, on ne tombe pas d'un rebord.

La roulade est rapide, mais seulement au sol et sur quelques mètres. Le dash, en l'air, emporte à treize mètres en franchissant le mur du son. Un seul dash par saut.

**Agir** sur un banc, une table ou un siège du télésiège, qui passe au ras du sol dans les gares : on s'y assoit. Avancer, sauter ou Agir relève.

### Glisser et skier

S'accroupir deux fois de suite lance une glissade : deux fois plus vite pendant une seconde. Dans une pente de plus de 10 degrés, elle ne s'arrête plus et accélère jusqu'à trois fois notre vitesse. Après trois secondes, elle renverse ceux qui sont debout. Reculer ou s'accroupir encore l'arrête ; sauter garde l'élan.

Les skis se portent à la place des bottes. Sans eux, on marche ; hors de la neige, ils ne servent à rien.

### À trouver

- **Jetski** et **Kit neige** : au village. Le kit en main, Agir sur le jetski en fait une motoneige.
- **Sniper** et **Sniper Lotus** : deux allures, mêmes effets ; introuvables sur la carte, seulement dans l'inventaire créatif. Au sol, ils brillent. Clic gauche tire, clic droit ouvre la lunette, la molette grossit. Une balle retire 75 % de vie, dans la tête tout ; l'armure en arrête une partie. Le Père Noël s'arrête cinq secondes, à chaque balle.
- **Bocal** : sur une table en terrasse du village, et six au vestiaire. La nuit, clic droit en visant des lucioles les met dedans. Il éclaire dans la main principale ou dans la seconde main, et nous suit dans le chalet, où le Père Noël finit par couper la lumière.
- **Ball** : sur la table voisine. Clic gauche la lance : son couvercle s'ouvre dans un éclair, puis se referme. Elle se ramasse.

### Chutes

Jusqu'à trois mètres environ, une chute ne fait rien ; plus haut, elle retire de la vie, et à partir de seize mètres elle est mortelle. L'armure en arrête une partie. En créatif, on ne craint rien.

### Vie

On tape jusqu'à trois mètres devant soi : le viseur devient rouge quand le coup touchera. On peut taper sans attendre, mais la barre sous le viseur repart de zéro à chaque coup : pleine, il retire 10 % de vie ; vide, 2 %. Barre pleine et en courant, il repousse plus loin. Donné en redescendant d'un saut, il est critique : une fois et demie les dégâts, et des étoiles.

Sous 30 %, l'écran rougit ; au calme, la vie remonte. À 0 %, on tombe là où on est, sans rien perdre de ce que l'on porte, jusqu'à ce qu'un autre joueur maintienne **Agir** pour nous réanimer. Un mort sur dix, joueur ou passant, est coupé en deux. Au bout d'une minute, joueurs et passants reviennent tout seuls, et le corps laissé sur place se coupe en deux ; dans le chalet, un joueur y perd une chance, sauf la dernière. Les joueurs à terre se voient à travers les murs. Si plus personne n'est debout, tout le monde repart de l'entrée avec une chance de moins.

### Admins

Les admins ont dans le menu un bouton **Parties en cours** : qui joue, où, et le code pour rejoindre. Le bouton **Joueurs** liste tous les joueurs du jeu, en ligne ou non. Dans le **Classement**, ils changent le rang d'un joueur en le faisant glisser vers un autre. **ADMIN** s'affiche devant leur pseudo.

L'interrupteur **Vanish**, dans tous les menus, les cache : personne ne les voit, ils ne ramassent rien, traversent joueurs et passants, et ni la liste des joueurs ni le chat ne parlent d'eux.

L'inventaire créatif contient des objets introuvables sur la carte. Ils servent aussi en survie ; un véhicule posé quitte alors l'inventaire, et redevient un objet quand il est détruit :

- **Cape d'invisibilité** : portée à la place du plastron, elle rend invisible, y compris pour le Père Noël. Soi seul, on se voit à moitié transparent. Clic droit l'enfile ; on l'enlève depuis l'inventaire.
- **Gravity gun** : déplace un objet, un véhicule, un passant, un joueur, un corps ou le Père Noël là où l'on vise. Clic droit maintenu : rayon bleu. Clic gauche : rayon orange, qui tient jusqu'au clic suivant. La molette éloigne ou rapproche, et un geste vif lance la prise.
- **Armure** : casque, plastron, pantalon et bottes. Clic droit pour les enfiler ; chaque pièce arrête 10 % des coups.
- **Pistolet à portails** : clic gauche pose le portail orange, clic droit le bleu. Entrer dans l'un fait sortir par l'autre.
- **Véhicules** : moto, vélo, sept voitures à deux places (Ancienne Porsche, Vieille Porsche, Ferrari 458 Italia, Ferrari F40, Lamborghini Huracan, Porsche 911, voiture de police), car, cheval, renne, bateau, dauphin, sous-marin, avion, hélicoptère, traîneau, tank, jetski, motoneige. Clic droit au sol pose celui qu'on tient, clic droit sur un véhicule fait monter, s'accroupir fait descendre, clic gauche dessus l'abîme de 10 % au plus : à zéro, il disparaît et laisse son objet au sol. Au volant du tank, clic gauche tire un obus, qui détruit un véhicule touché de plein fouet, retire 80 % de vie aux joueurs et tue les passants. Dauphin, sous-marin, avion et hélicoptère volent : sauter pour monter, courir pour baisser. Sur téléphone, on tourne en inclinant l'appareil.
- **Passants** : promeneurs, skieurs et vidéaste ont une vie, comme les joueurs. Un coup chargé retire 10 % ; à zéro, ils tombent et saignent, et on peut les traîner ou les réanimer.

### Commandes d'admin

Elles se tapent dans le chat et sont refusées aux autres joueurs. `/aide` affiche la liste complète.

| Commande | Effet |
|---|---|
| `/gm 1` | Te passe en créatif : tu te relèves sur place si tu es mort, tu voles, le Père Noël t'ignore, et l'inventaire a un bouton **Créatif** avec tous les objets |
| `/gm 0` | Te remet en survie |
| `/gm 1 <joueur>`, `/gm 0 <joueur>` | Fait de même pour un autre joueur |
| `/op <pseudo>` | Donne les droits d'admin à un joueur qui a un compte |
| `/deop <pseudo>` | Retire ces droits (impossible pour Scorpion et Craftor) |
| `/op list` | Liste les admins ; en rouge, ceux qui l'ont été et ne le sont plus |
| `/invite <pseudo>` | Invite un joueur dans la partie, même commencée |
| `/kick <pseudo>`, `/ban <pseudo>`, `/unban <pseudo>` | Exclut une fois, exclut pour de bon, lève l'exclusion ; sans effet sur les admins |
| `/whitelist`, `/whitelist off` | Réserve la partie aux invités et aux admins, ou l'ouvre à tous |
| `/pseudo block <pseudo>` | Empêche un joueur de changer de pseudo ; la refaire le lui permet de nouveau |
| `/pseudo <ancien>_<nouveau>` | Change le pseudo d'un joueur |
| `/reset <pseudo>` | Annule le mot de passe d'un compte et donne un code provisoire à transmettre au joueur (aussi dans **Profil**) |
| `/invsee <joueur>` | Ouvre l'inventaire d'un joueur, de cette partie ou d'une autre : on y prend, range, déplace ou supprime des objets |
| `/screamer <joueur>` | Demande un fichier (image, GIF, vidéo ou son), qui surgit sur l'écran d'un joueur, de cette partie ou d'une autre |

`/screamer` garde les 10 premières secondes. Images, GIF, MP3, WAV et OGG marchent partout ; vidéos et autres sons, sur PC et dans un navigateur, pas depuis l'application Android. Le son de ce fichier suit le volume **Bruitages**, dans **Contrôles**.

En créatif, sauter deux fois de suite fait voler, et deux fois encore fait retomber. En vol, on traverse les murs. Toutes les portes s'ouvrent, même s'il manque une clé ou une action, et la réanimation est immédiate. En vol, sauter fait monter et s'accroupir fait descendre.

## Déroulé

1. **Station** : ski, foule que l'on peut bousculer, papillons au ras de la neige et oiseaux dans le ciel. Des skis attendent au râtelier du départ. Un jour entier dure douze minutes : doré le matin, bleu à midi, rose le soir, puis la lune et les étoiles. Pour remonter, s'asseoir sur un siège du télésiège. Le vestiaire ouvre après deux descentes, mais la piste se reprend autant qu'on veut.
2. **Vestiaire** : on retire ses skis, on les pose au râtelier, puis le reste de son équipement. Des bocaux vides attendent sur une table.
3. **Nuit** : station déserte, des lucioles, un chalet éclairé au loin.
4. **Chalet** : trois niveaux et onze cachettes, chacune avec son énigme. Deux sorties : la porte d'entrée et ses cinq verrous, ou le garage et la Vieille Porsche à réparer : clé à molette, batterie, bougie, bidon d'essence et clé de voiture. Les objets changent de place à chaque partie. Le Père Noël traque au bruit et à la vue. Passer près d'un objet le ramasse.
5. **Fuite** : la Vieille Porsche attend devant le garage. Rouler jusqu'aux jetskis du village, ramasser un kit neige et le monter soi-même pour en faire une motoneige, voler un deltaplane dans la remise, puis remonter la piste et passer le col.
6. **Descente** : une montagne à dévaler, tour à tour en motoneige sur la neige et en deltaplane au-dessus des rochers.
   - De la motoneige à l'aile : sauter avant les rochers, puis sauter encore pour l'ouvrir.
   - De l'aile à la motoneige : viser une motoneige au sol, puis s'accroupir deux fois pour lâcher l'aile.
   - La voile a sa barre de vie. Elle s'use en volant, bien plus vite au-dessus de la neige, et chaque renne ou oiseau heurté l'abîme. À la fin du premier vol, un renne la déchire à coup sûr. Rien ne la répare : on ne peut pas tout descendre en volant. En lambeaux, elle lâche, et l'on reprend au dernier décollage.
   - Le Père Noël charge droit derrière nous, en alternance avec les rennes ; des oiseaux arrivent en groupe. Courir allume une fusée.
   - La caméra se tourne à la souris, au doigt ou au stick droit, et reste où on la met.
7. **Prison** : la police préfère croire l'imposteur. Le vrai Père Noël est au cachot, dans la cellule d'à côté : celui qui nous poursuivait est le père Fouettard.
   - Dévisser les toilettes à la cuillère pour ramper dans les conduits, et les remettre en place avant chaque appel : trois gardiens entrent vraiment vérifier la cellule. S'ils voient le trou, ils revissent tout.
   - Coucher un mannequin : l'oreiller de la cellule, la brosse d'une serpillière en guise de perruque, le linge de la machine à laver.
   - Une tenue de policier, à porter à la place du pantalon, trompe gardiens et caméras tant qu'on ne court pas.
   - La clé du cachot est dans le casier du geôlier. Sortir par le toit, avec le Père Noël et un deltaplane volé au magasin des saisies.
8. **Villa** : les sirènes hurlent. Sauter du toit, ouvrir l'aile en l'air, viser une voiture et s'accroupir deux fois pour tomber au volant. Semer la police dans le parc, ou se cacher dans la grange, puis s'asseoir sur le télésiège.
9. **Repaire** : le père Fouettard dort. Prendre une corde, le ligoter sans bruit, et le charger sur le traîneau.
10. **Tournée** : le larguer dans la cour de la prison, puis livrer cinq cadeaux dans une ville en fête. Prendre un cadeau dans la hotte, s'accroupir deux fois au-dessus d'une cheminée éclairée, le poser sous le sapin, remonter par la cheminée, qui nous recrache en deltaplane, et retomber sur le traîneau.

## Développer

1. Installer [Godot 4.8](https://godotengine.org/download).
2. Ouvrir `project.godot`, puis appuyer sur F5.

Démarrer sur une phase précise (`pod`, `ski`, `locker`, `night`, `chalet`, `route`, `descent`, `prison`, `villa`, `den`, `tour`) :

    godot --path . -- --phase=chalet

Lancer tous les tests, dont des parties à deux et trois processus :

    godot --headless --path . --import
    bash tests/run.sh chemin/vers/godot                                      # Linux
    powershell -File tests/run.ps1 -Godot chemin\vers\Godot_console.exe      # Windows

Lire d'abord les [règles de développement](CLAUDE.md), dont la première : jamais de son sans que ce soit demandé. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) décrit l'organisation du code, le réseau et la publication d'une version.
