extends RefCounted
## Contrats du tableau de la Taverne : trois quêtes personnelles, locales et
## tournantes. Génération et calcul de progression. Les contrats sont stockés
## dans GameData.data.contracts.

const Maps := preload("res://scripts/maps.gd")
const Spawner := preload("res://scripts/enemy_spawner.gd")

## Noms français au pluriel des types d'ennemis (enemy_spawner.KINDS).
const KIND_NAMES := {
	"minion": "squelettes",
	"rogue": "voleurs squelettes",
	"warrior": "guerriers squelettes",
	"drowned": "noyés",
	"mage": "mages squelettes",
	"charger": "chargeurs",
	"brute": "brutes",
	"exploder": "exploseurs",
	"blinker": "clignotants",
	"ghoul": "goules",
	"gravedigger": "fossoyeurs",
	"plague_bat": "chauves-souris pestiférées",
	"leech": "sangsues",
	"bone_crab": "crabes d'os",
	"cursed_knight": "chevaliers maudits",
	"hellhound": "molosses infernaux",
	"fire_imp": "diablotins",
	"tentacle_horror": "horreurs à tentacules",
	"floating_eye": "yeux flottants",
	"void_spider": "araignées du vide",
	"scarab": "scarabées",
	"mummy": "momies",
	"bone_scorpion": "scorpions d'os",
	"frost_wolf": "loups de givre",
	"ice_golem": "golems de glace",
	"frost_wraith": "spectres du givre",
}

## Génère un contrat. `exclude_kinds` : types déjà présents sur les deux autres
## contrats, pour garantir trois types différents.
static func generate(exclude_kinds: Array) -> Dictionary:
	var kinds := ["kills_of", "boss_with", "zone_no_item", "diamonds", "survive_with", "combo", "run_kills"]
	kinds = kinds.filter(func(k): return not exclude_kinds.has(k))
	if kinds.is_empty():
		kinds = ["kills_of", "boss_with", "zone_no_item", "diamonds", "survive_with", "combo", "run_kills"]
	var kind: String = kinds.pick_random()
	var c: Dictionary = {"uid": _uid(), "kind": kind, "progress": 0}
	match kind:
		"kills_of":
			var enemy_types: Array = []
			for map_def in Maps.MAPS:
				for r in map_def["roster"]:
					if not enemy_types.has(r[0]):
						enemy_types.append(r[0])
			var enemy: String = enemy_types.pick_random()
			var hp_mult: float = float(Spawner.KINDS.get(enemy, {}).get("hp", 1.0))
			var target: int = 30 if hp_mult >= 4.0 else 120
			c["enemy"] = enemy
			c["target"] = target
			c["reward"] = 60
			c["name"] = "Abattre %d %s" % [target, KIND_NAMES.get(enemy, enemy)]
		"boss_with":
			var boss_names: Array = []
			for map_def in Maps.MAPS:
				boss_names.append(map_def["boss"]["name"])
			var boss: String = boss_names.pick_random()
			var class_data: Dictionary = GameData.CLASSES.pick_random()
			var class_id: String = class_data["id"]
			var cls_name: String = class_data["name"]
			c["boss"] = boss
			c["class"] = class_id
			c["target"] = 1
			c["reward"] = 120
			c["name"] = "Vaincre %s avec %s" % [boss, cls_name]
		"zone_no_item":
			c["target"] = 3
			c["reward"] = 100
			c["name"] = "Atteindre la zone 3 sans utiliser ton objet"
		"diamonds":
			c["target"] = 2
			c["reward"] = 90
			c["name"] = "Prendre 2 bénédictions de diamant dans une même partie"
		"survive_with":
			var class_data: Dictionary = GameData.CLASSES.pick_random()
			var class_id: String = class_data["id"]
			var cls_name: String = class_data["name"]
			c["class"] = class_id
			c["target"] = 480
			c["reward"] = 80
			c["name"] = "Tenir 8 minutes avec %s" % cls_name
		"combo":
			c["target"] = 80
			c["reward"] = 60
			c["name"] = "Enchaîner un combo de 80"
		"run_kills":
			c["target"] = 600
			c["reward"] = 70
			c["name"] = "Abattre 600 ennemis en une seule partie"
	return c


## Avancement d'un contrat : cumul enregistré + contribution de la partie en cours.
## `run` : voir GameData.end_run et la boucle des contrats de main.gd.
static func progress(c: Dictionary, run: Dictionary) -> int:
	var kind: String = c.get("kind", "")
	# Hors partie : seul le cumul des contrats sur plusieurs parties compte.
	if run.is_empty():
		return int(c.get("progress", 0)) if kind == "kills_of" else 0
	match kind:
		"kills_of":
			var total: int = int(c.get("progress", 0))
			var enemy: String = c.get("enemy", "")
			var kills_by: Dictionary = run.get("kills_by", {})
			var current: int = int(kills_by.get(enemy, 0))
			current -= int(c.get("run_offset", 0))
			return maxi(total + current, 0)
		"boss_with":
			if str(c.get("class", "")) == str(run.get("class", "")) and c.get("boss", "") in run.get("boss_names", []):
				return 1
			return 0
		"zone_no_item":
			if bool(run.get("item_used", false)):
				return 0
			var zone: int = int(run.get("zone", 1))
			return mini(zone, int(c.get("target", 3)))
		"diamonds":
			return mini(int(run.get("diamonds", 0)), int(c.get("target", 2)))
		"survive_with":
			if str(c.get("class", "")) != str(run.get("class", "")):
				return 0
			var time_sec: float = float(run.get("time", 0.0))
			return mini(int(time_sec), int(c.get("target", 480)))
		"combo":
			return mini(int(run.get("combo", 0)), int(c.get("target", 80)))
		"run_kills":
			return mini(int(run.get("kills", 0)), int(c.get("target", 600)))
	return 0


## Texte « valeur / objectif », adapté au temps pour survive_with.
static func describe_progress(c: Dictionary, value: float) -> String:
	if c.get("kind", "") == "survive_with":
		return "%s / %s" % [GameData.format_time(minf(value, float(c.get("target", 480)))), GameData.format_time(float(c.get("target", 480)))]
	return "%d / %d" % [mini(int(value), int(c.get("target", 1))), int(c.get("target", 1))]


static func _uid() -> String:
	return "contract_%d_%d" % [Time.get_ticks_msec(), randi() % 1000000]
