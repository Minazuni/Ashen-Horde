extends Node
## Progression sauvegardée entre les parties : classes, défis, records.
## Fichier : user://save.json (%APPDATA%\Godot\app_userdata\Ashen Horde\save.json).

const SAVE_PATH := "user://save.json"

## Le jeu est passé en plein écran ou en fenêtre (menu Paramètres, F11, Alt+Entrée).
signal window_mode_changed
## Version du format de la sauvegarde. À incrémenter quand une clé est renommée ou
## change de sens, en ajoutant l'étape correspondante dans `_migrate`.
const SAVE_VERSION := 3
## Version lisible du jeu (affichée en cas de refus réseau). À changer à chaque mise à
## jour publiée qui touche au contenu ou au réseau (voir aussi Net.NET_VERSION).
const GAME_VERSION := "0.6.0"

## Cendres : monnaie persistante gagnée après chaque partie.
const ASH_PER_KILLS := 20          # 1 Cendre par tranche de 20 ennemis abattus.
const ASH_PER_ZONE := 15           # Par zone atteinte au-delà de la première.
const ASH_PER_BOSS := 40           # Par gardien vaincu (déjà connu).
const ASH_FIRST_BOSS := 80         # À la place de 40 la première fois qu'on vainc CE gardien.
const ASH_PER_MINUTE := 6          # Par minute entière survécue.

const Equipment := preload("res://scripts/equipment.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Braises := preload("res://scripts/braises.gd")
const Gear := preload("res://scripts/gear.gd")
const Mythics := preload("res://scripts/mythics.gd")
const Mastery := preload("res://scripts/mastery.gd")
const Legendaries := preload("res://scripts/legendaries.gd")

## Classes jouables. `challenge` : id du défi qui la débloque ("" = dès le départ).
const CLASSES := [
	{
		"id": "knight", "name": "Chevalier des cendres",
		"desc": "Équilibré. Pas de magie : son épée fauche tout ce qui l'approche.",
		"max_health": 100.0, "move_speed": 9.5, "regen": 0.0, "pickup_radius": 3.0,
		"weapon": "sword", "element": "", "fire_interval": 0.55, "damage": 1.5, "projectile_count": 1, "pierce": 0, "attack_range": 3.4,
		"armor": Color(0.42, 0.42, 0.45), "cape": Color(0.32, 0.05, 0.04), "ember": Color(1.0, 0.5, 0.15),
		"model": "Knight", "hide": ["1H_Sword_Offhand", "Rectangle_Shield", "Round_Shield", "Spike_Shield", "2H_Sword"],
		"model_tint": Color(0.72, 0.72, 0.76), "metal": 0.35,
		"challenge": "",
	},
	{
		"id": "ranger", "name": "Rôdeuse des tombes",
		"desc": "Rapide et fragile. Son arbalète tire des carreaux très vite.",
		"max_health": 70.0, "move_speed": 11.5, "regen": 0.0, "pickup_radius": 4.0,
		"weapon": "crossbow", "element": "", "fire_interval": 0.34, "damage": 0.8, "projectile_count": 1, "pierce": 0, "attack_range": 20.0,
		"armor": Color(0.3, 0.27, 0.22), "cape": Color(0.12, 0.22, 0.12), "ember": Color(0.6, 1.0, 0.35),
		"model": "Rogue_Hooded", "hide": ["Knife_Offhand", "1H_Crossbow", "Knife", "Throwable"],
		"model_tint": Color(0.62, 0.7, 0.58), "metal": 0.1,
		"challenge": "survive_3",
	},
	{
		"id": "pyro", "name": "Pyromancienne",
		"desc": "Magicienne : lance trois braises à la fois, mais de près.",
		"max_health": 85.0, "move_speed": 9.5, "regen": 0.0, "pickup_radius": 3.0,
		"weapon": "orb", "element": "fire", "fire_interval": 0.75, "damage": 1.0, "projectile_count": 3, "pierce": 0, "attack_range": 13.0,
		"armor": Color(0.3, 0.18, 0.14), "cape": Color(0.55, 0.22, 0.03), "ember": Color(1.0, 0.75, 0.2),
		"model": "Mage", "hide": ["Spellbook", "Spellbook_open", "1H_Wand"],
		"model_tint": Color(0.9, 0.55, 0.45), "metal": 0.05,
		"challenge": "level_10",
	},
	{
		"id": "warden", "name": "Gardien de fer",
		"desc": "Lent mais robuste. Se soigne seul, ses haches lancées transpercent.",
		"max_health": 170.0, "move_speed": 8.0, "regen": 1.0, "pickup_radius": 3.0,
		"weapon": "axe", "element": "", "fire_interval": 0.85, "damage": 2.0, "projectile_count": 1, "pierce": 1, "attack_range": 16.0,
		"armor": Color(0.55, 0.52, 0.48), "cape": Color(0.15, 0.15, 0.2), "ember": Color(1.0, 0.85, 0.55),
		"model": "Barbarian", "hide": ["1H_Axe_Offhand", "1H_Axe", "Mug"],
		"model_tint": Color(0.7, 0.68, 0.66), "metal": 0.4,
		"challenge": "kills_500",
	},
	{
		"id": "wraith", "name": "Spectre",
		"desc": "Insaisissable. Attire les âmes de loin, ses couteaux traversent tout.",
		"max_health": 65.0, "move_speed": 11.0, "regen": 0.0, "pickup_radius": 7.0,
		"weapon": "knives", "element": "", "fire_interval": 0.5, "damage": 1.5, "projectile_count": 1, "pierce": 2, "attack_range": 22.0,
		"armor": Color(0.16, 0.17, 0.2), "cape": Color(0.2, 0.25, 0.35), "ember": Color(0.5, 0.75, 1.0),
		"model": "Rogue", "hide": ["1H_Crossbow", "2H_Crossbow", "Throwable"],
		"model_tint": Color(0.55, 0.62, 0.8), "metal": 0.0, "rim": Color(0.45, 0.7, 1.0, 0.9),
		"challenge": "survive_8",
	},
	{
		"id": "revenant", "name": "Revenant",
		"desc": "Colosse en armure noire. Son espadon balaie un arc immense, lentement mais lourdement.",
		"max_health": 140.0, "move_speed": 9.0, "regen": 0.3, "pickup_radius": 3.0,
		"weapon": "greatsword", "element": "", "fire_interval": 0.95, "damage": 3.0, "projectile_count": 1, "pierce": 0, "attack_range": 4.2,
		"armor": Color(0.2, 0.18, 0.2), "cape": Color(0.35, 0.02, 0.05), "ember": Color(1.0, 0.2, 0.25),
		"model": "Knight", "hide": ["1H_Sword", "1H_Sword_Offhand", "Rectangle_Shield", "Round_Shield", "Spike_Shield"],
		"model_tint": Color(0.5, 0.45, 0.47), "metal": 0.55, "rim": Color(1.0, 0.15, 0.2, 0.25),
		"challenge": "combo_60",
	},
	{
		"id": "necro", "name": "Nécromancienne",
		"desc": "Libère des âmes lentes qui traquent les ennemis. Fragile, mais rien ne lui échappe.",
		"max_health": 75.0, "move_speed": 9.5, "regen": 0.0, "pickup_radius": 4.5,
		"weapon": "soul", "element": "chaos", "fire_interval": 0.8, "damage": 1.4, "projectile_count": 2, "pierce": 1, "attack_range": 18.0,
		"armor": Color(0.15, 0.2, 0.17), "cape": Color(0.1, 0.3, 0.2), "ember": Color(0.5, 1.0, 0.7),
		"model": "Mage", "hide": ["Spellbook", "Spellbook_open", "1H_Wand"],
		"model_tint": Color(0.45, 0.58, 0.52), "metal": 0.05, "rim": Color(0.45, 1.0, 0.7, 0.8),
		"challenge": "zone_3",
	},
]

## `kind` : time (secondes en une partie), level (niveau en une partie),
## total_kills (ennemis abattus sur toutes les parties), zone (zone atteinte),
## combo (meilleur combo), bosses (gardiens vaincus au total), runs (parties jouées).
## Récompense : `unlocks` (une classe) ou `item` (un équipement, voir equipment.gd).
const CHALLENGES := [
	{"id": "survive_3", "name": "Tenir la nuit", "desc": "Survivre 3 minutes en une partie", "kind": "time", "target": 180, "unlocks": "ranger"},
	{"id": "level_10", "name": "Ascension", "desc": "Atteindre le niveau 10 en une partie", "kind": "level", "target": 10, "unlocks": "pyro"},
	{"id": "kills_500", "name": "Fossoyeur", "desc": "Abattre 500 ennemis au total", "kind": "total_kills", "target": 500, "unlocks": "warden"},
	{"id": "survive_8", "name": "Jusqu'à l'aube", "desc": "Survivre 8 minutes en une partie", "kind": "time", "target": 480, "unlocks": "wraith"},
	{"id": "combo_60", "name": "Carnage", "desc": "Enchaîner un combo de 60", "kind": "combo", "target": 60, "unlocks": "revenant"},
	{"id": "zone_3", "name": "Plus bas encore", "desc": "Atteindre la troisième zone", "kind": "zone", "target": 3, "unlocks": "necro"},
	{"id": "survive_5", "name": "Sursis", "desc": "Survivre 5 minutes en une partie", "kind": "time", "target": 300, "item": "hourglass"},
	{"id": "kills_1500", "name": "Charnier", "desc": "Abattre 1500 ennemis au total", "kind": "total_kills", "target": 1500, "item": "bomb"},
	{"id": "level_15", "name": "Illumination", "desc": "Atteindre le niveau 15 en une partie", "kind": "level", "target": 15, "item": "bell"},
	{"id": "runs_10", "name": "Obstiné", "desc": "Jouer 10 parties", "kind": "runs", "target": 10, "item": "talisman"},
	{"id": "bosses_3", "name": "Tueur de gardiens", "desc": "Vaincre 3 gardiens au total", "kind": "bosses", "target": 3, "item": "banner"},
	{"id": "combo_120", "name": "Moisson rouge", "desc": "Enchaîner un combo de 120", "kind": "combo", "target": 120, "item": "chains"},
]

## Reliquaire : méta-progression payée en Cendres à la Taverne.
const RELIC_AFFINITY_COST := [60, 120, 200]       # rang 1, 2, 3 d'affinité d'un augment.
const RELIC_MAX_COST := 400                       # rang maximum +1 d'un augment, un seul achat par augment.
const RELIC_DIAMOND_COST := 300                   # débloquer un diamant verrouillé.
const RELIC_REROLL_COST := [250, 600]             # relances de départ +1, +2.
const RELIC_BANISH_COST := [200, 400, 700]        # charges de Bannir 1, 2, 3.
const RELIC_RARITY_COST := [300, 600, 1000]      # penchant de rareté rangs 1 à 3.

## Diamants de départ (débloqués d'office).
const DIAMOND_START := ["d_crown", "d_nova", "d_vampire", "d_shadow", "d_fury", "d_phoenix"]
## Gardiens qui débloquent gratuitement un diamant la première fois.
const DIAMOND_BOSS := {
	"d_reaper": "Le Fossoyeur",
	"d_storm": "La Reine-Liche",
	"d_titan": "Le Roi-Charnier",
	"d_hourglass": "L'Innommé",
	"d_ritual": "Le Bourreau",
	"d_twin": "La Noyée",
}
## Noms des diamants pour l'écran de mort.
const DIAMOND_NAMES := {
	"d_crown": "Couronne de flammes",
	"d_nova": "Nova d'âmes",
	"d_vampire": "Soif de sang",
	"d_shadow": "Pas de l'ombre",
	"d_fury": "Furie du damné",
	"d_phoenix": "Cendres du phénix",
	"d_reaper": "Faux du moissonneur",
	"d_storm": "Orage maudit",
	"d_titan": "Colosse d'os",
	"d_hourglass": "Sablier brisé",
	"d_ritual": "Tempête rituelle",
	"d_twin": "Double incantation",
}

var data := {"save_version": SAVE_VERSION, "completed": [], "total_kills": 0, "best_time": 0.0, "best_level": 1, "best_zone": 1,
	"best_combo": 0, "total_bosses": 0, "runs": 0, "graphics": 3,
	"equipment": "flask", "skill_choice": {}, "music_volume": 0.7, "sfx_volume": 0.8,
	"ashes": 0, "ashes_total": 0, "bosses_seen": [], "contracts": [], "braises": [], "contract_reject_day": "",
	"gear": [], "gear_equipped": {}, "gear_next_uid": 1, "resources": {}, "mastery": {}, "skin": {}, "fullscreen": false}
var selected_class := "knight"
## Braises actives pour la partie en cours (ids de Braises.LIST).
var run_braises: Array = []
## Niveau de corruption de la partie en cours (0 à 2, mythiques portés).
var run_corruption := 0
## Gain de Cendres de la dernière partie terminée (lu par l'écran de mort).
var last_ash_gain := {}
## Palier de maîtrise franchi à la fin de la dernière partie, 0 sinon.
var last_mastery_up := 0
## Récompenses des contrats accomplis pendant la partie, pour l'écran de mort.
var run_contract_gains: Array = []


## Nouvelle partie : réinitialise les gains de contrats de la partie.
func begin_run() -> void:
	run_contract_gains.clear()
	contracts()  # trois contrats actifs, même si le tableau n'a jamais été ouvert

const Maps := preload("res://scripts/maps.gd")
## Ordre des cartes de la partie en cours (indices de Maps.MAPS), tiré au sort.
var map_order: Array = []


## Reliquaire : renvoie la progression complète avec toutes les sous-clés, en
## convertissant en int les nombres lus depuis le JSON (qui sont des float).
func relic() -> Dictionary:
	var r: Dictionary = data.get("relic", {})
	if not r is Dictionary:
		r = {}
	var defaults := {"affinity": {}, "max_bonus": [], "diamonds": [], "rerolls": 0, "banish": 0, "rarity": 0, "fusions": {}}
	for key in defaults:
		if not r.has(key):
			r[key] = defaults[key]
	r["rerolls"] = int(r["rerolls"])
	r["banish"] = int(r["banish"])
	r["rarity"] = int(r["rarity"])
	if not r["fusions"] is Dictionary:
		r["fusions"] = {}
	for id in r["fusions"].keys():
		r["fusions"][id] = int(r["fusions"][id])
	# Deux recettes connues dès le départ.
	for starter in ["f_frenzy", "f_vampire_lord"]:
		if not r["fusions"].has(starter):
			r["fusions"][starter] = 0
	if not r["affinity"] is Dictionary:
		r["affinity"] = {}
	for id in r["affinity"].keys():
		r["affinity"][id] = int(r["affinity"][id])
	if not r["max_bonus"] is Array:
		r["max_bonus"] = []
	r["max_bonus"] = r["max_bonus"].filter(func(x): return x is String)
	if not r["diamonds"] is Array:
		r["diamonds"] = []
	r["diamonds"] = r["diamonds"].filter(func(x): return x is String)
	return r


func is_diamond_unlocked(id: String) -> bool:
	if id in DIAMOND_START:
		return true
	var r := relic()
	if id in r["diamonds"]:
		return true
	var boss_name: String = DIAMOND_BOSS.get(id, "")
	if boss_name != "" and boss_name in data.get("bosses_seen", []):
		return true
	return false


## Nouvelle partie : nouvel ordre des cartes (tiré au premier besoin).
func reset_run_maps() -> void:
	map_order = []


## Nombre de mythiques portés, plafonné à 2. Les mythiques n'existent pas encore :
## brancher ici le compte plus tard.
func corruption_level() -> int:
	var count := 0
	for piece in gear_equipped(selected_class):
		if not piece.is_empty() and piece.get("rarity", "") == "mythic":
			count += 1
	return mini(count, 2)


## Ajoute ou retire une Braise de la liste choisie pour la prochaine partie.
func toggle_braise(id: String) -> void:
	var list: Array = data.get("braises", [])
	if not list is Array:
		list = []
	if id in list:
		list.erase(id)
	else:
		list.append(id)
	data["braises"] = list
	save_data()


## Prépare les Braises et la corruption pour une partie solo (appelée au lancement).
func prepare_solo_run() -> void:
	run_braises.clear()
	for id in data.get("braises", []):
		if not Braises.get_braise(id).is_empty():
			run_braises.append(id)
	run_corruption = corruption_level()


## XP de maîtrise cumulée pour une classe (Cendres gagnées avec elle).
func mastery_xp(class_id: String) -> int:
	var m: Dictionary = data.get("mastery", {})
	return int(m.get(class_id, 0))


## Palier de maîtrise atteint (0 à 5).
func mastery_tier(class_id: String) -> int:
	return Mastery.tier_for(mastery_xp(class_id))


## Ajoute de l'XP de maîtrise. Renvoie le nouveau palier si un palier est franchi,
## sinon 0. Au franchissement du palier 4, ajoute le légendaire de la classe.
func add_mastery(class_id: String, amount: int) -> int:
	var old_tier := mastery_tier(class_id)
	var current := mastery_xp(class_id)
	var m: Dictionary = data.get("mastery", {})
	m[class_id] = current + amount
	data["mastery"] = m
	var new_tier := mastery_tier(class_id)
	if new_tier > old_tier:
		# Le légendaire de la classe n'est donné qu'une fois, en passant le palier 4.
		if old_tier < 4 and new_tier >= 4:
			var leg_id: String = Mastery.LEGENDARY.get(class_id, "")
			if leg_id != "":
				var leg_entry: Dictionary = {}
				for entry in Legendaries.LIST:
					if entry.id == leg_id:
						leg_entry = entry
						break
				if not leg_entry.is_empty():
					var piece := {
						"uid": 0, "base": leg_id, "name": leg_entry.get("name", leg_id),
						"rarity": "legendary", "slot": leg_entry.get("slot", ""), "level": 1, "reforged": -1,
						"affixes": Gear.roll_legendary_affixes(str(leg_entry.get("slot", "")), 0),
						"cls": leg_entry.get("cls", ""),
					}
					add_gear(piece)
		save_data()
		return new_tier
	return 0


## Skin choisi pour une classe, {} si index -1 ou palier insuffisant.
func skin_for(class_id: String) -> Dictionary:
	var skin_data: Dictionary = data.get("skin", {})
	var skin_index := int(skin_data.get(class_id, -1))
	if skin_index < 0 or skin_index > 1 or not Mastery.SKINS.has(class_id):
		return {}
	var skins: Array = Mastery.SKINS[class_id]
	if skin_index >= skins.size():
		return {}
	var tier := mastery_tier(class_id)
	if skin_index == 0 and tier < 1:
		return {}
	if skin_index == 1 and tier < 3:
		return {}
	return skins[skin_index]


func set_skin(class_id: String, index: int) -> void:
	index = clampi(index, -1, 1)
	if index >= 0:
		var tier := mastery_tier(class_id)
		if index == 0 and tier < 1:
			return
		if index == 1 and tier < 3:
			return
	var skin_data: Dictionary = data.get("skin", {})
	skin_data[class_id] = index
	data["skin"] = skin_data
	save_data()


## Titre de la classe si palier 5 atteint, sinon "".
func class_title(class_id: String) -> String:
	if mastery_tier(class_id) >= 5:
		return Mastery.TITLES[class_id]
	return ""


## Carte de la zone `zone` (1, 2, 3…) dans l'ordre de la partie.
func run_map(zone: int) -> Dictionary:
	if map_order.size() != Maps.MAPS.size():
		map_order = range(Maps.MAPS.size())
		map_order.shuffle()
		# Tests : --map=<id> force la première carte (ex. --map=snow).
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--map="):
				for i in Maps.MAPS.size():
					if Maps.MAPS[i].id == arg.substr(6):
						map_order.erase(i)
						map_order.push_front(i)
	return Maps.MAPS[map_order[(zone - 1) % map_order.size()]]


func _ready() -> void:
	load_data()
	# Pas pendant les tests : le multijoueur y ouvre deux fenêtres côte à côte.
	if not is_test_run():
		apply_window_mode()
	# Tests : --braises=tough,mist… impose des Braises aux parties lancées directement.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--braises="):
			run_braises = Array(arg.substr(10).split(","))


## Vrai si la sauvegarde vient d'une version plus récente du jeu : on la lit, mais on
## ne l'écrit jamais, pour ne pas abîmer une progression qu'on ne sait pas relire.
var save_from_future := false
var _future_warned := false


func load_data() -> void:
	_migrate_old_save()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		return
	# Absente = sauvegarde d'avant le numéro de version.
	var from := int(parsed.get("save_version", 0))
	for key in parsed:
		data[key] = parsed[key]
	if from > SAVE_VERSION:
		save_from_future = true
		push_warning("Sauvegarde en version %d, plus récente que le jeu (%d) : lecture seule." % [from, SAVE_VERSION])
	elif from < SAVE_VERSION:
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE_PATH),
			ProjectSettings.globalize_path("user://save.v%d.bak" % from))
		_migrate(data, from)
		save_data()


## Met à niveau une sauvegarde de la version `from` à SAVE_VERSION, une étape à la fois.
## Chaque étape transforme `d` en place (renommer une clé, convertir une valeur…).
func _migrate(d: Dictionary, from: int) -> void:
	for v in range(from, SAVE_VERSION):
		match v:
			0:
				pass  # 0 -> 1 : seul le numéro de version apparaît.
			1:
				# 1 -> 2 : collection d'objets portés, équipement par classe,
				# ressources rares, prochain identifiant de pièce.
				if not d.has("gear"):
					d["gear"] = []
				if not d.has("gear_equipped"):
					d["gear_equipped"] = {}
				if not d.has("gear_next_uid"):
					d["gear_next_uid"] = 1
				if not d.has("resources"):
					d["resources"] = {}
			2:
				# 2 -> 3 : maîtrise de classe (XP par classe) et couleurs choisies.
				if not d.has("mastery"):
					d["mastery"] = {}
				if not d.has("skin"):
					d["skin"] = {}
	d.save_version = SAVE_VERSION


## Vrai pendant les tests automatiques (toute option après `--`, sauf --map= et
## --quality=) : la partie se joue normalement mais rien n'est écrit sur le disque.
static func is_test_run() -> bool:
	for arg in OS.get_cmdline_user_args():
		if not (arg.begins_with("--map=") or arg.begins_with("--quality=")):
			return true
	return false


func save_data() -> void:
	if is_test_run():
		return
	if save_from_future:
		if not _future_warned:
			_future_warned = true
			push_warning("Sauvegarde d'une version plus récente : rien n'est écrit.")
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(data, "\t"))


const GRAPHICS_LEVELS := ["Basse", "Moyenne", "Haute", "Ultra"]


func graphics_quality() -> int:
	# Tests : --quality=N force un niveau (0 Basse … 3 Ultra) sans toucher la sauvegarde.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--quality="):
			return clampi(int(arg.substr(10)), 0, 3)
	return clampi(int(data.get("graphics", 3)), 0, 3)


func set_graphics_quality(level: int) -> void:
	data.graphics = clampi(level, 0, 3)
	save_data()


func is_fullscreen() -> bool:
	return bool(data.get("fullscreen", false))


## Plein écran (sans bordure, à la taille de l'écran) ou fenêtre, gardé dans la sauvegarde.
func set_fullscreen(on: bool) -> void:
	data["fullscreen"] = on
	save_data()
	apply_window_mode()
	window_mode_changed.emit()


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen())


func apply_window_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if is_fullscreen()
		else DisplayServer.WINDOW_MODE_WINDOWED)


func get_class_data(id: String) -> Dictionary:
	for c in CLASSES:
		if c.id == id:
			return c
	return CLASSES[0]


func get_challenge(id: String) -> Dictionary:
	for ch in CHALLENGES:
		if ch.id == id:
			return ch
	return {}


func is_completed(challenge_id: String) -> bool:
	return challenge_id in data.completed


## Toutes les classes sont jouables dès le départ (les défis ne débloquent plus
## que des équipements). Repasser à false pour revenir aux classes à débloquer.
const ALL_CLASSES_UNLOCKED := true


func is_unlocked(class_id: String) -> bool:
	if ALL_CLASSES_UNLOCKED:
		return true
	var c := get_class_data(class_id)
	return c.challenge == "" or is_completed(c.challenge)


## Avancement d'un défi, en tenant compte de la partie en cours si on la donne.
## `run` : {"time", "level", "kills", "zone", "combo", "bosses"} de la partie en cours.
func challenge_progress(ch: Dictionary, run := {}) -> float:
	match ch.kind:
		"time":
			return maxf(data.best_time, run.get("time", 0.0))
		"level":
			return maxf(data.best_level, run.get("level", 1))
		"total_kills":
			return data.total_kills + run.get("kills", 0)
		"zone":
			return maxf(data.best_zone, run.get("zone", 1))
		"combo":
			return maxf(data.best_combo, run.get("combo", 0))
		"bosses":
			return data.total_bosses + run.get("bosses", 0)
		"runs":
			return data.runs
	return 0.0


## Valide les défis atteints. Renvoie ceux qui viennent d'être accomplis.
func check_challenges(run := {}) -> Array:
	var newly := []
	for ch in CHALLENGES:
		if not is_completed(ch.id) and challenge_progress(ch, run) >= ch.target:
			data.completed.append(ch.id)
			newly.append(ch)
	if not newly.is_empty():
		save_data()
	return newly


## Calcule le gain de Cendres d'une partie, sans rien modifier.
## `run` peut contenir "boss_names" (noms des gardiens vaincus) ; sinon on utilise
## run.bosses. `run.ash_mult` (multiplicateur) est appliqué au total, arrondi inférieur.
func ash_gain(run: Dictionary) -> Dictionary:
	var lines: Array = []
	var total := 0

	# Ennemis abattus : 1 Cendre par tranche de ASH_PER_KILLS.
	var kills := int(run.get("kills", 0))
	var kills_ash := int(kills / ASH_PER_KILLS)
	if kills_ash > 0:
		total += kills_ash
		lines.append(["%d abattus" % kills, kills_ash])

	# Zones au-delà de la première.
	var zone := int(run.get("zone", 1))
	var zone_ash := maxi(zone - 1, 0) * ASH_PER_ZONE
	if zone_ash > 0:
		total += zone_ash
		lines.append(["zone %d" % zone, zone_ash])

	# Gardiens vaincus. Boss_names donne le détail ; sinon run.bosses (tous déjà connus).
	var boss_ash := 0
	var boss_count := 0
	if run.has("boss_names"):
		var boss_names: Array = run["boss_names"]
		var seen_in_run := {}
		for boss_name in boss_names:
			if not boss_name is String:
				continue
			if not seen_in_run.has(boss_name) and not data.bosses_seen.has(boss_name):
				boss_ash += ASH_FIRST_BOSS
				seen_in_run[boss_name] = true
			else:
				boss_ash += ASH_PER_BOSS
		boss_count = boss_names.size()
	else:
		var bosses := int(run.get("bosses", 0))
		boss_ash = bosses * ASH_PER_BOSS
		boss_count = bosses
	if boss_ash > 0:
		total += boss_ash
		lines.append(["gardien" if boss_count <= 1 else "gardiens", boss_ash])

	# Temps survécu, par minute entière.
	var time := float(run.get("time", 0.0))
	var minutes := int(time / 60.0)
	var time_ash := minutes * ASH_PER_MINUTE
	if time_ash > 0:
		total += time_ash
		lines.append(["%d min" % minutes, time_ash])

	# Multiplicateur (prévu pour les Braises plus tard).
	var mult := float(run.get("ash_mult", 1.0))
	var final_total := int(floor(total * mult))
	return {"total": final_total, "lines": lines}


## Contrats du tableau de la Taverne : en renvoie la liste (au moins 3).
func contracts() -> Array:
	var list: Array = data.get("contracts", [])
	if not list is Array:
		list = []
		data["contracts"] = list
	var kinds: Array = []
	for c in list:
		kinds.append(c.get("kind", ""))
	var changed := false
	while list.size() < 3:
		var c := Contracts.generate(kinds)
		list.append(c)
		kinds.append(c.get("kind", ""))
		changed = true
	if changed:
		save_data()
	return list


## Vérifie les contrats actifs avec la partie en cours. Accomplit ceux dont la
## progression atteint la cible : crédite la récompense, ajoute l'entrée à
## run_contract_gains et remplace le contrat. Renvoie les contrats accomplis.
func check_contracts(run: Dictionary) -> Array:
	var completed: Array = []
	var list: Array = data.get("contracts", [])
	if list.is_empty():
		return completed
	var kinds: Array = []
	for c in list:
		kinds.append(c.get("kind", ""))
	var changed := false
	for i in range(list.size()):
		var c: Dictionary = list[i]
		var value := Contracts.progress(c, run)
		if value >= int(c.get("target", 1)):
			var reward := int(c.get("reward", 0))
			data.ashes = int(data.ashes) + reward
			data.ashes_total = int(data.ashes_total) + reward
			run_contract_gains.append([str(c.get("name", "Contrat")), reward])
			completed.append(c)
			var exclude: Array = []
			for j in range(list.size()):
				if j != i:
					exclude.append(list[j].get("kind", ""))
			var new_c := Contracts.generate(exclude)
			if new_c.get("kind", "") == "kills_of":
				new_c["run_offset"] = int(run.get("kills_by", {}).get(new_c.get("enemy", ""), 0))
			list[i] = new_c
			kinds[i] = new_c.get("kind", "")
			changed = true
	if changed:
		data["contracts"] = list
		save_data()
	return completed


## Un rejet par jour, à la Taverne.
func can_reject_contract() -> bool:
	return data.get("contract_reject_day", "") != Time.get_date_string_from_system()


## Remplace le contrat `index` par un nouveau et note la date.
func reject_contract(index: int) -> bool:
	if not can_reject_contract():
		return false
	var list: Array = data.get("contracts", [])
	if index < 0 or index >= list.size():
		return false
	var exclude: Array = []
	for i in range(list.size()):
		if i != index:
			exclude.append(list[i].get("kind", ""))
	list[index] = Contracts.generate(exclude)
	data["contract_reject_day"] = Time.get_date_string_from_system()
	save_data()
	return true


## ---------- Objets portés (collection, forge) ----------

## Collection complète.
func gear_collection() -> Array:
	var list = data.get("gear", [])
	if not list is Array:
		list = []
		data["gear"] = list
	# L'amulette a brièvement été une famille : ces pièces deviennent des anneaux.
	for piece in list:
		if piece.get("slot", "") == "amulet":
			piece["slot"] = "ring"
	# Migration douce : les mythiques existants reçoivent leurs affixes aug_boost.
	for piece in list:
		if piece.get("rarity", "") != "mythic":
			continue
		var has_boost := false
		for affix in piece.get("affixes", []):
			if affix.get("id", "") == "aug_boost":
				has_boost = true
				break
		if has_boost:
			continue
		var def: Dictionary = Mythics.get_def(str(piece.get("base", "")))
		if def.is_empty():
			continue
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var boost_affixes: Array = []
		for aug_id in def.get("augments", {}):
			var boost_greater := rng.randf() < 0.1
			var boost_value: float = 37.5 if boost_greater else snappedf(rng.randf_range(10.0, 25.0), 0.1)
			var aug_name: String = Upgrades.base_def(aug_id).get("name", str(aug_id))
			boost_affixes.append({
				"id": "aug_boost", "name": "Bonus %s" % aug_name,
				"augment": aug_id, "value": boost_value, "greater": boost_greater,
				"kind": "pct", "upgrade": "", "element": "", "pen": false,
			})
		piece["affixes"] = boost_affixes + piece.get("affixes", [])
	return list


## Retrouve une pièce par uid, {} si introuvable.
func gear_by_uid(uid: int) -> Dictionary:
	for piece in gear_collection():
		if int(piece.get("uid", 0)) == uid:
			return piece
	return {}


## Un emplacement par famille d'objet, dans l'ordre de Gear.SLOTS.
const GEAR_FAMILIES := ["weapon", "helmet", "armor", "ring", "ring", "talisman"]
const GEAR_SLOT_COUNT := 6


## Emplacements bruts d'une classe ([{"uid": n}, ...]) : l'emplacement k reçoit la
## famille GEAR_FAMILIES[k]. Les anciennes sauvegardes (ordre libre) sont rangées ici.
func _gear_slots(class_id: String) -> Array:
	var all = data.get("gear_equipped", {})
	if not all is Dictionary:
		all = {}
		data["gear_equipped"] = all
	var old: Array = all.get(class_id, [])
	var equipped := []
	for k in GEAR_SLOT_COUNT:
		equipped.append({"uid": 0})
	for e in old:
		var piece := gear_by_uid(int(e.get("uid", 0)))
		if piece.is_empty():
			continue
		# Premier emplacement libre de la famille (deux pour les anneaux).
		for k in GEAR_SLOT_COUNT:
			if GEAR_FAMILIES[k] == str(piece.get("slot", "")) and int(equipped[k].uid) == 0:
				equipped[k] = {"uid": int(piece.uid)}
				break
	all[class_id] = equipped
	return equipped


## Pièces équipées pour une classe, une par famille (vide si aucune).
func gear_equipped(class_id: String) -> Array:
	var out := []
	for e in _gear_slots(class_id):
		out.append(gear_by_uid(int(e.get("uid", 0))))
	return out


## Équipe une pièce à l'emplacement `index` (sa famille doit correspondre).
## Refuse un légendaire d'une autre classe. `uid` = 0 signifie « Aucun ».
func set_gear_equipped(class_id: String, index: int, uid: int) -> void:
	if index < 0 or index >= GEAR_SLOT_COUNT:
		return
	var piece := gear_by_uid(uid)
	if uid != 0 and piece.is_empty():
		return
	var equipped := _gear_slots(class_id)
	if not piece.is_empty():
		if str(piece.get("slot", "")) != GEAR_FAMILIES[index]:
			return
		if piece.get("rarity", "") == "legendary":
			var cls: String = piece.get("cls", "")
			if cls != "" and cls != class_id:
				return
		if piece.get("rarity", "") == "mythic":
			var mdef: Dictionary = Mythics.get_def(str(piece.get("base", "")))
			if not mdef.is_empty():
				# Classe réservée.
				var mcls: String = mdef.get("cls", "")
				if mcls != "" and mcls != class_id:
					return
				# Au plus 2 mythiques équipés.
				# (sans compter l'emplacement remplacé ni la pièce elle-même.)
				var mythic_count := 0
				for k in GEAR_SLOT_COUNT:
					var ouid := int(equipped[k].get("uid", 0))
					if k == index or ouid == uid:
						continue
					var other := gear_by_uid(ouid)
					if not other.is_empty() and other.get("rarity", "") == "mythic":
						mythic_count += 1
				if mythic_count >= 2:
					return
				# Jamais deux fois le même mythique.
				for e in equipped:
					var other := gear_by_uid(int(e.get("uid", 0)))
					if not other.is_empty() and other.get("rarity", "") == "mythic" and other.get("base", "") == piece.get("base", "") and int(e.get("uid", 0)) != uid:
						return
	# Une même pièce ne peut pas occuper deux emplacements (les deux anneaux).
	if uid != 0:
		for k in GEAR_SLOT_COUNT:
			if k != index and int(equipped[k].get("uid", 0)) == uid:
				equipped[k] = {"uid": 0}
	equipped[index] = {"uid": uid}
	save_data()


## Ajoute une pièce à la collection et renvoie un message pour le toast.
## Gère doublons communs, plafond de 60 et récupération automatique.
func add_gear(piece: Dictionary) -> String:
	piece = piece.duplicate(true)
	if piece.get("uid", 0) == 0:
		piece["uid"] = int(data.get("gear_next_uid", 1))
		data["gear_next_uid"] = int(data.get("gear_next_uid", 1)) + 1
	var list := gear_collection()
	if piece.rarity == "common":
		for i in list.size():
			var p: Dictionary = list[i]
			if p.get("base", "") == piece.get("base", "") and p.get("rarity", "") == "common":
				if int(p.get("level", 1)) < 5:
					p["level"] = int(p.get("level", 1)) + 1
					list[i] = p
					data["gear"] = list
					return "Doublon : %s monte au niveau %d" % [Gear.display_name(p), int(p["level"])]
				else:
					data.ashes = int(data.ashes) + 10
					data.ashes_total = int(data.ashes_total) + 10
					save_data()
					return "Doublon au niveau 5 : +10 Cendres"
	list.append(piece)
	data["gear"] = list
	# Plafond de 60 : on récupère la plus faible de la même famille.
	if list.size() > 60:
		var slot: String = piece.get("slot", "")
		var worst_uid := -1
		var worst_score := INF
		for p in list:
			if p.get("slot", "") == slot:
				var score := _gear_score(p)
				if score < worst_score:
					worst_score = score
					worst_uid = int(p.get("uid", 0))
		if worst_uid != -1:
			for i in range(list.size() - 1, -1, -1):
				if int(list[i].get("uid", 0)) == worst_uid:
					var salvaged: Dictionary = list[i]
					list.remove_at(i)
					data["gear"] = list
					var gain := _salvage_value(salvaged)
					data.ashes = int(data.ashes) + gain
					data.ashes_total = int(data.ashes_total) + gain
					break
	return "Nouvelle pièce : %s" % Gear.display_name(piece)


## Score interne pour déterminer la pièce la plus faible à récupérer.
func _gear_score(piece: Dictionary) -> float:
	var rarity_factor = {"common": 1.0, "rare": 2.0, "legendary": 4.0}.get(piece.get("rarity", ""), 1.0)
	return rarity_factor * float(piece.get("level", 1))


## Valeur de récupération d'une pièce (Cendres).
func _salvage_value(piece: Dictionary) -> int:
	var base_val = {"common": 10, "rare": 25, "legendary": 60}.get(piece.get("rarity", ""), 10)
	var total = base_val * int(piece.get("level", 1))
	return total


## Tremper : niveau +1 (max 5). Coût 40 × niveau.
func forge_temper(uid: int) -> bool:
	var piece := gear_by_uid(uid)
	if piece.is_empty() or int(piece.get("level", 1)) >= 5:
		return false
	var cost := 40 * int(piece.get("level", 1))
	if not spend_ashes(cost):
		return false
	piece["level"] = int(piece.get("level", 1)) + 1
	# 3 % qu'un affixe normal non retaillé devienne majeur.
	for i in piece.get("affixes", []).size():
		var affix: Dictionary = piece["affixes"][i]
		if not affix.get("greater", false) and i != int(piece.get("reforged", -1)):
			if randf() < 0.03:
				affix["greater"] = true
	return true


## Retailler : relance la valeur d'un affixe (toujours le même ensuite).
func forge_reforge(uid: int, affix_index: int) -> bool:
	var piece := gear_by_uid(uid)
	if piece.is_empty():
		return false
	var affixes: Array = piece.get("affixes", [])
	if affix_index < 0 or affix_index >= affixes.size():
		return false
	if int(piece.get("reforged", -1)) >= 0 and int(piece.get("reforged", -1)) != affix_index:
		return false
	# Le bonus d'augment d'un mythique ne se retaille pas (avant tout paiement).
	if affixes[affix_index].get("id", "") == "aug_boost":
		return false
	var resource_id: String = Gear.most_abundant_resource(data.get("resources", {}))
	if resource_id == "":
		return false
	if not spend_ashes(60):
		return false
	# Consomme une ressource.
	data["resources"][resource_id] = int(data["resources"].get(resource_id, 0)) - 1
	if int(data["resources"][resource_id]) <= 0:
		data["resources"].erase(resource_id)
	# Relance la valeur (jamais majeur).
	var affix: Dictionary = affixes[affix_index]
	var def := Gear.affix_by_id(affix.get("id", ""))
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var new_value: float = Gear.roll_affix_value(def, rng, false)
	affix["value"] = new_value
	affix["greater"] = false
	piece["reforged"] = affix_index
	piece["affixes"] = affixes
	return true


## Récupérer : détruit la pièce, rend des Cendres et parfois une ressource rare.
func forge_salvage(uid: int) -> bool:
	var piece := gear_by_uid(uid)
	if piece.is_empty():
		return false
	var gain := _salvage_value(piece)
	data.ashes = int(data.ashes) + gain
	data.ashes_total = int(data.ashes_total) + gain
	# Une ressource rare si la pièce possède un affixe majeur.
	for affix in piece.get("affixes", []):
		if affix.get("greater", false):
			data.resources["gear_scrap"] = int(data.resources.get("gear_scrap", 0)) + 1
			break
	# Retire de la collection et des équipements.
	var list := gear_collection()
	list.erase(piece)
	data["gear"] = list
	for class_id in data.get("gear_equipped", {}).keys():
		var equipped: Array = data["gear_equipped"][class_id]
		for i in equipped.size():
			if int(equipped[i].get("uid", 0)) == uid:
				equipped[i] = {"uid": 0}
	save_data()
	return true


## Forge un mythique : retire les ressources, ajoute la pièce mythique à la collection.
func craft_mythic(id: String) -> String:
	var def: Dictionary = Mythics.get_def(id)
	if def.is_empty():
		return ""
	var resources: Dictionary = data.get("resources", {})
	if not Mythics.can_craft(def, resources):
		return "Pas assez de ressources."
	for res_id in def.get("recipe", {}):
		var qty: int = int(def.get("recipe", {})[res_id])
		var current: int = int(resources.get(res_id, 0))
		current -= qty
		if current <= 0:
			resources.erase(res_id)
		else:
			resources[res_id] = current
	data["resources"] = resources
	var piece: Dictionary = Gear.make_mythic(def)
	var msg := add_gear(piece)
	save_data()
	return msg


## Enregistre une partie terminée et renvoie les défis accomplis à cette occasion.
func end_run(run: Dictionary) -> Array:
	var newly := check_challenges(run)
	# Contrats accomplis : crédite les Cendres et remplace les contrats.
	check_contracts(run)
	# Mise à jour du cumul des contrats kills_of restants.
	var contracts_list: Array = data.get("contracts", [])
	for c in contracts_list:
		if c.get("kind", "") == "kills_of":
			var enemy: String = c.get("enemy", "")
			var kills_this_run: int = int(run.get("kills_by", {}).get(enemy, 0))
			var offset: int = int(c.get("run_offset", 0))
			c["progress"] = int(c.get("progress", 0)) + maxi(kills_this_run - offset, 0)
			c["run_offset"] = 0
	data["contracts"] = contracts_list

	# Gain de Cendres de base (avant ajout des contrats pour l'affichage).
	var gain := ash_gain(run)
	var contract_rewards := 0
	for entry in run_contract_gains:
		gain.total += entry[1]
		gain.lines.append([entry[0], entry[1]])
		contract_rewards += entry[1]
	run_contract_gains.clear()

	# Ajout au solde : le gain de base seulement, car les contrats ont déjà été crédités.
	data.ashes += gain.total - contract_rewards
	data.ashes_total += gain.total - contract_rewards
	last_ash_gain = gain
	last_mastery_up = add_mastery(selected_class, int(gain.total))

	# Gardiens vaincus pour la première fois : déblocage éventuel de diamants.
	var new_diamonds: Array = []
	if run.has("boss_names"):
		for boss_name in run["boss_names"]:
			if boss_name is String and not data.bosses_seen.has(boss_name):
				# Vérifie si ce gardien débloque un diamant (avant de le marquer comme vu).
				for diamond_id in DIAMOND_BOSS:
					if DIAMOND_BOSS[diamond_id] == boss_name and not is_diamond_unlocked(diamond_id):
						new_diamonds.append(DIAMOND_NAMES.get(diamond_id, diamond_id))
				data.bosses_seen.append(boss_name)
	if not new_diamonds.is_empty():
		last_ash_gain["diamonds"] = new_diamonds

	data.runs += 1
	data.total_kills += int(run.get("kills", 0))
	data.best_time = maxf(data.best_time, run.get("time", 0.0))
	data.best_level = maxi(int(data.best_level), int(run.get("level", 1)))
	data.best_zone = maxi(int(data.best_zone), int(run.get("zone", 1)))
	data.best_combo = maxi(int(data.best_combo), int(run.get("combo", 0)))
	data.total_bosses = int(data.total_bosses) + int(run.get("bosses", 0))
	# Ressources de gardiens : 30 % (60 % première fois).
	var resource_gains: Array = []
	if run.has("boss_names"):
		for boss_name in run["boss_names"]:
			var res_id: String = Gear.BOSS_RESOURCES_BY_NAME.get(boss_name, "")
			if res_id == "":
				continue
			var first_time: bool = not data.bosses_seen.has(boss_name)
			var chance := 0.6 if first_time else 0.3
			if randf() < chance:
				data.resources[res_id] = int(data.resources.get(res_id, 0)) + 1
				resource_gains.append({"id": res_id, "name": Gear.RESOURCES.filter(func(r): return r.id == res_id)[0].name})
	if not resource_gains.is_empty():
		last_ash_gain["resources"] = resource_gains
	# Défis comptés sur les parties terminées (nombre de parties).
	newly.append_array(check_challenges())
	if last_mastery_up > 0:
		last_ash_gain["mastery_up"] = last_mastery_up
	save_data()
	return newly


## Retire des Cendres si le solde suffit. Sauvegarde et renvoie true, sinon false.
func spend_ashes(amount: int) -> bool:
	if amount <= 0:
		return true
	if int(data.get("ashes", 0)) < amount:
		return false
	data.ashes = int(data.get("ashes", 0)) - amount
	save_data()
	return true


func format_progress(ch: Dictionary, value: float) -> String:
	if ch.kind == "time":
		return "%s / %s" % [format_time(minf(value, ch.target)), format_time(ch.target)]
	return "%d / %d" % [mini(int(value), ch.target), ch.target]


static func format_time(seconds: float) -> String:
	var s := int(seconds)
	return "%02d:%02d" % [s / 60, s % 60]


## Texte de la récompense d'un défi : « Classe : … » ou « Équipement : … ».
## Vide si le défi ne rapporte plus rien (classe déjà débloquée d'office).
func reward_text(ch: Dictionary) -> String:
	if ch.has("item"):
		return "Équipement : %s" % Equipment.get_item(ch.item).name
	if ALL_CLASSES_UNLOCKED:
		return ""
	return "Classe : %s" % get_class_data(ch.unlocks).name


func is_item_unlocked(item_id: String) -> bool:
	var item := Equipment.get_item(item_id)
	return item.get("challenge", "") == "" or is_completed(item.challenge)


## Équipement choisi (retombe sur la fiole s'il n'est plus disponible).
func selected_equipment() -> String:
	var id := str(data.get("equipment", "flask"))
	return id if is_item_unlocked(id) else "flask"


func set_equipment(item_id: String) -> void:
	data.equipment = item_id
	save_data()


## Variante choisie pour chaque emplacement de compétence de la classe (0 ou 1).
func skill_choice(class_id: String) -> Array:
	var all: Dictionary = data.get("skill_choice", {})
	var c: Array = all.get(class_id, [0, 0])
	return [int(c[0]) if c.size() > 0 else 0, int(c[1]) if c.size() > 1 else 0]


func set_skill_choice(class_id: String, slot: int, variant: int) -> void:
	var c := skill_choice(class_id)
	c[slot] = variant
	if not data.has("skill_choice") or not data.skill_choice is Dictionary:
		data.skill_choice = {}
	data.skill_choice[class_id] = c
	save_data()


## Le jeu s'appelait « Essaim » : sa sauvegarde était dans app_userdata/Essaim.
## Au premier lancement sous le nouveau nom, on la recopie (l'ancienne reste en place).
func _migrate_old_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		return
	var user_dir := ProjectSettings.globalize_path("user://")
	var old := user_dir.trim_suffix("/").get_base_dir().path_join("Essaim").path_join("save.json")
	if FileAccess.file_exists(old):
		DirAccess.copy_absolute(old, ProjectSettings.globalize_path(SAVE_PATH))


# ---------- Reliquaire : achats ----------

## Renvoie le coût de l'affinité d'un augment, ou -1 si plus rien à acheter.
func affinity_cost(id: String) -> int:
	var u := Upgrades.base_def(id)
	if u.is_empty() or u.kind == "int":
		return -1
	var rank := int(relic()["affinity"].get(id, 0))
	if rank >= 3:
		return -1
	return RELIC_AFFINITY_COST[rank]


## Renvoie le coût du rang max +1 d'un augment, ou -1 si déjà acheté.
func max_cost(id: String) -> int:
	if Upgrades.base_def(id).is_empty():
		return -1
	if id in relic()["max_bonus"]:
		return -1
	return RELIC_MAX_COST


## Renvoie le coût de déblocage d'un diamant, ou -1 s'il est déjà débloqué.
func diamond_cost(id: String) -> int:
	if not Upgrades.base_def(id).is_empty():
		# Pas un diamant.
		return -1
	var diamond_exists := false
	for d in Upgrades.DIAMONDS:
		if d.id == id:
			diamond_exists = true
			break
	if not diamond_exists:
		return -1
	if is_diamond_unlocked(id):
		return -1
	return RELIC_DIAMOND_COST


func reroll_cost() -> int:
	var rank := int(relic()["rerolls"])
	if rank >= 2:
		return -1
	return RELIC_REROLL_COST[rank]


func banish_cost() -> int:
	var rank := int(relic()["banish"])
	if rank >= 3:
		return -1
	return RELIC_BANISH_COST[rank]


func rarity_cost() -> int:
	var rank := int(relic()["rarity"])
	if rank >= 3:
		return -1
	return RELIC_RARITY_COST[rank]


func buy_affinity(id: String) -> bool:
	var cost := affinity_cost(id)
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["affinity"][id] = int(r["affinity"].get(id, 0)) + 1
	data["relic"] = r
	save_data()
	return true


func buy_max(id: String) -> bool:
	var cost := max_cost(id)
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["max_bonus"].append(id)
	data["relic"] = r
	save_data()
	return true


func buy_diamond(id: String) -> bool:
	var cost := diamond_cost(id)
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["diamonds"].append(id)
	data["relic"] = r
	save_data()
	return true


func buy_reroll() -> bool:
	var cost := reroll_cost()
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["rerolls"] = int(r["rerolls"]) + 1
	data["relic"] = r
	save_data()
	return true


func buy_banish() -> bool:
	var cost := banish_cost()
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["banish"] = int(r["banish"]) + 1
	data["relic"] = r
	save_data()
	return true


func buy_rarity() -> bool:
	var cost := rarity_cost()
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["rarity"] = int(r["rarity"]) + 1
	data["relic"] = r
	save_data()
	return true


## Fusions : recette connue ou non.
func fusion_known(id: String) -> bool:
	return id in relic()["fusions"]


## Rang de renfort d'une fusion connue (0..3).
func fusion_rank(id: String) -> int:
	return int(relic()["fusions"].get(id, 0))


## Coût pour apprendre la recette d'une fusion, -1 si déjà connue ou introuvable.
func fusion_learn_cost(id: String) -> int:
	var f := Upgrades.fusion_def(id)
	if f.is_empty() or fusion_known(id):
		return -1
	return int(f.cost)


## Coût du rang de renfort suivant (rangs 1..3 : 120, 240, 400), -1 si max atteint.
func fusion_upgrade_cost(id: String) -> int:
	if not fusion_known(id):
		return -1
	var rank := fusion_rank(id)
	if rank >= 3:
		return -1
	return [120, 240, 400][rank]


func buy_fusion(id: String) -> bool:
	var cost := fusion_learn_cost(id)
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["fusions"][id] = 0
	data["relic"] = r
	save_data()
	return true


func upgrade_fusion(id: String) -> bool:
	var cost := fusion_upgrade_cost(id)
	if cost < 0:
		return false
	if not spend_ashes(cost):
		return false
	var r := relic()
	r["fusions"][id] = int(r["fusions"].get(id, 0)) + 1
	data["relic"] = r
	save_data()
	return true
