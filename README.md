# Ashen Horde

## Versions partagées

| Branche | Contenu |
| --- | --- |
| `main` | Fonctionnalités communes validées, avec l'interface actuelle. |
| `codex/style-ancien` | Variante qui conserve l'ancien habillage, avec les fonctionnalités communes. |
| `codex/style-cathedrale-cendres` | Variante d'interface « Cathédrale de cendres » : charbon, bronze vieilli et bordeaux. |

`Lancer le jeu.cmd` met à jour la branche courante parmi ces trois versions, puis
affiche son nom et son commit avant le lancement. Les nouvelles fonctionnalités
communes sont intégrées à `main`, puis reportées sur les deux variantes ; les
changements d'habillage restent dans la branche du style concerné.

Le **Livre du survivant** est accessible depuis l'accueil, le pupitre de la Taverne
et le menu pause. Il explique les commandes et la progression en onze chapitres.
Dans la Taverne, la caméra tourne directement à la souris et recule progressivement
quand le héros sort dans la cour ; la molette permet toujours d'ajuster le zoom.

Survivor roguelite original en 3D, fait avec **Godot 4.7**.
Tu survis à des vagues d'ennemis de plus en plus nombreuses ; ton arme tire toute seule.
Les morts-vivants lâchent des âmes (l'XP) : à chaque niveau, tu choisis une amélioration parmi 3.

Au lancement, un écran de chargement (`scenes/boot.tscn` : sanctuaire aux bougies en 3D,
conseil au hasard, barre de progression) prépare l'écran titre en arrière-plan. Le menu
d'accueil montre le héros face à la horde de squelettes, le menu à gauche et les statistiques
en bas. Depuis « Commencer », on choisit sa classe. Les 7 classes sont jouables
dès le départ (`ALL_CLASSES_UNLOCKED` dans `scripts/autoload/game_data.gd` ; à `false`,
6 classes se débloquent par des défis : survivre 3 min, atteindre le niveau 10, abattre
500 ennemis au total, survivre 8 min, combo de 60, atteindre la zone 3).
D'autres défis débloquent des équipements (voir « Équipement »). La progression est
sauvegardée dans `%APPDATA%\Godot\app_userdata\Ashen Horde\save.json`.

L'écran des classes se lit en trois parties : la liste à gauche, le personnage en 3D au
centre, et à droite la fiche de la classe survolée ou sélectionnée : description,
compétences (deux variantes par touche, à choisir d'un clic), caractéristiques
comparées aux autres classes (vie, vitesse, puissance, portée), arme, équipement à
emporter, et le défi à relever si elle est verrouillée. Le bouton « Jouer » reste en
bas de la fiche. Les choix (variantes, équipement) sont gardés dans la sauvegarde.

Le **grimoire des bénédictions** (bouton de l'écran titre, ou « Bénédictions » dans le
menu pause) récapitule toutes les améliorations : valeur selon la rareté, rang maximum,
et en partie le rang déjà obtenu ; puis les bénédictions de diamant.

Style : dark fantasy gothique original. Des héros maudits, dans un cimetière en ruines
noyé de brouillard, éclairé par la lune et des braseros. Tout le décor est généré par le code (aucune image).

## Prérequis

Godot 4.7 (version standard, pas « Mono »). Pour l'installer :

```powershell
winget install --id GodotEngine.GodotEngine --source winget --exact
```

winget installe Godot ici :
`%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\`

## Lancer le jeu

Le plus simple : **double-clique sur `Lancer le jeu.cmd`** dans le dossier du projet,
ou sur le raccourci **Ashen Horde** du Bureau (il pointe vers ce fichier). Le lanceur retrouve
Godot tout seul, même après une mise à jour.

Depuis PowerShell, dans le dossier du projet :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe" --path .
```

Pour ouvrir le projet dans l'**éditeur** Godot (et y lancer le jeu avec **F5**) :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe" --path . -e
```

## Commandes

| Action | Touches |
|---|---|
| Se déplacer | ZQSD (AZERTY) / WASD (QWERTY) ou flèches |
| Attaquer | Clic gauche (maintenir pour attaquer en continu) ; visée assistée vers l'ennemi devant la caméra |
| Annuler la visée d'une compétence | Clic droit (touche E ou R maintenue) |
| Sauter | Espace |
| Dash (invulnérable pendant le dash) | Q en QWERTY / A en AZERTY (même touche physique), ou Maj |
| Compétences de classe | E et R ; maintenir pour viser (voir ci-dessous) |
| Équipement | F |
| Tourner la caméra | Souris |
| Pause (reprendre, paramètres, retour au menu) | Échap |
| Paramètres : graphismes, attaque auto / manuelle, volumes, sensibilité de la souris, touches | bouton « Paramètres » de l'écran titre ou du menu pause |
| Choisir une amélioration | Clic sur la carte uniquement (T pour relancer) |
| Indicateur de performances (i/s, temps d'image, rendu, mémoire) : afficher / masquer | 3 (partout, gardé dans la sauvegarde) |

Toutes les touches ci-dessus (sauf Échap, 3 et R après une défaite) se changent dans
**Paramètres → Touches** : deux touches ou boutons de souris par action, une touche ne
sert qu'à une action (la reprendre l'enlève de l'autre), « Par défaut » remet tout comme
au départ. Les réglages sont gardés dans la sauvegarde (`scripts/settings_menu.gd`,
`scripts/autoload/input_setup.gd`). En partie, les paramètres s'appliquent tout de suite ;
en multijoueur le jeu ne se met pas en pause, mais le héros reste immobile et intouchable
tant que le menu pause ou les paramètres sont ouverts.
| Recommencer après une défaite | R |
| Revenir au menu après une défaite | Échap |

## Compétences

**Viser** : certaines compétences se lancent où tu veux. Maintiens E ou R : un cercle doré
apparaît au sol ; tourne la souris pour la direction, monte-la pour l'éloigner, baisse-la
pour le rapprocher, puis relâche pour lancer. Un appui bref garde le ciblage automatique
(l'ennemi le plus proche) et le clic droit annule sans perdre la recharge. Compétences
visables : Météore, Pluie de météores, Piège à loups, Pluie de carreaux, Ossuaire,
Marque mortelle (zone), Souffle ardent et Charge héroïque (direction). Portées et
tailles des cercles : `AIM` dans `scripts/skills.gd`.

Chaque classe a deux compétences actives : **E** et **R** (mêmes touches en AZERTY).
Chaque touche a **deux variantes** : on choisit la sienne sur la fiche de la classe,
avant de lancer la partie. Leurs dégâts suivent ceux de l'arme ; « Concentration »
raccourcit leur recharge de 12 % par rang, « Maîtrise » augmente leurs dégâts.

| Classe | E (variante 1 / 2) | R (variante 1 / 2) |
| --- | --- | --- |
| Chevalier | Tourbillon (8 s) : 3 tours d'épée, 2x / Charge héroïque (7 s) : fonce 10 m, 3x | Rempart (14 s) : invulnérable 3 s / Cri de guerre (16 s) : +60 % dégâts 6 s, ralentit |
| Rôdeuse | Volée (7 s) : 12 carreaux en cercle / Piège à loups (9 s) : immobilise 3 s, 3x | Œil du chasseur (16 s) : tir 2,5x plus rapide / Pluie de carreaux (14 s) : 12 salves autour |
| Pyromancienne | Météore (8 s) : 8x sur 5 m / Souffle ardent (6 s) : cône de 8 m, 4x | Anneau de feu (14 s) : 5 s de flammes / Pluie de météores (18 s) : 5 météores, 5x |
| Gardien | Fracas (8 s) : onde de 6 m, 5x / Tempête de haches (8 s) : 10 haches en cercle | Peau de fer (18 s) : 30 % des dégâts, +6 PV/s / Ancrage (15 s) : attire la horde, -50 % dégâts subis |
| Spectre | Éventail (6 s) : 16 couteaux / Marque mortelle (8 s) : 6 marques qui explosent, 6x | Voile spectral (15 s) : intouchable 3 s / Doubles spectraux (16 s) : 5 s de couteaux en cercle |
| Revenant | Fendoir (7 s) : coup à 360°, 3x / Séisme (9 s) : 3 ondes de 4 à 9 m, 2x | Rage sanguinaire (16 s) : frappe 80 % plus vite, +2 PV par victime / Serment (20 s) : invulnérable 2,5 s, +25 % PV |
| Nécromancienne | Gerbe d'âmes (7 s) : 14 âmes chercheuses / Ossuaire (8 s) : pointes d'os sous 6 ennemis, 4x | Siphon de vie (15 s) : draine 4 s autour d'elle / Froid du tombeau (16 s) : 2x et -70 % de vitesse 5 s |

Pour en ajouter une : une entrée dans `DEFS` de `scripts/skills.gd` (classe → touche →
variantes) et une fonction `_<id>()`. Test : `-- --skills` (chaque classe lance ses
quatre compétences, captures `skill_<classe>_<n>[b].png`, puis chaque équipement,
captures `equip_<objet>.png`).

## Équipement

Un emplacement d'équipement rechargeable, utilisé avec **F**, commun à toutes les
classes (choisi sur l'écran des classes). La fiole est disponible dès le départ, les
autres objets se débloquent avec des défis :

| Objet | Recharge | Effet | Défi |
| --- | --- | --- | --- |
| Fiole de sang | 40 s | rend 35 PV + 10 % des PV max | — |
| Sablier figé | 45 s | ralentit de 60 % les ennemis à moins de 20 m pendant 5 s | survivre 5 min |
| Bombe incendiaire | 25 s | explosion de 7 m, 8x les dégâts de l'arme | 1500 ennemis au total |
| Cloche des âmes | 30 s | attire toutes les gemmes d'XP | niveau 15 |
| Talisman de garde | 35 s | invulnérable 3 s, repousse les ennemis proches | jouer 10 parties |
| Étendard de guerre | 50 s | 8 s : +50 % de dégâts, compétences rechargées 2x plus vite | vaincre 3 gardiens au total |
| Chaînes du geôlier | 30 s | immobilise 3 s les ennemis à moins de 10 m, 3x les dégâts | combo de 120 |

Pour en ajouter un : une entrée dans `ITEMS` de `scripts/equipment.gd`, un défi avec
`"item"` dans `GameData.CHALLENGES`, et une fonction `_<id>()`.

## Armes des classes

| Classe | Arme | Particularité |
| --- | --- | --- |
| Chevalier des cendres | Épée | Coup en arc de 150° autour de lui (allonge 3,4 m) ; plus de magie |
| Rôdeuse des tombes | Arbalète | Carreaux très rapides |
| Pyromancienne | Braises | Magicienne : 3 braises par tir, lancées du bout de son bâton |
| Gardien de fer | Haches lancées | Elles tournoient et transpercent |
| Spectre | Couteaux de lancer | Ils traversent plusieurs ennemis |
| Revenant | Espadon | Épée à deux mains : arc de 230°, lent, gros dégâts et recul |
| Nécromancienne | Âmes | Magie : âmes lentes qui poursuivent les ennemis |

Les contacts ont une hauteur : un ennemi ne blesse le joueur que s'il est à sa
hauteur (1,2 m au-dessus de ses pieds, 1,4 m pour les guerriers, 0,75 x la taille
pour les gardiens). En sautant, on passe au-dessus de la horde sans être touché.
Test : `-- --jump-test` (affiche les PV en l'air puis au sol).

Pour l'épée, les améliorations d'arme changent de nom et d'effet : « Grand arc »
(projectile en plus) élargit l'arc de 45°, « Lame longue » (perforation) allonge la
lame de 15 %, « Allonge » (portée) agrandit la zone du coup.

Les particules ont été réduites (traînées des projectiles, étincelles, cendres, nuages
de mort, explosions) : les armes physiques n'en ont plus du tout.

## Rythme de progression

XP pour passer au niveau suivant : 30, 47, 70, 97, 130, 167, 210… (`xp_needed_for` dans
`scripts/player.gd`). Les ennemis rapportent 1 âme (3 pour les guerriers), multipliée par
la zone ; cette valeur n'augmente plus avec le temps. Repères mesurés par le test
`-- --xp-pace` (3 min accélérées, joueur immobile) : niveau 5 à 1 min, 10 à 2 min,
12 à 3 min (avant : 12, 26 et 35).

## Raretés des améliorations

À chaque niveau, chacune des 3 propositions tire une rareté :

| Rareté | Chance | Effet |
| --- | --- | --- |
| Bronze | 60 % | valeur normale (ex. Cadence +15 %) |
| Argent | 28 % | valeur x1,5 (Cadence +22,5 %) |
| Or | 12 % | valeur x2 (Cadence +30 %) |
| Diamant | 5 % par carte | amélioration inédite, une seule fois par partie |

Ces chances sont les mêmes à tous les niveaux. Pour les améliorations en nombre entier
(projectiles, perforation, dash), Bronze et Argent donnent +1 et Or +2.

25 améliorations au total : Œil du bourreau (coups critiques x2), Carapace (dégâts subis
réduits), Érudition (XP gagnée), Maîtrise (dégâts des compétences), Sangsue (PV par
ennemi abattu), Coup de bélier (recul), Destin (+1 relance), etc.

**Relance** : le bouton « Relancer les propositions » (ou **T**) remplace les 3 cartes
par 3 nouvelles. 3 relances par partie, +1 par rang de Destin.

**Améliorations de compétences** :

| Nom | Effet (Bronze) | Rang max |
| --- | --- | --- |
| Ampleur | +15 % de zone d'effet des compétences | 4 |
| Écho | 10 % de chance qu'une compétence se relance aussitôt | 3 |
| Rituel de sang | lancer une compétence rend 5 PV | 4 |
| Ferveur | après une compétence, l'arme frappe 25 % plus vite pendant 3 s | 3 |
| Flux | chaque ennemi abattu réduit les recharges de 0,1 s | 4 |

Améliorations de diamant :

| Nom | Effet |
| --- | --- |
| Couronne de flammes | 3 orbes tournent autour de toi et brûlent les ennemis (2x tes dégâts) |
| Nova d'âmes | toutes les 3 s, une onde frappe tout à moins de 7 m (4x tes dégâts) |
| Soif de sang | +50 PV max, chaque ennemi abattu rend 1 PV |
| Pas de l'ombre | +1 dash, recharge 2x plus rapide, le dash taille les ennemis traversés (5x tes dégâts) |
| Furie du damné | dégâts x1,6, cadence +40 %, +2 projectiles |
| Orage maudit | toutes les 1,5 s, un éclair frappe un ennemi proche (6x tes dégâts) |
| Cendres du phénix | une fois par partie, tu renais à 60 % de tes PV dans une explosion |
| Colosse d'os | +80 PV max, dégâts subis -25 %, ta taille augmente |
| Sablier brisé | compétences rechargées 2x plus vite, cadence +20 % |
| Tempête rituelle | chaque compétence libère aussi une onde de 6 m (5x tes dégâts) |
| Double incantation | chaque compétence se relance une seconde fois, recharges +30 % |

Réglages dans `scripts/upgrades.gd`.

**Écran de montée de niveau** (`scripts/levelup_menu.gd`) : chaque carte affiche
la rareté tirée, un emblème de famille (arme, survie, mobilité, fortune, compétence,
diamant), le rang actuel avec ses pastilles, la description, l'effet chiffré
« avant → après » sur ton personnage, et la valeur de chaque rareté.
Animations : titre et rayons de lumière à l'ouverture, cartes distribuées une à une,
carte soulevée au survol, reflet sur les cartes Argent/Or/Diamant, étincelles et halo
pulsant sur Or et Diamant, cartes retournées à la relance, carte choisie qui s'envole.

## Multijoueur (coopération en ligne)

De 2 à 6 joueurs, dans la même partie. Écran titre → **Multijoueur** :

1. Chacun choisit son **pseudo**.
2. Un joueur clique **Héberger une partie**. Le jeu essaie d'ouvrir le port tout seul
   (UPnP) et affiche les adresses à partager ; **Copier mon adresse** la met dans le
   presse-papiers.
3. Les amis collent cette adresse dans **Rejoindre** (`adresse` ou `adresse:port`).
4. Dans le salon, chacun peut **Changer de classe**, puis l'hôte **Lance la partie**.

Si l'ouverture automatique échoue (box sans UPnP, réseau d'école…), deux solutions :
- ouvrir le port **24680 en UDP** sur la box de l'hôte (redirection vers son PC) ;
- ou, plus simple, installer tous un **VPN de jeu gratuit** (Radmin VPN, ZeroTier ou
  Tailscale), rejoindre le même réseau, et utiliser l'adresse VPN de l'hôte
  (Radmin VPN : `26.x.x.x`, Tailscale : `100.x.x.x`).

Au premier « Héberger », Windows demande d'autoriser Godot dans le pare-feu : accepte
(réseaux privés **et** publics si tu joues via un VPN).

Chaque ami doit avoir le jeu, dans la même version. Le plus simple : lui envoyer
`builds/Ashen Horde.zip` (un seul `Ashen Horde.exe` + une notice, sans Godot). Pour le
refaire après une modification :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --export-release Windows "builds/Ashen Horde/Ashen Horde.exe"
Compress-Archive -Path "builds/Ashen Horde" -DestinationPath "builds/Ashen Horde.zip" -Force
```

Il faut les modèles d'export de Godot 4.7.2 (déjà installés sur ce PC). Le dossier
`builds/` n'est pas envoyé sur GitHub.

En partie :
- **l'hôte fait vivre le monde** (ennemis, gardiens, zones) ; plus il y a de joueurs,
  plus la horde est dense et coriace (+50 % de PV et +35 % d'apparitions par joueur en
  plus, gardien +60 % de PV) ;
- **butin propre à chacun** : âmes, objets, montées de niveau et bénédictions sont
  personnels. Le jeu **ne se met plus en pause** : pendant un choix de bénédiction ou le
  menu pause, ton héros est immobile et intouchable ;
- tu vois tes alliés (nom, niveau, PV au-dessus de leur tête et liste en haut à gauche),
  leurs tirs, coups d'épée, gestes et explosions ;
- **à terre** : un joueur qui tombe attend qu'un allié reste 3 s près de lui pour le
  relever (50 % des PV) ; à plusieurs autour du corps, c'est plus rapide (2 : 1,8 s,
  3 : 1,3 s…) et le joueur à terre voit le temps restant. Un allié à terre est signalé
  par une colonne de lumière ; chaque allié a une flèche à sa couleur au-dessus de la
  tête. Passer un portail relève aussi tout le monde. La partie se
  termine quand **tout le groupe** est à terre ; l'hôte peut alors relancer pour tous ;
- n'importe quel joueur qui entre dans le portail fait passer tout le groupe.

Le code : `scripts/autoload/net.gd` (connexion, salon, UPnP, messages réseau),
`scripts/net_game.gd` (synchronisation en partie), `scripts/remote_player.gd` (alliés).

## Dash

Le dash propulse de 5 m dans la direction du déplacement (ou droit devant), en 0,18 s.
On est invulnérable pendant 0,35 s et on traverse les ennemis. Une charge se recharge
en 1,2 s ; les jauges en bas à droite montrent les charges prêtes. Deux améliorations
de niveau le renforcent : **Élan** (+30 % de distance, 4 fois) et **Second souffle**
(+1 charge, 2 fois). Réglages dans le groupe « Dash » de `scripts/player.gd`.

## Sensations de jeu

- Personnage plus rapide et plus nerveux (accélération doublée, chute plus vive après un saut).
- Le champ de vision s'élargit quand on file vite (dash, bottes).
- Secousses de caméra : coups reçus, bombe, charge et apparition/mort d'un gardien.
- Voile rouge bref quand on est touché.
- Les ennemis touchés reculent, clignotent en blanc et affichent les dégâts.
- Compteur de **série** en haut à droite : ennemis abattus à moins de 2,5 s d'intervalle.

## Cartes, ennemis et gardiens

Les ennemis ont 1 PV au départ : un tir les abat. Leur vie augmente de 1 toutes les 45 s,
puis est multipliée par la zone.

Il y a **6 cartes**, visitées dans un **ordre tiré au sort** à chaque partie (en multijoueur,
l'hôte tire l'ordre et l'envoie aux invités). Chaque carte est un **biome** à part : relief, sol,
météo, lumière, décor, ennemis (et la teinte de leurs os) et gardien. Chaque zone dure 2 min ; ensuite le **gardien** s'éveille et
enchaîne les attaques de son pattern. Vaincu, il lâche beaucoup d'âmes, un cœur, deux
objets au hasard, et ouvre un **portail**. En y entrant, on passe à la carte suivante :
les âmes restées au sol sont recueillies et on récupère 30 % de ses PV.

| Carte | Ennemis | Gardien et pattern |
| --- | --- | --- |
| Cimetière des cendres | serviteurs, rôdeurs, guerriers | **Le Fossoyeur** : charge, onde au sol autour de lui, invoque des serviteurs |
| Crypte noyée | noyés, mages, rôdeurs, guerriers | **La Noyée** : garde ses distances, spirales de projectiles, disparaît et resurgit, salves visées |
| Bastion écarlate | serviteurs, chargeurs, guerriers, brutes | **Le Bourreau** : pluie de lames sous tes pieds, charge, onde au sol |
| L'Abîme | serviteurs, spectres (téléportation), exploseurs, rôdeurs | **L'Innommé** : surgit dans ton dos, éventails de lames, charge |
| Ossuaire des dunes | serviteurs, brutes, rôdeurs, exploseurs | **Le Roi-Charnier** : lignes d'os qui jaillissent du sol jusqu'à toi, charge, onde au sol |
| Col enneigé | serviteurs, mages, chargeurs, brutes, exploseurs | **La Reine-Liche** : salves de glace, pics gelés autour de toi, nova géante, spirales |

| Biome | Relief | Sol | Météo | Décor propre |
| --- | --- | --- | --- | --- |
| Cimetière des cendres | collines douces | dalles et terre, flaques | cendres | tombes, carrés clôturés, arbres morts |
| Crypte noyée | presque plat | dalles inondées, mousse luisante | lueurs turquoise | cryptes, cercueils, cristaux turquoise |
| Bastion écarlate | escarpé | basalte, coulées de lave | braises | braseros, arches, rochers noirs |
| L'Abîme | crêtes acérées | roche sombre, veines violettes | spores | cristaux flottants qui tournent |
| Ossuaire des dunes | grandes dunes | sable ridé | poussière soufflée | os de créatures géantes |
| Col enneigé | hautes collines | neige, flaques gelées | neige | pins et rochers enneigés, cristaux de glace |

Le relief vient d'une seule fonction de hauteur (`scripts/terrain.gd`) : le sol, ses
collisions, le décor, les apparitions, les cercles au sol et les projectiles (qui suivent
les collines) l'utilisent tous. Le point de départ reste plat et des montagnes ferment
l'horizon. Le joueur touche le sol par la physique ; les ennemis s'y posent par le calcul
de la hauteur (bien moins coûteux pour une horde de 65).

Types d'ennemis (`KINDS` dans `scripts/enemy_spawner.gd`) :

- **mage** : tire un projectile lumineux de loin et recule si on l'approche ;
- **chargeur** : se fige un instant, puis fonce en ligne droite ;
- **exploseur** : s'arrête près de toi et un cercle s'affiche au sol : sors-en avant l'explosion ;
- **spectre** : disparaît dans un nuage et réapparaît à côté de toi ;
- **brute** : plus grosse, plus résistante, presque insensible au recul ;
- **noyé**, **rôdeur**, **guerrier**, **serviteur** : corps à corps.

Les dangers (projectiles et cercles au sol, `scripts/hazards.gd`) sont légers : pas de
lumière ni de physique, 45 projectiles au plus en même temps.

La difficulté dépend du rang de la zone, quelle que soit la carte :

| Zone | Vie | Vitesse | Rythme | XP | Dégâts |
| --- | --- | --- | --- | --- | --- |
| 1 | x1 | x1 | x1 | x1 | x1 |
| 2 | x1,8 | x1,1 | x1,2 | x1,6 | x1,2 |
| 3 | x3 | x1,2 | x1,4 | x2,4 | x1,45 |
| 4 | x4,5 | x1,3 | x1,6 | x3,5 | x1,7 |
| 5 | x6,5 | x1,38 | x1,8 | x4,8 | x2 |
| 6 | x9 | x1,45 | x2 | x6,5 | x2,3 |

Après la zone 6, le cycle des cartes recommence en plus dur (vie x2, XP x1,5 par cycle).

## Objets à ramasser

Les ennemis en lâchent parfois (3 %), les gardiens toujours. On les ramasse en passant
dessus ; ils disparaissent au bout de 30 s (ils clignotent avant).

| Objet | Effet |
| --- | --- |
| Cœur | +30 PV |
| Aimant | attire toutes les âmes encore au sol |
| Bombe | 20 dégâts (multipliés par la difficulté de la zone) aux ennemis à moins de 8 m |
| Bottes | vitesse +50 % pendant 8 s |
| Arc | cadence de tir x2 pendant 8 s |

Les valeurs se règlent en haut de `scripts/main.gd`, `scripts/pickup.gd` et `scripts/zone_manager.gd`.

## Structure

```
project.godot          configuration du projet (scène principale, couches physiques…)
scenes/
  title.tscn           écran titre : menu, choix de classe, défis (scène de démarrage)
  main.tscn            partie : arène, joueur, caméra, générateur d'ennemis, HUD
  arena.tscn           décor partagé : ciel, brouillard, lune, sol, ruines, vignette
  player.tscn          personnage (CharacterBody3D) + son arme automatique
  enemy.tscn           ennemi de base
  projectile.tscn      projectile de l'arme
  xp_gem.tscn          âme (XP) lâchée par les ennemis
  death_puff.tscn      nuage de particules à la mort d'un ennemi
scripts/
  autoload/input_setup.gd  déclare les actions clavier (touches physiques)
  autoload/game_data.gd    classes, défis et sauvegarde de la progression
  autoload/sound.gd        effets sonores et musiques (fondus, volumes, anti-saturation)
  autoload/net.gd          multijoueur : connexion ENet, salon, UPnP, messages réseau
  net_game.gd          multijoueur en partie : ennemis de l'hôte, alliés, relève
  remote_player.gd     allié affiché (modèle, nom, PV, tirs rejoués)
  title.gd             écran titre et menus
  ui_style.gd          couleurs et éléments d'interface communs
  main.gd              relie le tout, compte le temps et les ennemis vaincus
  player.gd            déplacement relatif à la caméra, saut, points de vie
  camera_rig.gd        caméra 3e personne qui suit le joueur
  enemy.gd             poursuite du joueur, dégâts au contact, comportements (tir, charge, explosion, téléportation)
  enemy_spawner.gd     apparition en cercle, vagues qui grossissent avec le temps, types d'ennemis (KINDS)
  auto_weapon.gd       arme de la classe : épée, espadon, braises, âmes, arbalète, haches ou couteaux
  projectile.gd        projectile en ligne droite : braise ou modèle 3D (carreau, hache, couteau)
  xp_gem.gd            âme attirée vers le joueur
  zone_manager.gd      zones, réveil du gardien, portail et passage à la zone suivante
  boss.gd              gardien de carte : enchaîne les attaques de son pattern (charge, onde, spirale, salve, lames, nova…)
  maps.gd              les 6 cartes (biomes) : ambiance, relief, sol, météo, décor, ennemis, gardien ; difficulté par zone (STAGES)
  terrain.gd           relief du sol : une fonction de hauteur partagée (sol, collisions, décor, jeu)
  weather.gd           météo du biome : cendres, neige, braises, lueurs, spores, poussière (particules GPU)
  hazards.gd           dangers légers : projectiles ennemis, cercles au sol qui explosent, nuages
  portal.gd            portail laissé par un gardien vaincu
  pickup.gd            objets ramassables : cœur, aimant, bombe, bottes, arc
  explosion.gd         effet d'explosion (bombe, apparition d'un gardien)
  arena.gd             qualité graphique, sol en relief (maillage et collisions en tuiles), ambiance du biome
  ruins.gd             génère le décor : colonnes, tombes, arbres morts, braseros, herbes, gravats, murs,
                       pins, rochers, cristaux, os géants (selon le biome)
  one_shot_fx.gd       effet de particules qui se supprime après avoir joué
  skills.gd            compétences actives des classes (E et R, deux variantes chacune)
  equipment.gd         équipement rechargeable (F)
  upgrade_codex.gd     grimoire des bénédictions (liste des améliorations)
  upgrades.gd          améliorations, raretés (bronze, argent, or, diamant) et leurs effets
  orbit_weapon.gd      Couronne de flammes (orbes qui tournent autour du joueur)
  damage_number.gd     chiffres de dégâts
  hud.gd               affichage, barre d'XP, menu de niveau, écran de fin
  character_model.gd   modèle 3D animé (héros, gardiens) : chargement, animations, armes
  model_style.gd       habillage sombre des modèles importés (matériaux partagés)
shaders/
  ground.gdshader      dalles de pierre en relief, mousse et flaques réfléchissantes
  stone.gdshader       pierre des ruines, avec relief
  grass.gdshader       touffes d'herbes sèches qui ondulent au vent
  vignette.gdshader    vignette sombre et grain de film
  dark_model.gdshader  modèles ternis, assombris, crasseux, avec liseré lumineux
assets/models/kaykit/ modèles 3D KayKit (héros, squelettes, décor d'Halloween)
```

Couches physiques : 1 = monde, 2 = joueur, 3 = ennemis, 4 = projectiles.

## Test automatique

Ce test parcourt l'écran titre, lance une partie, fait avancer et sauter le joueur,
ramasse les cinq objets, réveille et tue le gardien, entre dans le portail jusqu'à la
zone 2, enregistre des captures puis quitte :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . -- --smoke-test
```

Il affiche une ligne `SMOKE moved=… jump_y=… enemies=… kills=…`. La capture est enregistrée dans
`%APPDATA%\Godot\app_userdata\Ashen Horde\smoke_test.png`.

### Test des armes

Chaque classe combat quelques squelettes ; une capture `weapon_<classe>.png` est prise
juste après un coup ou un tir :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . res://scenes/main.tscn -- --weapons
```

### Test des cartes

Charge les 6 cartes l'une après l'autre avec un exemplaire de chacun de leurs ennemis
(capture `map_<carte>.png`), puis le gardien lance chaque attaque de son pattern
(captures `boss_<carte>_<attaque>.png`, lignes `MAPS …` avec le nombre de projectiles) ;
chaque carte vérifie aussi que le joueur posé sur une colline retombe bien sur le relief :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . res://scenes/main.tscn -- --maps
```

### Test de la visée

Un leurre près du joueur, une cible au loin : l'appui bref doit toucher le leurre, la
touche maintenue la cible, et le clic droit annuler (lignes `AIM …`, capture `aim_reticle.png`) :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . res://scenes/main.tscn -- --aim
```

### Test multijoueur

Deux fenêtres sur le même PC : l'une héberge, l'autre rejoint `127.0.0.1`. Le test vérifie
les ennemis partagés, le gardien achevé par l'invité, le portail commun, la relève d'un
allié et la fin de partie (lignes `MP …`, captures `mp_host.png` et `mp_client.png`) :

```powershell
$godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe"
Start-Process $godot "--path . -- --mp-host"; Start-Process $godot "--path . -- --mp-join"
```

### Test de charge

Ennemis au plafond pendant 10 s, avec les FPS toutes les 2 s :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . res://scenes/main.tscn -- --stress
```

Options de test (après `--`, combinables) : `--map=<id>` force la première carte
(`cemetery`, `crypt`, `bastion`, `abyss`, `ossuary`, `snow`) et `--quality=<0 à 3>` force la
qualité graphique sans toucher la sauvegarde. Exemple : `-- --stress --map=snow --quality=2`.

## Pression de fin de partie

`scripts/pressure.gd` (créé par le spawner, décidé par l'hôte) empêche de rester planté :

- **Robustesse adaptative** : à partir de 3 min, si les ennemis meurent en moins de 3,5 s
  (médiane des 40 derniers), leurs PV montent (x1,2 au plus toutes les 3 s), sinon ils
  redescendent. Plafond selon le plus haut niveau : 1 + 0,4 x (niveau - 15), soit x10,6 au niveau 39.
- **Dangers** dès 4 min de partie : pluie de cendres (cercles visant aussi la position prévue),
  marais (flaques de poison qui durent 9 s) et effondrement (grand cercle centré), en % des PV max ;
  de plus en plus fréquents (14 s puis 6 s). Dès 6 min, certains ennemis explosent en mourant.
- **Siège** (dès 4 min de partie) : rester 8 s dans un rayon de 7 m fait monter le siège (vagues plus rapides, anneaux
  d'ennemis serrés, puis pluie de cendres continue). Il retombe dès qu'on bouge.
- `-- --pressure-trace` affiche l'état toutes les 5 s ; le banc `--late` l'affiche aussi.

## Performances

- Le plafond d'ennemis grandit avec la durée de la partie : 55 % de `ENEMY_CAPS` au début,
  74 % à 5 min, 130 % à 10 min (montée lente au début), puis +50 % toutes les 10 min jusqu'à 200 % (180 ennemis au plus,
  `HARD_CAP`). Base selon la qualité graphique : 50 (Basse), 70 (Moyenne),
  90 (Haute), 110 (Ultra) (`ENEMY_CAPS` dans `scripts/enemy_spawner.gd`). L'équilibrage
  a été fait pour 90 : sous ce nombre, chaque ennemi compense (vie gagnée avec le temps,
  XP et dégâts au contact plus élevés), mais ceux du début restent tués d'un coup.
  Ceux semés à plus de 42 m sont replacés autour du joueur.
  En Ultra : environ 107 FPS en moyenne dans la horde, contre 70 avec 90 ennemis.
- L'arène fait 170 m de côté (`arena_half_size` = 85 dans `scripts/ruins.gd`, 88 pour
  l'apparition des ennemis), avec ~2,5x plus de décor qu'avant. L'herbe et les gravats
  sont découpés en blocs de 24 m (les blocs hors champ ne sont pas dessinés) et les
  lumières des braseros et lanternes s'éteignent au-delà de 45 m (leurs ombres dès 28 m).
- Les ennemis ne se heurtent pas physiquement entre eux (c'était la cause du lag quand
  la horde s'entassait) : ils s'écartent de leurs voisins grâce à une grille.
- 120 âmes au sol au plus (les suivantes grossissent les âmes existantes), 30 chiffres de
  dégâts et 25 nuages de mort affichés en même temps.
- Les morceaux de chaque squelette (bras, jambes, tête…) sont fusionnés en un seul
  maillage animé, partagé par tous ceux du même type ; leurs animations sont mises à
  jour une image sur 3 (une sur 5 au loin). Environ 60 FPS avec 90 squelettes (Ultra).

## Sons et musiques

Tous les sons sont créés par synthèse par `tools/gen_audio.gd` (aucun fichier externe) :
20 effets (coups, épée, tirs, morts, âmes, montée de niveau, explosions, compétences,
rugissement du gardien…) et 3 musiques en boucle dans `assets/audio/` : **menu**
(nappe sombre et cloches), **combat** (batterie, basse, motif de cloches) et **gardien**
(tambours martelés, chœur). La musique passe en fondu au réveil et à la chute d'un
gardien, et baisse à la défaite. Volumes « Musique » et « Effets » sur l'écran titre
(curseurs de 0 à 100 %, au pour cent près, sauvegardés).

Pour régénérer après avoir modifié les partitions ou les sons :

```powershell
& $godot --headless --path . --script res://tools/gen_audio.gd
& $godot --headless --path . --import
```

(`$godot` : chemin de `Godot_v4*_console.exe`.)

**Échantillons de rechange** : `tools/gen_sfx_samples.gd` crée trois autres versions de chacun
des 20 effets (A · Lourd, B · Rétro, C · Arcane) dans `samples/` (ignoré par Godot et git),
avec une page d'écoute `samples/ecoute.html` qui les compare au son actuel. Pour installer
un choix dans le jeu : `-- --install=B` (pack entier) ou `-- --install=hit:A,gem:C`, puis
`--import`. Le volume de chaque échantillon est calé sur celui du son qu'il remplace.
`-- --variants` crée d'autres versions de l'arbalète et de la blessure (`samples/variantes.html`),
installables avec `-- --variants --install=bolt:3,hurt:5`.

```powershell
& $godot --headless --path . --script res://tools/gen_sfx_samples.gd
```

## Modèles 3D et crédits

Les modèles viennent des packs gratuits **KayKit** de Kay Lousberg
(<https://kaylousberg.com>, licence CC0, licences dans chaque dossier) :

- *Adventurers* : les cinq classes jouables (chevalier, rôdeuse, pyromancienne,
  gardien, spectre) et leurs armes ;
- *Skeletons* : les morts-vivants (serviteur, rôdeur, guerrier) et les gardiens de zone ;
- *Halloween Bits* : tombes, arbres morts, cryptes, grilles, lanternes, cercueils, os.

Ils sont habillés en « dark fantasy » par `shaders/dark_model.gdshader` : couleurs
ternies, crasse, yeux qui brillent de la couleur de la zone.

## Prochaines étapes

- Plusieurs armes et types d'ennemis
- D'autres objets ramassables
- Attaques propres à chaque gardien

## Icône

`icon.png` (fenêtre, barre des tâches) et `icon.ico` (exécutable Windows, 16 à 256 px) :
la tête d'un guerrier squelette aux yeux de braise, rendue depuis le modèle 3D. Pour la
régénérer (une fenêtre s'ouvre un instant pour le rendu) :

```powershell
& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --path . -s tools/gen_icon.gd
```

L'export Windows l'applique à `Ashen Horde.exe` (`application/icon` et
`application/modify_resources` dans `export_presets.cfg`).
