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

## value : effet au rang Bronze. int = nombre entier (Argent arrondi en dessous).
## pct = pourcentage. desc : %s reçoit la valeur après multiplication.
const LIST := [
	{"id": "damage", "name": "Puissance", "desc": "+%s dégât par projectile", "value": 1.0, "kind": "flat", "max": 10},
	{"id": "fire_rate", "name": "Cadence", "desc": "Tire %s plus vite", "value": 15.0, "kind": "pct", "max": 8},
	{"id": "multishot", "name": "Salve", "desc": "+%s projectile par tir", "value": 1.0, "kind": "int", "max": 5},
	{"id": "pierce", "name": "Perforation", "desc": "Les projectiles traversent +%s ennemi", "value": 1.0, "kind": "int", "max": 4},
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
		"desc": "Dégâts x1,6, cadence +40 %, +2 projectiles par tir"},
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


static func diamond_chance(_level := 1) -> float:
	return DIAMOND_CHANCE


## Propose `count` améliorations différentes, chacune avec sa rareté.
static func pick(count: int, levels: Dictionary, level := 1) -> Array:
	var available := LIST.filter(func(u): return levels.get(u.id, 0) < u.max)
	available.shuffle()
	var diamonds := DIAMONDS.filter(func(d): return not levels.has(d.id))
	diamonds.shuffle()
	var result := []
	for i in count:
		if not diamonds.is_empty() and (randf() < diamond_chance(level) or available.is_empty()):
			result.append(make_diamond(diamonds.pop_back()))
		elif not available.is_empty():
			result.append(make(available.pop_back(), roll_rarity(level)))
	return result


## Rareté tirée au hasard, avec les mêmes chances à tous les niveaux.
static func roll_rarity(_level := 1) -> Dictionary:
	var total := 0.0
	for r in RARITIES:
		total += r.weight
	var roll := randf() * total
	for r in RARITIES:
		roll -= r.weight
		if roll <= 0.0:
			return r
	return RARITIES[0]


## Construit une proposition : définition + rareté + valeur finale.
static func make(u: Dictionary, rarity: Dictionary) -> Dictionary:
	var amount: float = u.value * rarity.mult
	if u.kind == "int":
		amount = maxf(1.0, floorf(amount))
	return {
		"id": u.id, "name": u.name, "desc": u.desc % _format(amount, u.kind),
		"amount": amount, "rarity": rarity.id, "rarity_name": rarity.name,
		"color": rarity.color, "diamond": false,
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
			weapon.damage *= 1.6
			weapon.fire_interval = maxf(weapon.fire_interval / 1.4, 0.06)
			weapon.projectile_count += 2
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


## Textes des améliorations d'arme pour l'épée du chevalier (même effet, autres mots).
const SWORD_TEXT := {
	"damage": ["Tranchant", "+%s dégât par coup d'épée"],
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
