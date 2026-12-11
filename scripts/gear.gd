extends RefCounted
## Objets portés (collection, forge) et affixes. Les communs et rares sont générés
## ici ; les légendaires viennent de legendaries.gd (chargé dynamiquement).

const Upgrades := preload("res://scripts/upgrades.gd")

## Familles d'objets portés. L'objet actif de F reste à part.
## Familles d'objets portés, dans l'ordre des emplacements (une pièce par famille).
const SLOTS := ["weapon", "helmet", "armor", "ring", "talisman"]
## Emplacements portés : un par famille, sauf les anneaux (deux).
const EQUIP_SLOTS := ["weapon", "helmet", "armor", "ring", "ring", "talisman"]
const SLOT_NAMES := {"weapon": "Arme", "helmet": "Casque", "armor": "Armure", "ring": "Anneau", "talisman": "Talisman"}
const SLOT_PLURALS := {"weapon": "Armes", "helmet": "Casques", "armor": "Armures", "ring": "Anneaux", "talisman": "Talismans"}

## Bases par famille. `weight` sert au tirage aléatoire.
const BASES := [
	## Armes
	{"id": "lame_ebrechee", "name": "Lame ébréchée", "slot": "weapon", "weight": 10},
	{"id": "hache_rouillee", "name": "Hache rouillée", "slot": "weapon", "weight": 10},
	{"id": "arc_use", "name": "Arc usé", "slot": "weapon", "weight": 10},
	{"id": "baton_fele", "name": "Bâton fêlé", "slot": "weapon", "weight": 10},
	{"id": "dague_maudite", "name": "Dague maudite", "slot": "weapon", "weight": 10},
	{"id": "marteau_lourd", "name": "Marteau lourd", "slot": "weapon", "weight": 10},
	## Armures
	{"id": "cotte_cendre", "name": "Cotte de cendre", "slot": "armor", "weight": 10},
	{"id": "manteau_effiloche", "name": "Manteau effiloché", "slot": "armor", "weight": 10},
	{"id": "plaque_rouillee", "name": "Plaque rouillée", "slot": "armor", "weight": 10},
	{"id": "robes_mitees", "name": "Robes mitées", "slot": "armor", "weight": 10},
	{"id": "cuir_dechire", "name": "Cuir déchiré", "slot": "armor", "weight": 10},
	{"id": "bouclier_fendu", "name": "Bouclier fendu", "slot": "armor", "weight": 10},
	## Casques
	{"id": "heaume_bossele", "name": "Heaume bosselé", "slot": "helmet", "weight": 10},
	{"id": "capuche_fossoyeur", "name": "Capuche de fossoyeur", "slot": "helmet", "weight": 10},
	{"id": "casque_cornu", "name": "Casque cornu", "slot": "helmet", "weight": 10},
	{"id": "couronne_epines", "name": "Couronne d'épines", "slot": "helmet", "weight": 10},
	{"id": "masque_os", "name": "Masque d'os", "slot": "helmet", "weight": 10},
	## Anneaux
	{"id": "anneau_veilleur", "name": "Anneau du veilleur", "slot": "ring", "weight": 10},
	{"id": "chevaliere_ternie", "name": "Chevalière ternie", "slot": "ring", "weight": 10},
	{"id": "anneau_os", "name": "Anneau d'os", "slot": "ring", "weight": 10},
	{"id": "alliance_brisee", "name": "Alliance brisée", "slot": "ring", "weight": 10},
	{"id": "sceau_noir", "name": "Sceau noir", "slot": "ring", "weight": 10},
	## Talismans
	{"id": "amulette_veilleur", "name": "Amulette du veilleur", "slot": "talisman", "weight": 10},
	## Talismans
	{"id": "anneau_cendres", "name": "Anneau de cendres", "slot": "talisman", "weight": 10},
	{"id": "breloque_os", "name": "Breloque d'os", "slot": "talisman", "weight": 10},
	{"id": "idole_braise", "name": "Idole de braise", "slot": "talisman", "weight": 10},
	{"id": "fetiche_corbeau", "name": "Fétiche de corbeau", "slot": "talisman", "weight": 10},
	{"id": "pierre_lune", "name": "Pierre de lune", "slot": "talisman", "weight": 10},
]

## Affixes. `slots` restrictifs (vide = tous ? ici non, chaque affixe a sa famille).
## `upgrade` : id de l'augment réutilisé dans Upgrades.apply.
## `element` non vide : affixe élémentaire (dégâts ou pénétration).
## `pen` true : pénétration de résistance, sinon dégâts élémentaires.
const AFFIXES := [
	{"id": "ferocity", "name": "Dégâts", "min": 4.0, "max": 10.0, "slots": ["weapon"], "kind": "pct", "upgrade": "ferocity"},
	{"id": "fire_rate", "name": "Cadence", "min": 3.0, "max": 8.0, "slots": ["weapon"], "kind": "pct", "upgrade": "fire_rate"},
	{"id": "crit", "name": "Chance de critique", "min": 2.0, "max": 5.0, "slots": ["weapon"], "kind": "pct", "upgrade": "crit"},
	{"id": "max_health", "name": "PV max", "min": 10.0, "max": 25.0, "slots": ["armor", "helmet"], "kind": "flat", "upgrade": "max_health"},
	{"id": "armor", "name": "Réduction des dégâts", "min": 2.0, "max": 5.0, "slots": ["armor", "helmet"], "kind": "pct", "upgrade": "armor"},
	{"id": "speed", "name": "Vitesse", "min": 3.0, "max": 8.0, "slots": ["armor"], "kind": "pct", "upgrade": "speed"},
	{"id": "regen", "name": "Régénération", "min": 0.2, "max": 0.6, "slots": ["armor", "helmet"], "kind": "flat", "upgrade": "regen"},
	{"id": "cooldown", "name": "Recharge des compétences", "min": 3.0, "max": 8.0, "slots": ["talisman", "helmet"], "kind": "pct", "upgrade": "cooldown"},
	{"id": "skill_power", "name": "Maîtrise", "min": 4.0, "max": 10.0, "slots": ["talisman", "ring"], "kind": "pct", "upgrade": "skill_power"},
	{"id": "magnet", "name": "Ramassage", "min": 10.0, "max": 25.0, "slots": ["talisman", "ring"], "kind": "pct", "upgrade": "magnet"},
	{"id": "xp_gain", "name": "XP", "min": 4.0, "max": 10.0, "slots": ["talisman", "ring"], "kind": "pct", "upgrade": "xp_gain"},
	{"id": "fire_damage", "name": "Dégâts de feu", "min": 5.0, "max": 12.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "fire"},
	{"id": "ice_damage", "name": "Dégâts de gel", "min": 5.0, "max": 12.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "ice"},
	{"id": "poison_damage", "name": "Dégâts de poison", "min": 5.0, "max": 12.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "poison"},
	{"id": "chaos_damage", "name": "Dégâts de chaos", "min": 5.0, "max": 12.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "chaos"},
	{"id": "fire_pen", "name": "Pénétration de résistance au feu", "min": 4.0, "max": 10.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "fire", "pen": true},
	{"id": "ice_pen", "name": "Pénétration de résistance au gel", "min": 4.0, "max": 10.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "ice", "pen": true},
	{"id": "poison_pen", "name": "Pénétration de résistance au poison", "min": 4.0, "max": 10.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "poison", "pen": true},
	{"id": "chaos_pen", "name": "Pénétration de résistance au chaos", "min": 4.0, "max": 10.0, "slots": ["weapon", "talisman", "ring"], "kind": "pct", "element": "chaos", "pen": true},
]

## Correspondance nom de gardien -> ressource boss.
const BOSS_RESOURCES_BY_NAME := {
	"Le Fossoyeur": "grave_dust",
	"La Noyée": "tear_drowned",
	"Le Bourreau": "chain_executioner",
	"L'Innommé": "shard_unnamed",
	"Le Roi-Charnier": "crown_bone_king",
	"La Reine-Liche": "heart_lich_queen",
}

## Ressources rares (deux par carte : commune de la carte, propre au gardien).
## `map` : id de la carte (maps.gd), `boss` : true si elle vient du gardien.
const RESOURCES := [
	{"id": "shard_cemetery", "name": "Éclat de pierre tombale", "map": "cemetery", "boss": false},
	{"id": "tear_drowned", "name": "Larme de la Noyée", "map": "crypt", "boss": true},
	{"id": "ember_bastion", "name": "Braise du bastion", "map": "bastion", "boss": false},
	{"id": "chain_executioner", "name": "Chaîne du Bourreau", "map": "bastion", "boss": true},
	{"id": "spore_abyss", "name": "Spore de l'Abîme", "map": "abyss", "boss": false},
	{"id": "shard_unnamed", "name": "Éclat de l'Innommé", "map": "abyss", "boss": true},
	{"id": "dust_ossuary", "name": "Poussière d'ossuaire", "map": "ossuary", "boss": false},
	{"id": "crown_bone_king", "name": "Couronne du Roi-Charnier", "map": "ossuary", "boss": true},
	{"id": "snow_snow", "name": "Flocon éternel", "map": "snow", "boss": false},
	{"id": "heart_lich_queen", "name": "Cœur de la Reine-Liche", "map": "snow", "boss": true},
	{"id": "grave_dust", "name": "Terre de cimetière", "map": "cemetery", "boss": true},
	{"id": "water_crypt", "name": "Eau de crypte", "map": "crypt", "boss": false},
	{"id": "gear_scrap", "name": "Éclat de majeur", "map": "", "boss": false},
]


static func base_by_id(id: String) -> Dictionary:
	for b in BASES:
		if b.id == id:
			return b
	return {}


static func affix_by_id(id: String) -> Dictionary:
	for a in AFFIXES:
		if a.id == id:
			return a
	return {}


static func random_base(slot: String, rng: RandomNumberGenerator) -> String:
	var pool: Array = []
	var total := 0.0
	for b in BASES:
		if b.slot == slot:
			pool.append(b)
			total += float(b.weight)
	var roll := rng.randf() * total
	for b in pool:
		roll -= float(b.weight)
		if roll <= 0.0:
			return b.id
	return pool[-1].id


## Valeur d'un affixe, avec majoration éventuelle (greater = 1,5 * max).
static func roll_affix_value(def: Dictionary, rng: RandomNumberGenerator, greater: bool) -> float:
	var max_val: float = def.max
	# Un affixe majeur vaut 150 % du maximum normal.
	var value: float = max_val * 1.5 if greater else rng.randf_range(def.min, max_val)
	if def.kind == "flat" and is_equal_approx(roundf(value), value):
		value = roundf(value)
	elif def.kind == "flat":
		value = snappedf(value, 0.1)
	return value


## Construit un dictionnaire d'affixe avec valeur et drapeau majeur.
static func make_affix(affix_id: String, value: float, greater: bool) -> Dictionary:
	var def := affix_by_id(affix_id)
	return {"id": affix_id, "name": def.get("name", affix_id), "value": value, "greater": greater,
		"kind": def.get("kind", "pct"), "upgrade": def.get("upgrade", ""),
		"element": def.get("element", ""), "pen": def.get("pen", false)}


## Génère une pièce commune ou rare. `braises_count` : nombre de Braises actives.
## `forced_base_id` : base imposée (sinon aléatoire selon la famille).
static func generate_piece(rarity: String, slot: String, level := 1, forced_base_id := "", braises_count := 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var base_id := forced_base_id if forced_base_id != "" else random_base(slot, rng)
	var base := base_by_id(base_id)
	var piece := {
		"uid": 0,  # rempli par GameData.add_gear
		"base": base_id, "name": base.get("name", base_id),
		"rarity": rarity, "slot": slot, "level": level, "affixes": [], "reforged": -1,
	}
	var greater_chance_mult := 1.0
	var braise_palier: int = braises_count / 3
	greater_chance_mult = clampf(1.0 + 0.25 * braise_palier, 1.0, 2.0)
	if rarity == "common":
		var allowed := AFFIXES.filter(func(a): return slot in a.slots)
		var chosen: Dictionary = allowed[rng.randi() % allowed.size()]
		var greater := false  # jamais majeur
		var value := roll_affix_value(chosen, rng, greater)
		piece.affixes.append(make_affix(chosen.id, value, greater))
	elif rarity == "rare":
		var allowed := AFFIXES.filter(func(a): return slot in a.slots)
		allowed.shuffle()
		var first_def: Dictionary = allowed[0]
		var second_def: Dictionary = allowed[1]
		## 30 % de chance d'un coût négatif sur le premier affixe, avec bonus ×1,5.
		var cost_affix := false
		var first_value: float
		var first_greater := false
		if rng.randf() < 0.3:
			cost_affix = true
			first_value = roll_affix_value(first_def, rng, false) * 1.5
		else:
			first_greater = rng.randf() < 0.01 * greater_chance_mult
			first_value = roll_affix_value(first_def, rng, first_greater)
		piece.affixes.append(make_affix(first_def.id, first_value, first_greater))
		if cost_affix:
			## Affixe négatif : −15 PV max, commun à toutes les rares avec coût.
			piece.affixes.append(make_affix("max_health", -15.0, false))
		else:
			var second_greater := rng.randf() < 0.01 * greater_chance_mult
			var second_value := roll_affix_value(second_def, rng, second_greater)
			piece.affixes.append(make_affix(second_def.id, second_value, second_greater))
	return piece


## Construit une pièce mythique à partir de sa définition (deux affixes de la
## famille, 10 % de chance chacun d'être majeur).
static func make_mythic(def: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var slot: String = def.get("slot", "")
	var allowed := AFFIXES.filter(func(a): return slot in a.slots)
	allowed.shuffle()
	var piece := {
		"uid": 0, "base": def.get("id", ""), "name": def.get("name", ""),
		"rarity": "mythic", "slot": slot, "level": 1, "affixes": [], "reforged": -1,
		"cls": def.get("cls", ""),
	}
	# Affixes de bonus d'augment (un par augment de départ).
	var augments: Dictionary = def.get("augments", {})
	for aug_id in augments:
		var boost_greater := rng.randf() < 0.1
		var boost_value: float = 37.5 if boost_greater else snappedf(rng.randf_range(10.0, 25.0), 0.1)
		var aug_name: String = Upgrades.base_def(aug_id).get("name", str(aug_id))
		piece.affixes.append({
			"id": "aug_boost", "name": "Bonus %s" % aug_name,
			"augment": aug_id, "value": boost_value, "greater": boost_greater,
			"kind": "pct", "upgrade": "", "element": "", "pen": false,
		})
	for i in mini(2, allowed.size()):
		var affix_def: Dictionary = allowed[i]
		var greater := rng.randf() < 0.1
		piece.affixes.append(make_affix(affix_def.id, roll_affix_value(affix_def, rng, greater), greater))
	return piece


## Affixes d'un légendaire : 3 tirés dans la famille, 2 % chacun d'être majeur.
static func roll_legendary_affixes(slot: String, braises_count := 0) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var mult := clampf(1.0 + 0.25 * (braises_count / 3), 1.0, 2.0)
	var allowed := AFFIXES.filter(func(a): return slot in a.slots)
	allowed.shuffle()
	var out := []
	for k in mini(3, allowed.size()):
		var def: Dictionary = allowed[k]
		var greater := rng.randf() < 0.02 * mult
		out.append(make_affix(def.id, roll_affix_value(def, rng, greater), greater))
	return out


## Texte descriptif d'un affixe (avec ◆ pour majeur).
static func affix_text(affix: Dictionary) -> String:
	if affix.get("id", "") == "aug_boost":
		var aug_id: String = str(affix.get("augment", ""))
		var aug_def: Dictionary = Upgrades.base_def(aug_id)
		var aug_name: String = aug_def.get("name", aug_id if aug_id != "" else "augment")
		var value: float = affix.get("value", 0.0)
		var text := "+%s %% à l'augment %s" % [("%.1f" % value).replace(".", ","), aug_name]
		if affix.get("greater", false):
			text = "◆ " + text
		return text
	var def := affix_by_id(affix.id)
	var value: float = affix.value
	var sgn := "+"
	if value < 0.0:
		sgn = "−"
		value = -value
	var text: String
	if def.kind == "pct":
		text = "%s%s %% %s" % [sgn, ("%.1f" % value).replace(".", ","), def.name]
	else:
		text = "%s%s %s" % [sgn, ("%.1f" % value).replace(".", ","), def.name]
	if affix.greater:
		text = "◆ " + text
	return text


## Nom complet d'une pièce : base + qualificatif de rareté.
static func display_name(piece: Dictionary) -> String:
	var q := "Commun" if piece.rarity == "common" else ("Rare" if piece.rarity == "rare" else ("Mythique" if piece.rarity == "mythic" else "Légendaire"))
	return "%s · %s" % [piece.name, q]


## Description complète pour la forge ou l'équipement.
static func piece_description(piece: Dictionary) -> String:
	# Le nom et le niveau sont déjà affichés en tête de la carte : seulement les affixes.
	var lines := []
	for a in piece.affixes:
		lines.append(affix_text(a))
	return "\n".join(lines)


## Retrouve la ressource la plus abondante, ou "".
static func most_abundant_resource(resources: Dictionary) -> String:
	var best_id := ""
	var best_count := -1
	for id in resources.keys():
		var n: int = int(resources[id])
		if n > best_count:
			best_count = n
			best_id = id
	return best_id
