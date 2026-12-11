extends RefCounted
## Améliorations proposées à chaque montée de niveau.
##
## Chaque proposition tire une rareté au hasard :
##   Bronze (x1), Argent (x1,5), Or (x2) : multiplient la valeur de l'amélioration ;
##   Diamant : une amélioration inédite, bien plus forte, obtenable une seule fois.
## Pour ajouter une amélioration : une entrée dans LIST (ou DIAMONDS), puis un cas dans apply().

const RARITIES := [
	{"id": "bronze", "name": "Bronze", "mult": 1.0, "weight": 60.0, "color": Color(0.85, 0.55, 0.32)},
	{"id": "silver", "name": "Argent", "mult": 1.5, "weight": 28.0, "color": Color(0.8, 0.85, 0.92)},
	{"id": "gold", "name": "Or", "mult": 2.0, "weight": 12.0, "color": Color(1.0, 0.8, 0.3)},
]
const DIAMOND := {"id": "diamond", "name": "Diamant", "color": Color(0.55, 0.95, 1.0)}

## Poids des raretés selon le penchant de rareté du Reliquaire (rang 0 à 3).
## Chaque ligne : bronze, argent, or.
const RARITY_BIAS := [
	[60.0, 28.0, 12.0],
	[57.0, 29.0, 14.0],
	[54.0, 31.0, 15.0],
	[52.0, 32.0, 16.0],
]

## value : effet au rang Bronze. int = nombre entier (Argent arrondi en dessous).
## pct = pourcentage. desc : %s reçoit la valeur après multiplication.
const LIST := [
	{"id": "damage", "name": "Puissance", "desc": "+%s dégât par projectile", "value": 1.0, "kind": "flat", "max": 10},
	{"id": "fire_rate", "name": "Cadence", "desc": "Tire %s plus vite", "value": 15.0, "kind": "pct", "max": 8},
	{"id": "multishot", "name": "Salve", "desc": "+%s projectile par tir", "value": 1.0, "kind": "int", "max": 2},
	{"id": "pierce", "name": "Perforation", "desc": "Les projectiles traversent +%s ennemi", "value": 1.0, "kind": "int", "max": 4},
	{"id": "ferocity", "name": "Férocité", "desc": "+%s de dégâts", "value": 12.0, "kind": "pct", "max": 8},
	{"id": "crit_power", "name": "Exécution", "desc": "+%s de dégâts des coups critiques", "value": 25.0, "kind": "pct", "max": 4},
	{"id": "range", "name": "Longue vue", "desc": "+%s de portée de tir", "value": 20.0, "kind": "pct", "max": 5},
	{"id": "speed", "name": "Agilité", "desc": "+%s de vitesse de déplacement", "value": 10.0, "kind": "pct", "max": 5},
	{"id": "max_health", "name": "Vitalité", "desc": "+%s PV max (et soigne autant)", "value": 20.0, "kind": "flat", "max": 10},
	{"id": "regen", "name": "Régénération", "desc": "+%s PV par seconde", "value": 0.5, "kind": "flat", "max": 5},
	{"id": "magnet", "name": "Aimant", "desc": "+%s de rayon de ramassage", "value": 40.0, "kind": "pct", "max": 5},
	{"id": "jump", "name": "Ressort", "desc": "+%s de hauteur de saut", "value": 15.0, "kind": "pct", "max": 3},
	{"id": "dash_distance", "name": "Élan", "desc": "+%s de distance de dash", "value": 30.0, "kind": "pct", "max": 4},
	{"id": "dash_charges", "name": "Second souffle", "desc": "+%s dash utilisable d'affilée", "value": 1.0, "kind": "int", "max": 2},
	{"id": "cooldown", "name": "Concentration", "desc": "Compétences rechargées %s plus vite", "value": 12.0, "kind": "pct", "max": 4},
	{"id": "crit", "name": "Œil du bourreau", "desc": "+%s de chance de coup critique (dégâts x2)", "value": 6.0, "kind": "pct", "max": 6},
	{"id": "armor", "name": "Carapace", "desc": "Subis %s de dégâts en moins", "value": 6.0, "kind": "pct", "max": 5},
	{"id": "xp_gain", "name": "Érudition", "desc": "+%s d'expérience gagnée", "value": 10.0, "kind": "pct", "max": 5},
	{"id": "skill_power", "name": "Maîtrise", "desc": "+%s de dégâts des compétences", "value": 15.0, "kind": "pct", "max": 5},
	{"id": "leech", "name": "Sangsue", "desc": "Chaque ennemi abattu rend %s PV", "value": 0.3, "kind": "flat", "max": 4},
	{"id": "knockback", "name": "Coup de bélier", "desc": "+%s de recul infligé aux ennemis", "value": 25.0, "kind": "pct", "max": 3},
	{"id": "reroll", "name": "Destin", "desc": "+%s relance des propositions de niveau", "value": 1.0, "kind": "int", "max": 3},
	# --- compétences ---
	{"id": "skill_area", "name": "Ampleur", "desc": "+%s de zone d'effet des compétences", "value": 15.0, "kind": "pct", "max": 4, "skill": true},
	{"id": "skill_echo", "name": "Écho", "desc": "%s de chance qu'une compétence se relance aussitôt", "value": 10.0, "kind": "pct", "max": 3, "skill": true},
	{"id": "skill_heal", "name": "Rituel de sang", "desc": "Lancer une compétence rend %s PV", "value": 5.0, "kind": "flat", "max": 4, "skill": true},
	{"id": "skill_haste", "name": "Ferveur", "desc": "Après une compétence, l'arme frappe %s plus vite pendant 3 s", "value": 25.0, "kind": "pct", "max": 3, "skill": true},
	{"id": "skill_flow", "name": "Flux", "desc": "Chaque ennemi abattu réduit les recharges de %s s", "value": 0.1, "kind": "flat", "max": 4, "skill": true},
]

## Améliorations de diamant : uniques, introuvables autrement.
const DIAMONDS := [
	{"id": "d_crown", "name": "Couronne de flammes",
		"desc": "3 orbes ardents tournent autour de toi et brûlent les ennemis (2x tes dégâts)"},
	{"id": "d_nova", "name": "Nova d'âmes",
		"desc": "Toutes les 3 s, une onde explose autour de toi (rayon 7 m, 4x tes dégâts)"},
	{"id": "d_vampire", "name": "Soif de sang",
		"desc": "+50 PV max ; chaque ennemi abattu te rend 1 PV"},
	{"id": "d_shadow", "name": "Pas de l'ombre",
		"desc": "+1 dash, recharge 2x plus rapide ; tes dashs taillent les ennemis traversés (5x tes dégâts)"},
	{"id": "d_fury", "name": "Furie du damné",
		"desc": "Dégâts x2, cadence +40 %"},
	{"id": "d_reaper", "name": "Faux du moissonneur",
		"desc": "Dégâts x1,5 ; +10 % de critique ; les critiques infligent x3 au lieu de x2"},
	{"id": "d_storm", "name": "Orage maudit",
		"desc": "Toutes les 1,5 s, un éclair frappe un ennemi proche (6x tes dégâts, petite zone)"},
	{"id": "d_phoenix", "name": "Cendres du phénix",
		"desc": "Une fois par partie, quand tu meurs, tu renais avec 60 % de tes PV dans une explosion"},
	{"id": "d_titan", "name": "Colosse d'os",
		"desc": "+80 PV max, dégâts subis -25 %, ta taille augmente"},
	{"id": "d_hourglass", "name": "Sablier brisé",
		"desc": "Compétences rechargées 2x plus vite, cadence +20 %"},
	{"id": "d_ritual", "name": "Tempête rituelle",
		"desc": "Chaque compétence lancée libère aussi une onde de 6 m (5x tes dégâts)"},
	{"id": "d_twin", "name": "Double incantation",
		"desc": "Chaque compétence se relance une seconde fois, mais les recharges sont 30 % plus longues"},
]


## Chance qu'une proposition soit en diamant : fixe, quel que soit le niveau.
const DIAMOND_CHANCE := 0.05
## Rangs d'augments supplémentaires offerts par les mythiques portés (voir main.gd).
static var mythic_bonus := {}
## Bonus en % aux valeurs des augments, par id (posé par les mythiques portés).
static var augment_boost := {}

## Fusions d'augments (section 10 du game design). `a` et `b` sont les ids des deux
## augments sources, `cost` le prix en Cendres pour apprendre la recette, `desc`
## l'effet de base, `bonus` les valeurs du bonus propre selon le rang de renfort 0..3.
const FUSIONS := [
	{"id": "f_frenzy", "name": "Frénésie", "a": "fire_rate", "b": "multishot", "cost": 150,
		"desc": "Tous les 10 tirs, une salve de 8 projectiles en éventail.", "bonus": [8, 10, 12, 14]},
	{"id": "f_guillotine", "name": "Guillotine", "a": "crit", "b": "crit_power", "cost": 200,
		"desc": "Les critiques sur un ennemi à moins de 15 % de PV le tuent (sauf gardiens).", "bonus": [15, 15, 15, 15]},
	{"id": "f_vampire_lord", "name": "Seigneur vampire", "a": "leech", "b": "regen", "cost": 250,
		"desc": "Le soin au-delà des PV max devient un bouclier (max 25 % des PV).", "bonus": [25, 25, 25, 25]},
	{"id": "f_soul_well", "name": "Puits d'âmes", "a": "magnet", "b": "xp_gain", "cost": 300,
		"desc": "Toutes les 20 s, toutes les âmes au sol viennent à toi.", "bonus": [20, 20, 20, 20]},
	{"id": "f_bastion", "name": "Bastion vivant", "a": "max_health", "b": "armor", "cost": 350,
		"desc": "Sous 30 % PV, dégâts subis −40 % pendant 4 s (30 s de recharge).", "bonus": [30, 30, 30, 30]},
	{"id": "f_shadow_scythe", "name": "Faux d'ombre", "a": "dash_distance", "b": "dash_charges", "cost": 400,
		"desc": "Le dash laisse une lame qui tourne 2 s et blesse les ennemis proches.", "bonus": [2, 2, 2, 2]},
	{"id": "f_choir", "name": "Chœur", "a": "skill_echo", "b": "cooldown", "cost": 450,
		"desc": "Une compétence relancée par l'Écho ne déclenche pas de recharge.", "bonus": [0, 0, 0, 0]},
	{"id": "f_black_ritual", "name": "Rituel noir", "a": "skill_heal", "b": "skill_power", "cost": 500,
		"desc": "Lancer une compétence coûte 5 % des PV actuels, mais +40 % de dégâts de compétence.", "bonus": [40, 40, 40, 40]},
	{"id": "f_steel_storm", "name": "Tempête d'acier", "a": "pierce", "b": "knockback", "cost": 550,
		"desc": "Un projectile qui traverse un ennemi repousse aussi les ennemis à moins de 2,5 m.", "bonus": [2.5, 2.5, 2.5, 2.5]},
	{"id": "f_infinite_fervor", "name": "Ferveur infinie", "a": "skill_haste", "b": "skill_flow", "cost": 600,
		"desc": "Chaque ennemi tué pendant la Ferveur la prolonge de 0,2 s.", "bonus": [0.2, 0.25, 0.3, 0.35]},
]


static func diamond_chance(_level := 1) -> float:
	return DIAMOND_CHANCE


## Rang d'affinité d'un augment (0 à 3), lu depuis le Reliquaire.
static func affinity(id: String) -> int:
	return int(GameData.relic()["affinity"].get(id, 0))


## Rang maximum d'un augment, en tenant compte de l'achat « Rang max +1 ».
static func max_rank(id: String) -> int:
	var u := base_def(id)
	if u.is_empty():
		return 0
	return int(u.max) + (1 if id in GameData.relic()["max_bonus"] else 0) + int(mythic_bonus.get(id, 0))


## Retrouve une fusion par son id ({} si introuvable).
static func fusion_def(id: String) -> Dictionary:
	for f in FUSIONS:
		if f.id == id:
			return f
	return {}


## Fusions disponibles en partie : recette connue, augments au rang requis
## (mini(3, max_rank)), pas déjà prise. `known` : {id: rang} depuis le Reliquaire.
static func fusion_ready(levels: Dictionary, known: Dictionary, taken: Array) -> Array:
	var out := []
	for f in FUSIONS:
		var id: String = f.id
		if id in taken or not known.has(id):
			continue
		var a: String = f.a
		var b: String = f.b
		var a_req := mini(3, max_rank(a))
		var b_req := mini(3, max_rank(b))
		if int(levels.get(a, 0)) >= a_req and int(levels.get(b, 0)) >= b_req:
			out.append(f)
	return out


## Construit la carte de fusion (4e carte dorée).
static func make_fusion(f: Dictionary, rank: int) -> Dictionary:
	var color := Color(0.95, 0.78, 0.3)
	return {
		"id": f.id, "name": f.name, "desc": f.desc, "amount": float(rank),
		"rarity": "gold", "rarity_name": "Fusion", "color": color, "preview": {},
		"diamond": false, "fusion": true, "fusion_rank": rank,
		"source_a": f.a, "source_b": f.b,
	}


## Propose `count` améliorations différentes, chacune avec sa rareté.
## `banished` : ids exclus pour la partie (Bannir).
static func pick(count: int, levels: Dictionary, level := 1, banished: Array = [], forced_rarity: String = "", force_diamond: bool = false) -> Array:
	var available := LIST.filter(func(u):
		return levels.get(u.id, 0) < max_rank(u.id) and not (u.id in banished))
	available.shuffle()
	var diamonds := DIAMONDS.filter(func(d):
		return not levels.has(d.id) and GameData.is_diamond_unlocked(d.id) and not (d.id in banished))
	diamonds.shuffle()
	var result := []
	for i in count:
		if force_diamond and i == 0 and not diamonds.is_empty():
			result.append(make_diamond(diamonds.pop_back()))
		elif not diamonds.is_empty() and (randf() < diamond_chance(level) or available.is_empty()):
			result.append(make_diamond(diamonds.pop_back()))
		elif not available.is_empty():
			result.append(make(available.pop_back(), roll_rarity(level, forced_rarity)))
	return result


## Rareté tirée au hasard, avec le penchant de rareté du Reliquaire.
static func roll_rarity(_level := 1, forced_rarity := "") -> Dictionary:
	if forced_rarity != "":
		for r in RARITIES:
			if r.id == forced_rarity:
				return r
	var bias_rank := mini(GameData.relic()["rarity"], RARITY_BIAS.size() - 1)
	var weights: Array = RARITY_BIAS[bias_rank]
	var total := 0.0
	for w in weights:
		total += w
	var roll := randf() * total
	for i in RARITIES.size():
		roll -= weights[i]
		if roll <= 0.0:
			return RARITIES[i]
	return RARITIES[-1]


## Construit une proposition : définition + rareté + valeur finale (affinité incluse).
static func make(u: Dictionary, rarity: Dictionary) -> Dictionary:
	var amount: float = u.value * rarity.mult
	var affinity_rank := affinity(u.id)
	if u.kind == "pct" or u.kind == "flat":
		amount *= 1.0 + 0.1 * affinity_rank
		amount *= 1.0 + float(augment_boost.get(u.id, 0.0)) / 100.0
	if u.kind == "int":
		var boost_pct := float(augment_boost.get(u.id, 0.0))
		if boost_pct > 0.0 and randf() < boost_pct / 100.0:
			amount += 1.0
		amount = maxf(1.0, floorf(amount))
	return {
		"id": u.id, "name": u.name, "desc": u.desc % _format(amount, u.kind),
		"amount": amount, "rarity": rarity.id, "rarity_name": rarity.name,
		"color": rarity.color, "diamond": false, "affinity": affinity_rank,
	}


static func make_diamond(d: Dictionary) -> Dictionary:
	return {
		"id": d.id, "name": d.name, "desc": d.desc, "amount": 1.0,
		"rarity": DIAMOND.id, "rarity_name": DIAMOND.name, "color": DIAMOND.color, "diamond": true,
	}


## Retrouve une proposition à partir de son id (test automatique).
static func make_by_id(id: String, rarity_id := "bronze") -> Dictionary:
	for d in DIAMONDS:
		if d.id == id:
			return make_diamond(d)
	for r in RARITIES:
		if r.id == rarity_id:
			for u in LIST:
				if u.id == id:
					return make(u, r)
	return {}


static func _format(amount: float, kind: String) -> String:
	var text := ("%d" % roundi(amount)) if is_equal_approx(amount, roundf(amount)) else ("%.1f" % amount).replace(".", ",")
	return text + " %" if kind == "pct" else text


## Applique une proposition (voir make). `main` sert aux améliorations de diamant.
static func apply(option: Dictionary, player: Node, weapon: Node, main: Node = null) -> void:
	var a: float = option.amount
	match option.id:
		"damage":
			weapon.damage += a
		"fire_rate":
			weapon.fire_interval = maxf(weapon.fire_interval * (1.0 - a / 100.0), 0.06)
		"multishot":
			weapon.projectile_count += int(a)
		"pierce":
			weapon.pierce += int(a)
		"ferocity":
			weapon.damage *= 1.0 + a / 100.0
		"crit_power":
			weapon.crit_mult += a / 100.0
		"range":
			weapon.attack_range *= 1.0 + a / 100.0
		"speed":
			player.move_speed *= 1.0 + a / 100.0
		"max_health":
			player.max_health += a
			player.heal(a)
		"regen":
			player.health_regen += a
		"magnet":
			player.pickup_radius *= 1.0 + a / 100.0
		"jump":
			player.jump_velocity *= 1.0 + a / 100.0
		"dash_distance":
			player.dash_distance *= 1.0 + a / 100.0
		"dash_charges":
			player.dash_charges += int(a)
			player.dash_left += int(a)
		"cooldown":
			var skills := player.get_node_or_null("Skills")
			if skills:
				skills.cooldown_mult *= 1.0 - a / 100.0
		"crit":
			weapon.crit_chance += a / 100.0
		"armor":
			player.armor_mult *= 1.0 - a / 100.0
		"xp_gain":
			player.xp_mult += a / 100.0
		"skill_power":
			var sk := player.get_node_or_null("Skills")
			if sk:
				sk.power_mult += a / 100.0
		"leech":
			if main:
				main.heal_per_kill += a
		"knockback":
			weapon.knockback_mult *= 1.0 + a / 100.0
		"reroll":
			if main:
				main.rerolls += int(a)
		"skill_area", "skill_echo", "skill_heal", "skill_haste", "skill_flow", "d_ritual", "d_twin":
			var sks := player.get_node_or_null("Skills")
			if sks == null:
				return
			match option.id:
				"skill_area":
					sks.area_mult += a / 100.0
				"skill_echo":
					sks.echo_chance += a / 100.0
				"skill_heal":
					sks.heal_on_cast += a
				"skill_haste":
					sks.haste_on_cast += a / 100.0
				"skill_flow":
					sks.flow_per_kill += a
				"d_ritual":
					sks.ritual = true
				"d_twin":
					sks.twin = true
					sks.cooldown_mult *= 1.3
		# --- diamant ---
		"d_crown":
			var crown := preload("res://scripts/orbit_weapon.gd").new()
			crown.weapon = weapon
			crown.color = player.ember_color
			player.add_child(crown)
		"d_nova":
			if main:
				main.nova_enabled = true
		"d_vampire":
			player.max_health += 50.0
			player.heal(50.0)
			if main:
				main.heal_per_kill += 1.0
		"d_shadow":
			player.dash_charges += 1
			player.dash_left += 1
			player.dash_recharge *= 0.5
			player.dash_damage_mult = 5.0
		"d_fury":
			weapon.damage *= 2.0
			weapon.fire_interval = maxf(weapon.fire_interval / 1.4, 0.06)
		"d_reaper":
			weapon.damage *= 1.5
			weapon.crit_chance += 0.1
			weapon.crit_mult += 1.0
		"d_storm":
			if main:
				main.storm_enabled = true
		"d_phoenix":
			player.revives += 1
		"d_titan":
			player.max_health += 80.0
			player.heal(80.0)
			player.armor_mult *= 0.75
			player.get_node("Visual").scale *= 1.15
		"d_hourglass":
			var hs := player.get_node_or_null("Skills")
			if hs:
				hs.cooldown_mult *= 0.5
			weapon.fire_interval = maxf(weapon.fire_interval / 1.2, 0.06)
		# --- fusions ---
		"f_frenzy", "f_guillotine", "f_vampire_lord", "f_soul_well", "f_bastion", "f_shadow_scythe", "f_choir", "f_black_ritual", "f_steel_storm", "f_infinite_fervor":
			var fusion_id: String = option.id
			var rank: int = int(option.get("fusion_rank", 0))
			if main != null and main.has_method("apply_fusion"):
				main.apply_fusion(fusion_id, rank)


## Textes des améliorations d'arme pour l'épée du chevalier (même effet, autres mots).
const SWORD_TEXT := {
	"damage": ["Tranchant", "+%s dégât par coup d'épée"],
	"ferocity": ["Férocité", "+%s de dégâts de l'épée"],
	"fire_rate": ["Moulinet", "Frappe %s plus vite"],
	"multishot": ["Grand arc", "Élargit l'arc du coup de %s x 45°"],
	"pierce": ["Lame longue", "Allonge la lame de %s x 15 %%"],
	"range": ["Allonge", "+%s d'allonge de l'épée"],
}


## Adapte les textes d'une proposition à l'arme `style`.
static func for_weapon(option: Dictionary, style: String) -> Dictionary:
	if (style != "sword" and style != "greatsword") or not SWORD_TEXT.has(option.id):
		return option
	var kind := "flat"
	for u in LIST:
		if u.id == option.id:
			kind = u.kind
	var o := option.duplicate()
	o.name = SWORD_TEXT[option.id][0]
	o.desc = SWORD_TEXT[option.id][1] % _format(option.amount, kind)
	return o


# ---------- présentation (menu de montée de niveau) ----------

## Famille d'une amélioration : nom affiché, couleur et icône du menu.
const CATEGORIES := {
	"weapon": {"name": "Arme", "color": Color(0.95, 0.55, 0.35)},
	"survival": {"name": "Survie", "color": Color(0.9, 0.3, 0.3)},
	"mobility": {"name": "Mobilité", "color": Color(0.5, 0.85, 0.55)},
	"utility": {"name": "Fortune", "color": Color(0.85, 0.75, 0.4)},
	"skill": {"name": "Compétences", "color": Color(0.7, 0.55, 1.0)},
	"diamond": {"name": "Bénédiction unique", "color": Color(0.55, 0.95, 1.0)},
}
const CATEGORY_OF := {
	"damage": "weapon", "fire_rate": "weapon", "multishot": "weapon", "pierce": "weapon",
	"range": "weapon", "crit": "weapon", "ferocity": "weapon", "crit_power": "weapon", "knockback": "weapon",
	"max_health": "survival", "regen": "survival", "armor": "survival", "leech": "survival",
	"speed": "mobility", "jump": "mobility", "dash_distance": "mobility", "dash_charges": "mobility",
	"magnet": "utility", "xp_gain": "utility", "reroll": "utility",
	"cooldown": "skill", "skill_power": "skill", "skill_area": "skill", "skill_echo": "skill",
	"skill_heal": "skill", "skill_haste": "skill", "skill_flow": "skill",
}


static func category(id: String) -> String:
	if id.begins_with("d_"):
		return "diamond"
	return CATEGORY_OF.get(id, "utility")


static func base_def(id: String) -> Dictionary:
	for u in LIST:
		if u.id == id:
			return u
	return {}


## Valeur de l'amélioration à chaque rareté, ex. « Bronze 15 % · Argent 22,5 % · Or 30 % ».
static func rarity_values(id: String) -> Array:
	var u := base_def(id)
	var out := []
	if u.is_empty():
		return out
	for r in RARITIES:
		out.append({"name": r.name, "id": r.id, "color": r.color, "text": _format(make(u, r).amount, u.kind)})
	return out


static func _n(x: float, decimals := 1) -> String:
	if is_equal_approx(x, roundf(x)):
		return "%d" % roundi(x)
	return (("%." + str(decimals) + "f") % x).replace(".", ",")


## Effet concret sur le personnage : {"label", "before", "after"} ({} si rien à montrer).
static func preview(option: Dictionary, player: Node, weapon: Node, main: Node = null) -> Dictionary:
	if player == null or weapon == null:
		return {}
	var a: float = option.amount
	var skills := player.get_node_or_null("Skills")
	var melee: bool = weapon.has_method("is_melee") and weapon.is_melee()
	match option.id:
		"damage":
			return {"label": "Dégâts", "before": _n(weapon.damage), "after": _n(weapon.damage + a)}
		"fire_rate":
			var fi: float = weapon.fire_interval
			return {"label": "Coups par seconde" if melee else "Tirs par seconde",
				"before": _n(1.0 / fi, 2), "after": _n(1.0 / maxf(fi * (1.0 - a / 100.0), 0.06), 2)}
		"multishot":
			if melee:
				var arc0: float = preload("res://scripts/auto_weapon.gd").SWORD_ARC.get(weapon.style, 150.0) + 45.0 * (weapon.projectile_count - 1)
				return {"label": "Arc du coup", "before": "%d°" % mini(int(arc0), 360),
					"after": "%d°" % mini(int(arc0 + 45.0 * a), 360)}
			return {"label": "Projectiles", "before": str(weapon.projectile_count), "after": str(weapon.projectile_count + int(a))}
		"pierce":
			if melee:
				return {"label": "Allonge de la lame", "before": _n(weapon._sword_reach()) + " m",
					"after": _n(weapon.attack_range * (1.0 + 0.15 * (weapon.pierce + int(a)))) + " m"}
			return {"label": "Ennemis traversés", "before": str(weapon.pierce), "after": str(weapon.pierce + int(a))}
		"ferocity":
			return {"label": "Dégâts", "before": _n(weapon.damage), "after": _n(weapon.damage * (1.0 + a / 100.0))}
		"crit_power":
			return {"label": "Dégâts critiques", "before": "x" + _n(weapon.crit_mult, 2), "after": "x" + _n(weapon.crit_mult + a / 100.0, 2)}
		"range":
			return {"label": "Portée", "before": _n(weapon.attack_range) + " m", "after": _n(weapon.attack_range * (1.0 + a / 100.0)) + " m"}
		"speed":
			return {"label": "Vitesse", "before": _n(player.move_speed) + " m/s", "after": _n(player.move_speed * (1.0 + a / 100.0)) + " m/s"}
		"max_health":
			return {"label": "PV max", "before": _n(player.max_health), "after": _n(player.max_health + a)}
		"regen":
			var r0: float = player.health_regen
			return {"label": "Régénération", "before": _n(r0) + " PV/s", "after": _n(r0 + a) + " PV/s"}
		"magnet":
			return {"label": "Rayon de ramassage", "before": _n(player.pickup_radius) + " m", "after": _n(player.pickup_radius * (1.0 + a / 100.0)) + " m"}
		"jump":
			return {"label": "Impulsion de saut", "before": _n(player.jump_velocity), "after": _n(player.jump_velocity * (1.0 + a / 100.0))}
		"dash_distance":
			return {"label": "Distance de dash", "before": _n(player.dash_distance) + " m", "after": _n(player.dash_distance * (1.0 + a / 100.0)) + " m"}
		"dash_charges":
			return {"label": "Dashs d'affilée", "before": str(player.dash_charges), "after": str(player.dash_charges + int(a))}
		"cooldown":
			if skills and not skills.skills.is_empty():
				var c0: float = skills.max_cooldown(0)
				return {"label": "Recharge de %s" % skills.skills[0].name, "before": _n(c0) + " s", "after": _n(c0 * (1.0 - a / 100.0)) + " s"}
		"crit":
			return {"label": "Chance de critique", "before": _n(weapon.crit_chance * 100.0) + " %", "after": _n((weapon.crit_chance + a / 100.0) * 100.0) + " %"}
		"armor":
			return {"label": "Dégâts subis", "before": _n(player.armor_mult * 100.0) + " %", "after": _n(player.armor_mult * (1.0 - a / 100.0) * 100.0) + " %"}
		"xp_gain":
			return {"label": "Expérience gagnée", "before": _n(player.xp_mult * 100.0) + " %", "after": _n((player.xp_mult + a / 100.0) * 100.0) + " %"}
		"skill_power":
			if skills:
				return {"label": "Dégâts des compétences", "before": _n(skills.power_mult * 100.0) + " %", "after": _n((skills.power_mult + a / 100.0) * 100.0) + " %"}
		"leech":
			if main:
				return {"label": "PV par ennemi abattu", "before": _n(main.heal_per_kill), "after": _n(main.heal_per_kill + a)}
		"knockback":
			return {"label": "Recul", "before": _n(weapon.knockback_mult * 100.0) + " %", "after": _n(weapon.knockback_mult * (1.0 + a / 100.0) * 100.0) + " %"}
		"reroll":
			if main:
				return {"label": "Relances", "before": str(main.rerolls), "after": str(main.rerolls + int(a))}
		"skill_area":
			if skills:
				return {"label": "Zone des compétences", "before": _n(skills.area_mult * 100.0) + " %", "after": _n((skills.area_mult + a / 100.0) * 100.0) + " %"}
		"skill_echo":
			if skills:
				return {"label": "Chance d'écho", "before": _n(skills.echo_chance * 100.0) + " %", "after": _n((skills.echo_chance + a / 100.0) * 100.0) + " %"}
		"skill_heal":
			if skills:
				return {"label": "Soin par compétence", "before": _n(skills.heal_on_cast) + " PV", "after": _n(skills.heal_on_cast + a) + " PV"}
		"skill_haste":
			if skills:
				return {"label": "Cadence après compétence", "before": ("+" if skills.haste_on_cast > 0.0 else "") + _n(skills.haste_on_cast * 100.0) + " %", "after": "+" + _n((skills.haste_on_cast + a / 100.0) * 100.0) + " %"}
		"skill_flow":
			if skills:
				return {"label": "Recharge par victime", "before": ("-" if skills.flow_per_kill > 0.0 else "") + _n(skills.flow_per_kill) + " s", "after": "-" + _n(skills.flow_per_kill + a) + " s"}
	return {}
