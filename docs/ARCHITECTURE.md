# Architecture

Les règles à suivre sont dans [CLAUDE.md](../CLAUDE.md).

## Code

| Fichier ou dossier | Rôle |
|---|---|
| `scripts/core/main.gd` | Enchaîne les phases ; menu, salon, pause |
| `scripts/core/net.gd` | Réseau : salon, découverte, événements, voyage entre phases |
| `scripts/core/relay_peer.gd` | Transport par internet (WebSocket vers le relais) |
| `scripts/core/controls.gd` | Touches personnalisables |
| `scripts/core/account.gd` | Pseudo, compte et session du joueur |
| `scripts/core/tiers.gd` | Rangs du classement, badge des admins, et leur dessin |
| `scripts/core/pouch.gd` | Sac de conversion, gardé par le serveur (`bag`) et sur l'appareil |
| `scripts/core/jukebox.gd` | Musiques et bruitages, les seuls sons avec celui de `/screamer` |
| `scripts/core/friends.gd` | Liste d'amis et présence |
| `scripts/core/commands.gd` | Commandes d'admin du chat |
| `scripts/core/web_text.gd` | Saisie de texte sur téléphone dans un navigateur |
| `scripts/core/parcels.gd` | Gros envois d'un joueur à un autre, en morceaux |
| `scripts/core/direct.gd`, `peek.gd` | Ligne directe avec un joueur d'une autre partie ; `/invsee` |
| `scripts/core/reel.gd` | Contenu d'un `/screamer` : images, son, ou les deux |
| `scripts/core/gif.gd`, `windows_film.gd`, `web_file.gd` | Lecture des GIF et WebP animés, des vidéos sous Windows, et des fichiers dans un navigateur |
| `relay/` | Serveur (Cloudflare Workers) : relais `worker.js`, comptes `accounts.js` |
| `web/service.js`, `tools/site.sh` | Le site : la page est redemandée à chaque visite, et chaque gros fichier porte un nom tiré de son contenu. Une actualisation donne donc la dernière version (`tests/site.mjs`) |
| `scripts/core/game.gd` | État du joueur local (objets, chances), signaux, touches |

| `scripts/core/low_poly.gd` | Maillages facettés et leur matière, sapins, forêts, terrain |
| `scripts/core/sculpt.gd` | Formes lisses des personnages, en deux finesses |
| `scripts/core/daylight.gd` | Lumière du lieu, pour les matières qui s'éclairent elles-mêmes |
| `scripts/core/figure.gd` | Personnages, animations et ragdolls |
| `scripts/core/hero.gd` | Le joueur : son modèle, ses animations, ses skins et ses accessoires (`scripts/player/look.gd`) |
| `scripts/core/rigged.gd`, `folk.gd` | Ce qui relie un squelette aux membres d'une `Figure` ; les passants et la police, avec leurs propres animations |
| `scripts/core/paints.gd` | Peintures des skins : numéro tiré du contenu, envoi entre joueurs |
| `scripts/world/car_body.gd` | Les voitures : roues, volant, habitacle, et ce qui s'ouvre |
| `scripts/world/jet_body.gd`, `beams.gd` | Jetski, kit neige et chenille ; phares |
| `scripts/world/space_pod.gd`, `gold_planet.gd` | Le POD, d'où l'on choisit sa planète ; la planète jaune et ses anneaux |
| `scripts/ui/adventures.gd`, `glitch.gd` | Menu de la planète jaune ; « ERROR » de la planète bleue |
| `scripts/ui/paint_room.gd`, `easel.gd`, `color_wheel.gd` | L'atelier ; le pinceau et la peinture ; la roue des couleurs |
| `scripts/core/fx.gd`, `snow_tracks.gd` | Particules et traces dans la neige |
| `scripts/core/interactable.gd` | Objet utilisable, à viser |
| `scripts/player/` | Joueur local (`player.gd`), joueurs distants (`avatar.gd`), tenues (`look.gd`), cadavres et sang (`corpse.gd`) |
| `scripts/player/stride.gd`, `dash.gd` | Marche, saut et recul, aux nombres de Minecraft ; roulade et dash |
| `scripts/player/fall.gd`, `dust.gd` | Dégâts de chute ; poussière des pas, des sauts et des glissades |
| `scripts/player/name_tag.gd`, `aura.gd` | Nom au-dessus de la tête ; contour épais de ce que tient le gravity gun |
| `scripts/player/bouquet.gd` | Les fleurs posées par le joueur sur son personnage |
| `scripts/core/boom.gd` | Le mur du son du dash |
| `scripts/player/ball.gd` | La Ball et son ouverture |
| `scripts/player/skid.gd`, `shake.gd` | Glissade au sol ; secousses de la caméra |
| `scripts/player/gravity_gun.gd`, `beam.gd` | Gravity gun : prises et messages ; ses deux rayons |
| `scripts/player/rifle.gd`, `shots.gd` | Sniper : modèle et métal miroir ; balles |
| `scripts/nature/` | Brise, oiseaux, papillons, lucioles, bocal, et les traînées de vent du deltaplane (`ribbon.gd`) |
| `scripts/enemy/santa.gd` | IA : ronde, enquête, poursuite, recherche, capture |
| `scripts/world/` | Une phase par fichier, dérivée de `Level` ; décors dans `scenery.gd` |
| `scripts/world/house.gd` | Bâtiment à étages avec quelqu'un qui rôde : ce que le chalet et la prison partagent |
| `scripts/world/maze.gd` | Plan d'un bâtiment, en texte, et recherche de chemin |
| `scripts/world/chalet.gd`, `prison.gd` | Les énigmes, les cachettes et les sorties de chacun |
| `scripts/world/things.gd` | Forme et image des petits objets |
| `scripts/world/getaway.gd` | La fuite : la station de nuit, plus les jetskis, la remise et le col |
| `scripts/world/night_land.gd` | Paysage de nuit où le vrai Père Noël nous accompagne : base de `villa.gd`, `den.gd` et `tour.gd` |
| `scripts/world/saint.gd` | Le vrai Père Noël, qui nous suit |
| `scripts/world/landings.gd` | Se laisser tomber sur une voiture, une cheminée, le traîneau : viseur et chute |
| `scripts/world/chairlift.gd` | Le télésiège : une boucle, dont chaque siège est un `Seat` |
| `scripts/world/sleigh.gd`, `reindeer.gd` | Le traîneau, sa hotte qui se vide, et ses rennes |
| `scripts/world/slope.gd`, `descent.gd`, `arrest.gd` | La montagne ; la course ; l'arrestation, tout en bas |
| `scripts/world/parquet.gd` | Parquet ciré, où la pièce se reflète |
| `scripts/world/portals.gd` | Paires de portails, une par joueur |
| `scripts/world/vehicle.gd`, `vehicles.gd` | Un véhicule (modèle, conduite) ; ceux d'une phase (poser, monter, ranger) |
| `scripts/ui/fonts.gd` | Polices des titres et des textes |
| `scripts/world/loot.gd` | Objets posés, portés, enfermés ou lâchés |
| `scripts/world/gleam.gd` | Contour jaune et étincelles d'un objet précieux au sol |
| `scripts/world/cumulus.gd`, `cloud_mist.gd` | Nuages, et la brume qu'on voit dedans ; formes calculées d'avance par `tools/clouds.gd` |
| `scripts/world/backdrop.gd` | Nuages peints au fond du ciel |
| `scripts/world/hours.gd` | Heure de la journée : soleil et couleurs du ciel |
| `scripts/world/seat.gd` | Bancs et sièges où s'asseoir |
| `scripts/world/planet.gd` | Planète du ciel ; son motif damassé est dessiné d'avance par `tools/planet.gd` |
| `scripts/world/blood.gd` | Sang liquide, qui reflète la scène |
| `scripts/world/sun_shafts.gd` | Rayons de soleil entre les nuages |
| `scripts/ui/hud.gd` | Interface, viseur et commandes tactiles |
| `scripts/ui/danger.gd`, `health_bar.gd` | Barre de vie ; effets sous 30 % |
| `scripts/ui/games_panel.gd` | Parties en cours et joueurs, pour les admins ; parties publiques, pour tous |
| `web/chargement.html`, `assets/chargement.png` | Écran de chargement. L'image se refait avec `--shots=<dossier> --only=chargement` |
| `scripts/ui/ranking.gd` | Classement ; les admins y déplacent les joueurs |
| `scripts/ui/hero_view.gd`, `lobby_names.gd` | Personnage du menu pause ; joueurs du salon |
| `scripts/ui/touch_pad.gd` | Un bouton tactile |
| `scripts/ui/touch_editor.gd` | Place et taille des boutons tactiles |
| `scripts/ui/glow_button.gd` | Boutons des menus, avec leur lueur sous la souris |
| `scripts/ui/player_list.gd` | Liste des joueurs de la partie |
| `scripts/ui/map_view.gd` | La carte : une caméra à plat au-dessus du niveau, coupée sous le plafond à l'intérieur |
| `scripts/ui/scope.gd` | Lunette du sniper |
| `scripts/ui/petals.gd` | Traînée de vent et pétales de la souris, dans les menus |
| `scripts/ui/rummage.gd`, `icons.gd` | Fenêtre de `/invsee` ; dessin de chaque objet |
| `scripts/ui/screamer.gd` | `/screamer` : choix du fichier, affichage et son |
| `scripts/ui/` | Barre et inventaire, chat, profil, amis, vestiaire, contrôles |

Le plan du chalet est un simple texte dans `maze.gd`, un par niveau : le modifier suffit à changer le niveau, et les tests vérifient que tout reste accessible. L'origine de chaque objet est décrite en tête de `chalet.gd`. La suite `puzzles` joue douze parties en n'utilisant que ce qui est déjà atteignable : une clé enfermée derrière sa propre serrure la ferait échouer.

## POD et aventures

Au lancement, `main.gd` ouvre la phase `pod`, qui ne concerne que ce joueur : rien ne passe par le réseau. Une aventure de plus est une ligne dans `Adventures.CARDS` et un cas dans `main._land`. Les tests commencent directement au menu de Hors-Piste.

## Vie et mort

Chaque joueur tient le compte de sa propre vie. Un coup est annoncé par `share("hit")` ; à 0 %, la victime annonce `share("fell")`. Tous appellent alors `Level.death`, qui pose le corps et inscrit le joueur dans `downed`. Il garde ce qu'il porte. `share("revive")` le relève ; si tout le monde est à terre, l'hôte appelle `wiped()`.

## Multijoueur

Mourir (`level.gd`) : à terre depuis `RESPAWN` secondes, un joueur ou un passant revient seul, sur décision de l'hôte (`respawn`, `npc_back`). `Corpse.split` coupe alors en deux le corps qu'il laisse.

Ball (`loot.gd`, `ball.gd`) : le joueur demande `hurl`, l'hôte répond `hurled` et chacun calcule le même vol et joue l'ouverture.

Père Noël (`scripts/enemy/noel.gd`) : un modèle à squelette, qui répond aux mêmes ordres qu'une `Figure`. Quand `caught` arrive, `Santa.devour` joue son repas chez chacun ; le corps ne tombe qu'à la fin.

Joueur (`scripts/core/hero.gd`) : `Figure.dressed` renvoie un `Hero`, une `Figure` dont les membres simples sont invisibles. Quand une animation joue, ils suivent les os ; quand le jeu pose lui-même le personnage (assis, menotté, ragdoll) ou lui lève un bras, les os les suivent. `Look` est une liste de 0 et de 1 : le skin, puis chaque accessoire. `Net.look` retire à qui n'est pas admin les lunettes et la brindille, quoi qu'il envoie.

Voitures : `Vehicle` calcule le mouvement et `CarBody` montre le modèle. Le conducteur envoie la position de son volant dans `aim`, ce qui fait pivoter les roues chez les autres.

Chalet : l'hôte coupe et rétablit la lumière (`power`). `Level.dark` le dit au reste du jeu.

Passants (`resort.gd`) : chaque appareil les fait marcher de son côté, ils ne sont donc pas exactement au même endroit partout. Leur vie est décidée par l'hôte : celui qui frappe envoie `npc_hit` avec l'endroit où il voit sa victime, l'hôte vérifie et envoie `npc` à tous, qui la remettent là.

Un joueur héberge, les autres se connectent (sans limite de nombre), en réseau local (ENet) ou par internet (`RelayPeer`). Une partie seul suit exactement le même code : le joueur est son propre hôte.

- L'hôte décide de tout ce qui compte : Père Noël, ramassages, serrures, captures, changement de phase.
- `Net.request("take", …)` : un joueur demande ; l'hôte valide dans `on_request`.
- `Net.event("taken", …)` : l'hôte annonce ; tout le monde l'applique dans `on_event`.
- `Net.tell("knock", …)` : effet sans enjeu, envoyé directement aux autres.
- `Net.share("hit", …)` : entre joueurs, dans toutes les phases (coups, corps traînés) ; reçu dans `main._on_shared`, qui vérifie la distance.
- `Net.effect("tp", …)` : effet d'une commande d'admin, décidé par l'hôte ; reçu dans `main._on_effect`.
- `Net.ready_for("chalet")` : la phase change quand tous les joueurs sont prêts.
- `Net.parcels.send(…)` : un gros envoi à un seul joueur, que l'hôte doit d'abord lui annoncer. Le relais renvoie un joueur dont un message dépasse 32 Ko : tout ce qui est gros passe par là.
- Chaque joueur envoie sa position 20 fois par seconde ; `Avatar` l'affiche. Le message contient aussi son mode, son allure, ce qu'il a en mains et des drapeaux : cape, armure, glissade.

### Gravity gun et sniper

Celui qui tient une prise envoie la destination (`share("hold")`), douze fois par seconde ; chacun y amène son exemplaire, puis `share("release")` donne l'élan. Un joueur, ou un véhicule conduit, se déplace chez celui qui le dirige. Sans nouvelles pendant 0,9 s, la prise est lâchée. Pour rendre autre chose saisissable dans une phase : `Level.grabbable()`, `tow()` et `toss()`.

Le tireur cherche ce qu'il touche (`GravityGun.seek`) et l'annonce par `share("shot")`. La victime perd sa vie chez elle ; l'hôte s'occupe des passants, des véhicules et du Père Noël. Tous vérifient la distance, l'arme en main, le rechargement et les murs.

### Vanish

L'interrupteur envoie `_vanish` à l'hôte, qui vérifie que le joueur est admin puis l'annonce à tous. `Net.is_vanished(peer)` sert partout où un joueur est montré, touché ou nommé : `Net.seen()` donne ceux que je peux connaître, `Net.crew()` ceux qui comptent pour changer de phase. **Un message ou un effet qui nomme un joueur doit passer par là.** Le relais retient aussi qui est caché, pour les amis et les listes de parties.

### Lucioles et bocal

Les essaims sont au même endroit chez tous (graine de la phase). Le joueur demande `request("catch")` ; l'hôte répond par `event("caught")`, qui change son bocal et éteint l'essaim. Au changement de phase, l'hôte annonce avec `event("kept")` tout ce que chacun porte ; l'inventaire local, lui, n'est jamais vidé.

### Hôte, arrivées et départs

`Net.host_id` est le numéro de l'hôte ; ce n'est pas toujours 1. Les RPC d'autorité sont donc déclarés `any_peer` et vérifient `_from_host()`. Chacun garde son numéro toute la partie.

- **Arrivée en cours** : l'hôte répond au bonjour par `_welcome` (phase, graine, `Level.snapshot()`). Le nouveau charge la même phase, puis `Level.restore()`. Une phase qui a un état propre doit étendre ces deux fonctions.
- **Départ de l'hôte** : le plus ancien joueur le remplace, puis `Level.take_over()` lui confie ce que l'hôte simule, comme le Père Noël. Par internet, le relais le désigne. En Wi-Fi, l'hôte envoie d'avance la liste des successeurs et leurs adresses (`_heirs`) : le premier rouvre un serveur, les autres s'y connectent.
- En Wi-Fi, un hôte coupé net (batterie, réseau) est remplacé au bout d'une dizaine de secondes ; s'il quitte normalement, tout de suite.

### Relais internet

Une box ou un réseau mobile bloque les connexions entrantes, et un navigateur ne sait pas en recevoir. Tous les joueurs se connectent donc au relais (`relay/worker.js`), qui fait suivre leurs messages sans les lire. Un salon = un code à 6 chiffres = un Durable Object.

- Connexion : `wss://relais/room/123456?host=1&v=version&heir=1` (`host=0` pour rejoindre ; `heir=1` : ce jeu sait changer d'hôte).
- Le relais envoie du texte JSON : `hi` (ton numéro, les présents et l'hôte), `join`, `host` (nouvel hôte, envoyé avant le départ de l'ancien), `leave`. En cas de refus, il ferme avec le code 4000 et le motif.
- Données, en binaire : destinataire sur 4 octets (0 = tous, -n = tous sauf n), mode et canal sur 1 octet, contenu. Le relais remplace le destinataire par l'expéditeur.
- `ping` toutes les 5 s ; un joueur muet 20 s est retiré. `phase:…`, envoyé par l'hôte, sert à la liste des admins. `lock` ne sert plus qu'aux versions 0.6 et avant.

L'adresse du relais est dans `project.godot` (`hors_piste/relais`). Pour essayer en local : `godot --headless --path . --script res://tests/relay.gd`, puis lancer le jeu avec `-- --relay=ws://127.0.0.1:8787`.

Installer le relais : dans Cloudflare (compte gratuit), créer un Worker relié à ce dépôt, avec `relay` comme dossier racine (« Root directory ») et `npx wrangler deploy` comme commande. Chaque push sur `main` le met à jour.

### Comptes et pseudos

`relay/accounts.js` : un seul Durable Object pour tout le jeu, donc un pseudo de compte n'a qu'un propriétaire, en solo comme à plusieurs et quelle que soit la version. Celui d'un invité n'est pas réservé. Majuscules et accents ne comptent pas.

- Un message JSON `{op, …}` par WebSocket sur `/account` : `guest`, `register`, `login`, `check`, `logout`, `ticket`, `redeem`, `op`, `deop`, `ops`, `friends`, `friend`, `unfriend`, `invite`, `rooms`, `public`, `players`, `rename`, `password`, et pour les admins `pseudo`, `freeze`, `reset`.
- `public` : parties que leur hôte a ouvertes à tous (`open=1` à la création du salon), sauf si la liste blanche est active.
- `rooms` et `players` : parties en cours et joueurs, refusé à qui n'est pas admin. Le bouton caché du menu n'est qu'un confort : c'est le serveur qui vérifie.
- `ranking` : le rang de tous les joueurs, de 0 (HT1) à 9 (LT5). Seuls les admins reçoivent le numéro de chacun, qu'il faut pour `tier`, l'opération qui change un rang. Le relais joint rang et droits à `hi`, `join` et `rights` ; en Wi-Fi, l'hôte les demande au serveur puis les annonce (`Net._rank`).
- Amis : une demande (`friend`) acceptée par la même opération en sens inverse. `friends`, envoyé toutes les 20 s, sert aussi de signe de présence. Le salon d'un joueur n'est donné qu'à ses amis, et seulement tant qu'il est ouvert.
- Mots de passe dérivés (PBKDF2) et jetons hachés : rien en clair. Après des essais ratés, la réponse tarde de plus en plus, sans jamais bloquer le joueur ; l'adresse est hachée et effacée après une heure.
- Pour entrer dans un salon, le jeu demande un billet à usage unique (60 s). Le relais l'échange contre le pseudo et les droits : un joueur ne peut pas mentir dessus. En Wi-Fi local, c'est l'hôte qui vérifie le billet.
- Sans serveur, on joue sans pseudo.

### Admins

`ADMINS`, dans `accounts.js`, liste les pseudos d'admin. Il n'y a pas de code secret : chacun de ces comptes appartient au premier qui le crée, puis seul son mot de passe l'ouvre. Il faut donc les créer dès la mise en ligne du serveur.

`/invsee` et `/screamer` atteignent aussi un joueur d'une autre partie (`Commands.FAR`). L'admin envoie `call` aux comptes, qui vérifient ses droits, tirent un numéro de ligne et préviennent le joueur : par sa partie s'il en a une, sinon à sa prochaine demande `friends`. Les deux jeux se retrouvent sur `/line/<numéro>`, où tout ce que dit l'un va à l'autre (`Direct`). Pour `/invsee`, chacun ne touche qu'à son propre inventaire : l'admin demande, le jeu de l'autre s'exécute, et l'hôte de sa partie, prévenu par `grant`, l'accepte.

Onglet caché : le navigateur n'y dessine plus. `web/chargement.html` fait alors avancer le jeu par un « worker ». Si la connexion tombe quand même, `Net` continue seul et se reconnecte. Le relais attend 20 s un hôte muet, 5 min un autre joueur, 30 min quelqu'un de seul.

Toute commande passe par `Net._command`, qui refuse les non-admins : une nouvelle commande ajoutée à la liste de `commands.gd` est protégée d'office.

Exception : `/op`, `/deop` et `/op list` partent directement de celui qui les tape vers le serveur, avec son propre jeton, que l'hôte ne doit pas voir. C'est le serveur qui vérifie ses droits. Seul un compte peut devenir admin, car un pseudo d'invité peut changer de propriétaire. Après un changement, le jeu envoie `rights` : le salon relit les droits de ses joueurs et les annonce à tous. La table `ops` garde les anciens admins.

Le chat de proximité (`Net.near_chat`) n'est envoyé qu'aux joueurs à moins de `Net.NEAR` mètres : les autres ne reçoivent rien. Chaque phase dit où est un joueur avec `Level.spot()`.

La voix (`scripts/core/voice.gd`) suit la même règle, jusqu'à `Voice.REACH` mètres et huit auditeurs. Paquets de 60 ms à 16 kHz, compressés en ADPCM, envoyés directement aux joueurs proches sur un canal sans garantie ; rien n'est enregistré. Le micro ne s'ouvre qu'à la première prise de parole. Dans un navigateur, la page s'occupe du micro, de la compression et de l'écoute (`PAGE`) : les deux versions de la compression doivent rester identiques.

En jeu, `Main._hold_mouse` reprend la souris sans clic. Un navigateur la refuse juste après Échap, puis tant qu'aucune touche n'est pressée : on redemande quatre fois par seconde, et `Game.mouse_free` laisse la souris tourner la vue en attendant. Tester `Game.aiming()`, pas `Input.mouse_mode`.

Les modes de détails sont dans `scripts/core/quality.gd`. Un nœud décoratif passe par `Quality.extra()` pour disparaître en Minimum ; `Game.low_quality` allège ce qui se construit au chargement. Ultra écrit `user://rendu.cfg`, que Godot lit au lancement (`project_settings_override`) pour passer à Forward+. `--details=0`, `1` ou `2` force un mode, sans l'enregistrer.

En survie, l'hôte vérifie avec `Level.armed()` qu'un joueur porte bien l'objet dont il se sert.

Le mode créatif est décidé par l'hôte (`Net.creative`) et s'arrête quand on quitte la partie.

L'hôte fait autorité sur sa partie : un hôte qui modifie son jeu peut tricher dans son propre salon, mais ni prendre un pseudo, ni devenir admin chez les autres.

Limite : la foule de la station est simulée par chaque joueur.

### Porte du salon

Liste blanche, exclusions et invitations sont gardées par le salon, dans `worker.js` : elles survivent au départ de l'hôte. Le relais vérifie que la demande vient de l'hôte ou d'un admin. En Wi-Fi, c'est l'hôte qui tient la liste. Les pseudos d'invité n'étant pas uniques, un invité est suivi par un identifiant interne.

`/reset` ne rend jamais un compte ouvert à tous : il remplace le mot de passe par un code provisoire, montré au seul admin, et ferme les sessions. Il est refusé sur un compte d'admin.

## Véhicules

L'hôte décide qui pose, monte et descend (`park`, `ride`, `leave`). Il compte aussi les coups (`strike`) et les obus (`fire`) : à zéro, `Vehicles.harm` retire le véhicule et pose son objet. Le conducteur calcule le mouvement et joint la position du véhicule à la sienne, dans le même message ; les autres le suivent et asseyent les passagers dessus. Un véhicule sans conducteur retombe chez chacun de la même façon. Pour en ajouter un : une entrée dans `Vehicle.KINDS`, son modèle dans `build`, son nom dans `Game.ITEMS` et `Game.VEHICLES`, son dessin dans `hotbar.gd`.

Sur téléphone, `Game.steer()` lit la gravité (capteur du système, ou `devicemotion` dans un navigateur) ; sans capteur, le joystick tourne. L'iPhone demande une permission, au premier appui après être monté.

## Polices

`fonts.gd` cherche `assets/fonts/LEMONMILK-Bold.otf` (titres et boutons) et `assets/fonts/RUVA.ttf` (textes). Si l'une manque, l'autre la remplace, puis la police de Godot. LEMON MILK : © 2020 MARSNEV, tous droits réservés ; ajoutée par le propriétaire du projet, qui déclare avoir le droit de la diffuser.

## Prison

L'hôte tient l'appel (`roll`) et lance l'alerte (`alarm`) si `missing()` trouve quelqu'un hors de la cellule sans mannequin complet, ou si le trou des toilettes est découvert (`covered`). L'événement `round` fait partir trois gardiens ; chacun les fait marcher de son côté, à la même heure (`_go_round`), et l'hôte juge quand ils sont dans la cellule (`_judge`). Chaque joueur signale lui-même la caméra qui le filme (`filmed`), l'hôte décide. Les conduits sont le niveau 0 du plan : on y entre et on en sort par des grilles, et le gardien ne peut que marcher au-dessus. `_deal` retire les objets au sort jusqu'à ce que `_rounds` prouve que tout peut s'obtenir ; la suite `prison` le vérifie en jouant.

## Ailes et sauts visés

Hors de la descente, une aile ouverte est un véhicule (`Vehicle.WING`) à une place, qui n'existe que sous quelqu'un : elle profite du réseau et de la caméra des véhicules. `Level.flyable` permet de l'ouvrir ; avec `Level.lent`, le Père Noël en prête une à qui n'en a pas, sans rien mettre dans son inventaire. `Landings` montre où l'on tomberait et guide la chute vers les cibles que la phase déclare avec `add`. Dans la tournée, `Level.belted` empêche de quitter son siège autrement qu'en s'accroupissant deux fois.

## Musiques et bruitages

`assets/musique` et `assets/sons` ont été fournis par le propriétaire du projet, qui déclare avoir le droit de les diffuser. Chaque phase choisit sa musique avec `Level.tune()` ; la prison n'en a pas. La version web ne les embarque pas, et ne les fait pas décoder par Godot, qui gèlerait le jeu : le navigateur les joue depuis `musique/`, à côté de la page.

## Nuages

`tools/clouds.gd` empile des boules pour former six cumulus et n'en garde que la surface, enregistrée dans `assets/clouds` avec la liste des boules. `Cumulus` les peint par aplats : trois tons, et la couleur de l'heure seulement du côté du soleil. Ils sont dessinés après l'encrage, donc sans trait noir. `Cumulus.inside` mesure à quelle profondeur l'œil est dans une boule : `CloudMist` remplit alors l'écran de brume. Pas de calcul volumique à chaque pixel, donc utilisable sur téléphone.

`Backdrop` peint au loin des couches de nuages plats, hors d'atteinte.

`Hours` fait avancer le jour pendant la descente à ski, jour et nuit, un tour en douze minutes (`PACE`). Ses couleurs sont dans `KEYS`. L'heure voyage dans `Resort.snapshot()` : celui qui arrive a la même que les autres. Une matière accordée par `Daylight.fit` est raccordée d'elle-même.

## Neige

Le sol enneigé garde la matière commune, `LowPoly.LIT`, avec `snow` à 1 : relief (congères, rides, grain) tiré d'une seule texture, ombres bleues et douces, cristaux qui brillent selon l'angle. Les normales du terrain sont lissées ; sa forme et ses collisions ne changent pas.

## Rayons de soleil

`sun_shafts.gd` projette les boules des nuages sur une petite carte, vues du soleil. Un seul rectangle plein écran avance ensuite dans la brume, pixel par pixel, et additionne la lumière qui passe entre elles, plus vive face au soleil. La même carte donne l'ombre des nuages au sol. Le nombre de pas est écrit en dur dans le shader : avec une valeur variable, les navigateurs sous Windows se figent plusieurs secondes à la compilation.

## Matières et navigateurs

À la première visite, un navigateur sous Windows se fige environ trois secondes pour chaque shader que le moteur éclaire : il doit le traduire et le compiler. Tout le décor partage donc le même, `LowPoly.LIT` (le personnage en a un second, `LowPoly.suit`, pour sa teinture et sa peinture, compilé une fois au menu), réglé par ses paramètres : arbres et herbes que le vent penche. Les petites choses qui ont leur propre shader (ailes, flocons et éclats, verre du bocal) sont `unshaded` et calculent leur lumière avec `Daylight`, ce qui ne coûte presque rien ; le sniper et la silhouette de la cape font de même, mais seulement dans un navigateur (`Daylight.frugal`). La suite de tests `matter` échoue si une deuxième matière éclairée apparaît.

Pour voir ces matières allégées sur un PC : `godot --path . --rendering-method gl_compatibility res://tests/tests.tscn -- --web --shots=<dossier>`.

## Style de bande dessinée

- **Lumière et crayon** : la fonction `light()` de `LowPoly.LIT` fait tomber la lumière par paliers et remplit les ombres de traits.
- **Encre** : `Ink`, posé par `Level.sky()`, compare la distance de chaque pixel à celle de ses voisins et trace le contour. Ce qui est transparent ou n'écrit pas sa distance (`depth_draw_never`) n'est pas cerné : c'est voulu pour les flocons.
- **Textes** : dessinés à la main, ils passent par `Fonts.write` ; une étiquette par `Fonts.glow` ; un texte du décor par `Fonts.raise`, puis `Fonts.rewrite` pour le changer.

## Coups

`Punch` contient toutes les règles (portée, charge, critique, recul). Celui qui tape annonce ses dégâts ; celui qui les reçoit les ramène au maximum possible, et l'hôte limite en plus les coups trop rapprochés sur les passants et les véhicules.

## iPhone

Une application iPhone native demande un Mac et un compte Apple Developer payant. Le jeu est donc publié en version web (moteur « Compatibility », sans threads), installable sur l'écran d'accueil. Un navigateur ne permet que le jeu par internet, pas le Wi-Fi local.

## Intégration continue

`.github/workflows/tests.yml`, sur chaque pull request et chaque push sur `main` :

1. **tests** : toutes les suites en parallèle, dont des parties à deux et trois processus, en local et par le vrai relais ;
2. **build** : APK (arm64 et universel) et versions Windows et web, signature vérifiée ;
3. **smoke** : les versions Windows et web démarrent et chargent chaque phase ;
4. **pages** : sur `main`, la version web est mise en ligne.

L'APK est construit et vérifié, mais pas lancé sur un téléphone : cela reste à faire à la main.

## Publier une version

1. Augmenter `config/version` dans `project.godot` (un simple numéro depuis la 21 : 21, 22, 23…), puis `version/name` et `version/code` des deux préréglages Android dans `export_presets.cfg`. Refaire `assets/chargement.png`, qui montre le numéro : `godot --path . --resolution 1280x720 res://tests/tests.tscn -- --shots=<dossier> --only=chargement`.
2. Fusionner dans `main`, puis pousser un tag :

       git tag v21
       git push origin v21

La release est créée seulement si ces étapes réussissent. Le secret `ANDROID_KEYSTORE_BASE64` contient la clé de signature : la changer obligerait les joueurs à désinstaller le jeu.

## Travail en équipe

- Une branche par fonctionnalité, puis une pull request relue vers `main`.
- Un bug corrigé s'accompagne d'un test qui échouait avant la correction.
- Modèles et images binaires passent par Git LFS. `assets/noel.glb`, `assets/noel_*.jpg` et `assets/ball.glb` viennent de deux fichiers Blender fournis par le propriétaire du projet, préparés par `tools/modeles.py` : la Ball y change de couleurs, pour ne pas reprendre le dessin d'un autre jeu. `assets/sniper.glb` est fabriqué par `tools/sniper.py`, à lancer dans Blender : changer le script plutôt que le fichier.
- `assets/pere_noel.glb`, `traineau` (dont `hotte.jpg`), `renne`, `pod.glb`, `jetski`, `kit_neige`, `skis`, `voiture_police`, `porsche_vieille` et ses pièces (`batterie`, `bidon_essence`, `bougie`, `cle_molette`, `cle_voiture`), les sept habitants (`femme`, `fille`, `garcon`, `homme`, `papi`, `policier`, `policiere`) et `fleur.png` : même origine, même outil. La manette du POD y perd ses marques et ses symboles. `assets/aventure_hors_piste.jpg` est une image du jeu, faite avec `chargement.png`.
- N'ajouter que des ressources créées pour le projet ou sous licence compatible, en notant leur source.
- `assets/joueur*`, `assets/lotus*` et les cinq voitures (`ferrari_458`, `ferrari_f40`, `huracan`, `porsche_911`, `porsche_ancienne`) viennent aussi de fichiers Blender fournis par le propriétaire du projet, préparés par `tools/modeles.py`. Il a créé le modèle du joueur avec Meshy, qui lui en a accordé les droits ; la laine du skin normal y est blanche. Les noms et emblèmes des voitures sont des marques de leurs constructeurs.
