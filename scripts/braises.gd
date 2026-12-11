extends RefCounted
## Braises : difficulté choisie avant la partie, contre un bonus de Cendres.
## Chaque Braise active augmente le multiplicateur de Cendres (voir ash_mult).

const LIST := [
	{"id": "tough", "name": "Chair dure", "desc": "Ennemis +40 % PV", "bonus": 0.20},
	{"id": "hungry", "name": "Horde affamée", "desc": "Ennemis +15 % de vitesse", "bonus": 0.20},
	{"id": "enraged", "name": "Gardiens enragés", "desc": "Gardiens +50 % PV, attaques plus fréquentes", "bonus": 0.25},
	{"id": "no_respite", "name": "Sans répit", "desc": "Plus de cœur garanti à la mort du gardien", "bonus": 0.15},
	{"id": "elites", "name": "Élites", "desc": "Un ennemi sur 30 est une élite (PV x3, dégâts +30 %, âmes x3)", "bonus": 0.25},
	{"id": "mist", "name": "Brume", "desc": "Brouillard bien plus dense", "bonus": 0.10},
]

## Corruption : chaque mythique porté ajoute un niveau (plafonné à 2).
## La brume violette et les ennemis corrompus du niveau 2 viendront avec les mythiques.
const CORRUPTION := [
	{},  # niveau 0 : aucune corruption
	{"hp": 1.25, "damage": 1.10, "bonus": 0.15},
	{"hp": 1.55, "damage": 1.20, "bonus": 0.30},
]

static func get_braise(id: String) -> Dictionary:
	for b in LIST:
		if b.id == id:
			return b
	return {}

static func has(active: Array, id: String) -> bool:
	for b in active:
		if b == id:
			return true
	return false

## Multiplicateur total de Cendres : bonus des Braises + bonus de corruption.
static func ash_mult(active: Array, corruption: int) -> float:
	var total := 1.0
	for id in active:
		var b := get_braise(id)
		if not b.is_empty():
			total += b.bonus
	total += CORRUPTION[clampi(corruption, 0, 2)].get("bonus", 0.0)
	return total

static func hp_mult(active: Array, corruption: int) -> float:
	var mult := 1.0
	if has(active, "tough"):
		mult *= 1.4
	mult *= CORRUPTION[clampi(corruption, 0, 2)].get("hp", 1.0)
	return mult

static func speed_mult(active: Array) -> float:
	return 1.15 if has(active, "hungry") else 1.0

static func damage_mult(active: Array, corruption: int) -> float:
	var mult := 1.0
	mult *= CORRUPTION[clampi(corruption, 0, 2)].get("damage", 1.0)
	return mult

static func boss_hp_mult(active: Array) -> float:
	return 1.5 if has(active, "enraged") else 1.0

static func boss_every_mult(active: Array) -> float:
	return 0.75 if has(active, "enraged") else 1.0

static func elite_chance(active: Array) -> float:
	return 1.0 / 30.0 if has(active, "elites") else 0.0

static func fog_mult(active: Array) -> float:
	return 1.7 if has(active, "mist") else 1.0

## Résumé lisible : « Chair dure, Brume · Corruption 1 · +45 % de Cendres »
## ou « Aucune Braise » si aucune Braise ni corruption.
static func summary(active: Array, corruption: int) -> String:
	if active.is_empty() and corruption == 0:
		return "Aucune Braise"
	var names := []
	for id in active:
		var b := get_braise(id)
		if not b.is_empty():
			names.append(b.name)
	var parts := []
	if not names.is_empty():
		parts.append(", ".join(names))
	if corruption > 0:
		parts.append("Corruption %d" % corruption)
	var bonus := ash_mult(active, corruption) - 1.0
	parts.append("+%d %% de Cendres" % int(round(bonus * 100)))
	return " · ".join(parts)
