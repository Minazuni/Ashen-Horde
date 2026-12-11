extends RefCounted
## Objets mythiques : 19 pièces uniques qui modifient les règles du personnage.
## Ils se forgent à la Forge avec des ressources rares (voir title.gd).
## Les effets propres (règles) sont décrits dans `rule` ; pour l'instant, seuls
## les augments de départ, l'élément et le plafond augmenté sont appliqués.

const Gear := preload("res://scripts/gear.gd")

const LIST := [
	{"id": "dawn_ash", "name": "Aube-de-Cendre", "cls": "knight", "slot": "weapon", "element": "fire",
		"augments": {"ferocity": 3, "skill_area": 2},
		"rule": "Chaque coup d'épée brûle ; un ennemi en feu tué explose (rayon 3 m).",
		"recipe": {"ember_bastion": 3, "shard_cemetery": 2, "dust_ossuary": 2, "grave_dust": 1, "chain_executioner": 1, "gear_scrap": 1}},
	{"id": "tomb_guard", "name": "Garde-Tombe", "cls": "knight", "slot": "weapon", "element": "ice",
		"augments": {"armor": 3, "max_health": 2},
		"rule": "Rempart gèle tout à 6 m ; les ennemis gelés subissent +30 % de dégâts du chevalier.",
		"recipe": {"snow_snow": 3, "shard_cemetery": 2, "water_crypt": 2, "heart_lich_queen": 1, "grave_dust": 1, "gear_scrap": 1}},
	{"id": "queen_sting", "name": "Dard de la Reine", "cls": "ranger", "slot": "weapon", "element": "ice",
		"augments": {"fire_rate": 3, "pierce": 2},
		"rule": "Chaque carreau ralentit ; le 3e carreau sur la même cible la gèle 1 s.",
		"recipe": {"snow_snow": 3, "water_crypt": 2, "shard_cemetery": 2, "heart_lich_queen": 1, "tear_drowned": 1, "gear_scrap": 1}},
	{"id": "pestilence", "name": "Pestilence", "cls": "ranger", "slot": "weapon", "element": "poison",
		"augments": {"multishot": 1, "crit": 2},
		"rule": "Les carreaux laissent un nuage de poison 2 s (4 nuages au plus).",
		"recipe": {"dust_ossuary": 3, "water_crypt": 2, "shard_cemetery": 2, "crown_bone_king": 1, "tear_drowned": 1, "gear_scrap": 1}},
	{"id": "bastion_heart", "name": "Cœur du Bastion", "cls": "pyro", "slot": "weapon", "element": "fire",
		"augments": {"damage": 3, "multishot": 1},
		"rule": "Les braises rebondissent une fois ; une cible déjà en feu prend une brûlure double.",
		"recipe": {"ember_bastion": 3, "dust_ossuary": 2, "spore_abyss": 2, "chain_executioner": 1, "grave_dust": 1, "gear_scrap": 1}},
	{"id": "black_star", "name": "Étoile noire", "cls": "pyro", "slot": "weapon", "element": "chaos",
		"augments": {"skill_power": 3, "skill_area": 2},
		"rule": "Météore laisse un puits de chaos 3 s qui attire les ennemis.",
		"recipe": {"spore_abyss": 3, "ember_bastion": 2, "snow_snow": 2, "shard_unnamed": 1, "chain_executioner": 1, "gear_scrap": 1}},
	{"id": "headsman_cleaver", "name": "Couperet du Bourreau", "cls": "warden", "slot": "weapon", "element": "fire",
		"augments": {"damage": 2, "knockback": 3},
		"rule": "Les haches reviennent ; au retour, elles enflamment ce qu'elles touchent.",
		"recipe": {"ember_bastion": 3, "dust_ossuary": 2, "shard_cemetery": 2, "chain_executioner": 1, "crown_bone_king": 1, "gear_scrap": 1}},
	{"id": "winter_axe", "name": "Hache d'hiver", "cls": "warden", "slot": "weapon", "element": "ice",
		"augments": {"max_health": 3, "regen": 2},
		"rule": "Fracas et Ancrage laissent une zone de givre ; le gardien y gagne +20 % de réduction de dégâts.",
		"recipe": {"snow_snow": 3, "ember_bastion": 2, "water_crypt": 2, "heart_lich_queen": 1, "chain_executioner": 1, "gear_scrap": 1}},
	{"id": "void_fangs", "name": "Crocs du vide", "cls": "wraith", "slot": "weapon", "element": "chaos",
		"augments": {"pierce": 3, "speed": 2},
		"rule": "Les couteaux traversent tout ; chaque ennemi traversé ajoute 1 charge de Fêlure.",
		"recipe": {"spore_abyss": 3, "water_crypt": 2, "dust_ossuary": 2, "shard_unnamed": 1, "tear_drowned": 1, "gear_scrap": 1}},
	{"id": "scarab_needles", "name": "Aiguilles de scarabée", "cls": "wraith", "slot": "weapon", "element": "poison",
		"augments": {"fire_rate": 2, "crit": 3},
		"rule": "Chaque couteau ajoute 2 charges de poison ; à 10 charges, l'ennemi éclate en nuage.",
		"recipe": {"dust_ossuary": 3, "spore_abyss": 2, "shard_cemetery": 2, "crown_bone_king": 1, "shard_unnamed": 1, "gear_scrap": 1}},
	{"id": "charnel_scythe", "name": "Faux du Roi-Charnier", "cls": "revenant", "slot": "weapon", "element": "poison",
		"augments": {"leech": 3, "ferocity": 2},
		"rule": "Le grand arc empoisonne ; soin de 1 PV par charge de poison sur les ennemis tués.",
		"recipe": {"dust_ossuary": 3, "water_crypt": 2, "ember_bastion": 2, "crown_bone_king": 1, "grave_dust": 1, "gear_scrap": 1}},
	{"id": "abyss_blade", "name": "Lame-Abîme", "cls": "revenant", "slot": "weapon", "element": "chaos",
		"augments": {"crit_power": 3, "max_health": 2},
		"rule": "Sous 50 % de PV, l'espadon frappe en chaos et ignore toutes les résistances.",
		"recipe": {"spore_abyss": 3, "snow_snow": 2, "dust_ossuary": 2, "shard_unnamed": 1, "crown_bone_king": 1, "gear_scrap": 1}},
	{"id": "lich_phylactery", "name": "Phylactère de la Liche", "cls": "necro", "slot": "weapon", "element": "ice",
		"augments": {"cooldown": 3, "skill_power": 2},
		"rule": "Les âmes gèlent ; un ennemi gelé tué libère une âme de plus (6 au plus en même temps).",
		"recipe": {"snow_snow": 3, "water_crypt": 2, "spore_abyss": 2, "heart_lich_queen": 1, "shard_unnamed": 1, "gear_scrap": 1}},
	{"id": "drowned_lantern", "name": "Lanterne des noyés", "cls": "necro", "slot": "weapon", "element": "chaos",
		"augments": {"multishot": 1, "magnet": 3},
		"rule": "Les âmes ramassées chargent la lanterne ; pleine, elle libère 12 âmes de chaos.",
		"recipe": {"water_crypt": 3, "spore_abyss": 2, "shard_cemetery": 2, "tear_drowned": 1, "shard_unnamed": 1, "gear_scrap": 1}},
	{"id": "source_ring", "name": "Anneau de la Source", "cls": "", "slot": "ring", "element": "",
		"augments": {"ferocity": 2, "cooldown": 2},
		"rule": "+15 % de pénétration de toutes les résistances ; l'élément de l'arme change à chaque zone.",
		"recipe": {"gear_scrap": 2, "grave_dust": 1, "tear_drowned": 1, "chain_executioner": 1, "shard_unnamed": 1, "crown_bone_king": 1, "heart_lich_queen": 1, "ember_bastion": 1, "snow_snow": 1}},
	{"id": "skull_crown", "name": "Couronne de crânes", "cls": "", "slot": "helmet", "element": "",
		"augments": {"crit": 3, "crit_power": 2},
		"rule": "Le combo n'expire plus pendant 10 s après un critique ; +1 % de dégâts par tranche de 10 de combo.",
		"recipe": {"dust_ossuary": 3, "shard_cemetery": 3, "crown_bone_king": 2, "grave_dust": 1, "gear_scrap": 1}},
	{"id": "nameless_shroud", "name": "Linceul de l'Innommé", "cls": "", "slot": "armor", "element": "chaos",
		"augments": {"dash_distance": 2, "dash_charges": 1},
		"rule": "Le dash rend invisible 1 s ; les ennemis perdent leur cible et subissent 2 charges de Fêlure.",
		"recipe": {"spore_abyss": 3, "water_crypt": 2, "shard_unnamed": 2, "tear_drowned": 1, "gear_scrap": 2}},
	{"id": "gallows_soles", "name": "Semelles du Gibet", "cls": "", "slot": "armor", "element": "fire",
		"augments": {"speed": 3, "dash_distance": 2},
		"rule": "Le dash laisse une traînée de feu 3 s (3x les dégâts de l'arme).",
		"recipe": {"ember_bastion": 3, "shard_cemetery": 3, "chain_executioner": 1, "grave_dust": 1, "gear_scrap": 2}},
	{"id": "dawn_hourglass", "name": "Sablier de l'aube", "cls": "", "slot": "talisman", "element": "ice",
		"augments": {"cooldown": 3, "skill_flow": 2},
		"rule": "Toutes les 30 s, le temps ralentit 3 s pour les ennemis (−70 % de vitesse).",
		"recipe": {"snow_snow": 3, "water_crypt": 2, "heart_lich_queen": 1, "tear_drowned": 1, "shard_cemetery": 2, "gear_scrap": 1}},
]


static func get_def(id: String) -> Dictionary:
	for m in LIST:
		if m.id == id:
			return m
	return {}


static func can_equip(id: String, class_id: String) -> bool:
	var def := get_def(id)
	if def.is_empty():
		return false
	var cls: String = def.get("cls", "")
	return cls == "" or cls == class_id


static func recipe_text(def: Dictionary) -> String:
	var parts: Array[String] = []
	var ids: Array = def.get("recipe", {}).keys()
	ids.sort()
	for res_id in ids:
		var res_name := str(res_id)
		for r in Gear.RESOURCES:
			if r.id == res_id:
				res_name = r.name
				break
		parts.append("%s ×%d" % [res_name, int(def.get("recipe", {})[res_id])])
	return ", ".join(parts)


static func can_craft(def: Dictionary, resources: Dictionary) -> bool:
	if def.is_empty():
		return false
	var recipe: Dictionary = def.get("recipe", {})
	for res_id in recipe:
		var required: int = int(recipe[res_id])
		var owned: int = int(resources.get(res_id, 0))
		if owned < required:
			return false
	return true


## Applique la règle propre du mythique `id` sur les nœuds du jeu.
## Chaque règle pose un drapeau ou une valeur sur l'arme, le joueur, les compétences
## ou la scène principale ; les effets sont ensuite gérés dans les scripts concernés.
static func apply_rule(id: String, main: Node) -> void:
	match id:
		"dawn_ash": main._weapon.dawn_ash = true
		"tomb_guard": main._weapon.tomb_guard = true
		"queen_sting": main._weapon.queen_sting = true
		"pestilence": main._weapon.pestilence = true
		"bastion_heart": main._weapon.bastion_heart = true
		"black_star": main._skills.black_star = true
		"headsman_cleaver":
			main._weapon.headsman_cleaver = true
			main._weapon.boomerang = true
		"winter_axe": main._weapon.winter_axe = true
		"void_fangs":
			main._weapon.void_fangs = true
			main._weapon.pierce = 99
		"scarab_needles": main._weapon.scarab_needles = true
		"charnel_scythe": main._weapon.charnel_scythe = true
		"abyss_blade": main._weapon.abyss_blade = true
		"lich_phylactery": main._weapon.lich_phylactery = true
		"drowned_lantern":
			main.drowned_lantern = true
			main.lantern_charge = 0
		"source_ring": main.source_ring = true
		"skull_crown": main.skull_crown = true
		"nameless_shroud": main._player.nameless_shroud = true
		"gallows_soles": main._player.gallows_soles = true
		"dawn_hourglass":
			main.dawn_hourglass = true
			main._hourglass_timer = 30.0
