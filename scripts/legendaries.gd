extends RefCounted
## Objets légendaires : modifient les règles de la classe ou du jeu.
## Interface utilisée par le système d'équipement (voir section 4 du rapport).
##
## `LIST` : chaque entrée décrit un légendaire. `cls` est l'id de classe
## (vide pour universel). `slot` est l'emplacement ("weapon", "armor",
## "talisman").
##
## `apply(id, main)` : applique l'effet du légendaire au début d'une partie.
## `reset()` : remet à zéro les variables statiques utilisées.

const LIST := [
	{"id": "ember_blade", "name": "Lame de braise", "cls": "knight", "slot": "weapon",
	 "desc": "Chaque 3e coup d'épée projette une onde tranchante de 8 m."},
	{"id": "siege_crossbow", "name": "Arbalète de siège", "cls": "ranger", "slot": "weapon",
	 "desc": "Cadence −45 %, dégâts ×2,2, perforation +3."},
	{"id": "magma_heart", "name": "Cœur de magma", "cls": "pyro", "slot": "weapon",
	 "desc": "Les braises laissent une flaque brûlante (2 s)."},
	{"id": "boomerang_axe", "name": "Hache-boomerang", "cls": "warden", "slot": "weapon",
	 "desc": "Les haches reviennent vers le Gardien et touchent au retour."},
	{"id": "twin_blades", "name": "Lames jumelles", "cls": "wraith", "slot": "weapon",
	 "desc": "Les couteaux partent par paires en éventail, −20 % de dégâts."},
	{"id": "thirst_greatsword", "name": "Espadon de la soif", "cls": "revenant", "slot": "weapon",
	 "desc": "Un coup touchant 5 ennemis ou plus rend 3 % des PV max."},
	{"id": "phylactery", "name": "Phylactère", "cls": "necro", "slot": "talisman",
	 "desc": "Un ennemi tué par une âme a 25 % de chances d'en relâcher une nouvelle."},
	{"id": "hanged_boots", "name": "Bottes du pendu", "cls": "", "slot": "armor",
	 "desc": "Le dash laisse une traînée de feu."},
	{"id": "perjury_ring", "name": "Anneau du parjure", "cls": "", "slot": "talisman",
	 "desc": "Dégâts +35 %, PV max −35 %."},
	{"id": "soul_lantern", "name": "Lanterne des âmes", "cls": "", "slot": "talisman",
	 "desc": "Chaque âme d'XP ramassée rend 0,2 PV."},
]

## Applique l'effet d'un légendaire au début de la partie.
## `main` est la scène de jeu (scripts/main.gd), avec _player, _weapon, _skills.
static func apply(id: String, main: Node) -> void:
	match id:
		"ember_blade":
			main._weapon.ember_blade = true
		"siege_crossbow":
			var w: Node3D = main._weapon
			w.fire_interval *= 1.818  # cadence −45 %
			w.damage *= 2.2
			w.pierce += 3
		"magma_heart":
			main._weapon.magma_heart = true
		"boomerang_axe":
			main._weapon.boomerang = true
		"twin_blades":
			main._weapon.twin_blades = true
			main._weapon.damage *= 0.8
		"thirst_greatsword":
			main._weapon.thirst = true
		"phylactery":
			main._weapon.phylactery = true
			var sys: Node = main.get_tree().get_first_node_in_group("projectile_system")
			if sys:
				sys.on_kill = main._weapon.on_projectile_kill
		"hanged_boots":
			main._player.hanged_boots = true
		"perjury_ring":
			var p: CharacterBody3D = main._player
			p.max_health *= 0.65
			p.health = p.max_health
			main._weapon.damage *= 1.35
		"soul_lantern":
			main._player.soul_lantern = true


## Remet à zéro les variables statiques utilisées par les légendaires.
static func reset() -> void:
	pass  # les drapeaux sont posés sur les nœuds, rien de statique pour l'instant
