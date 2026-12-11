extends RefCounted
## Maîtrise de classe : XP accumulée par les Cendres gagnées avec une classe.
## Débloque des skins (palier 1 et 3), un légendaire de classe (palier 4) et un titre (palier 5).

const Legendaries := preload("res://scripts/legendaries.gd")

## Seuils d'XP de maîtrise cumulée pour atteindre les paliers 1 à 5.
const THRESHOLDS := [300, 1000, 2500, 5000, 9000]

## Skins par classe : deux variantes (indices 0 et 1) avec teinte, liseré et braise.
const SKINS := {
	"knight": [
		{"name": "Acier noirci", "tint": Color(0.45, 0.45, 0.5), "rim": Color(0.7, 0.7, 0.75, 1.0), "ember": Color(0.6, 0.6, 0.7)},
		{"name": "Or des cendres", "tint": Color(0.8, 0.65, 0.3), "rim": Color(1.0, 0.85, 0.4, 1.0), "ember": Color(1.0, 0.7, 0.2)},
	],
	"ranger": [
		{"name": "Ombre moussue", "tint": Color(0.35, 0.5, 0.4), "rim": Color(0.5, 0.8, 0.6, 1.0), "ember": Color(0.4, 1.0, 0.5)},
		{"name": "Braise forestière", "tint": Color(0.6, 0.4, 0.2), "rim": Color(1.0, 0.6, 0.3, 1.0), "ember": Color(1.0, 0.5, 0.2)},
	],
	"pyro": [
		{"name": "Flammes bleues", "tint": Color(0.3, 0.4, 0.7), "rim": Color(0.6, 0.7, 1.0, 1.0), "ember": Color(0.5, 0.6, 1.0)},
		{"name": "Fournaise blanche", "tint": Color(0.9, 0.9, 0.9), "rim": Color(1.0, 1.0, 1.0, 1.0), "ember": Color(1.0, 1.0, 0.8)},
	],
	"warden": [
		{"name": "Bronze verdâtre", "tint": Color(0.5, 0.5, 0.35), "rim": Color(0.7, 0.8, 0.5, 1.0), "ember": Color(0.7, 0.9, 0.4)},
		{"name": "Granit éclairé", "tint": Color(0.6, 0.6, 0.6), "rim": Color(1.0, 0.8, 0.5, 1.0), "ember": Color(1.0, 0.8, 0.3)},
	],
	"wraith": [
		{"name": "Voile violacé", "tint": Color(0.4, 0.3, 0.5), "rim": Color(0.7, 0.5, 0.9, 1.0), "ember": Color(0.6, 0.4, 1.0)},
		{"name": "Linceul spectral", "tint": Color(0.8, 0.8, 0.9), "rim": Color(1.0, 0.8, 1.0, 1.0), "ember": Color(0.8, 0.5, 1.0)},
	],
	"revenant": [
		{"name": "Fer hanté", "tint": Color(0.35, 0.35, 0.4), "rim": Color(0.8, 0.2, 0.3, 1.0), "ember": Color(0.9, 0.2, 0.3)},
		{"name": "Sang ancien", "tint": Color(0.55, 0.25, 0.2), "rim": Color(1.0, 0.4, 0.3, 1.0), "ember": Color(1.0, 0.3, 0.2)},
	],
	"necro": [
		{"name": "Moisissure lumineuse", "tint": Color(0.4, 0.6, 0.3), "rim": Color(0.5, 1.0, 0.4, 1.0), "ember": Color(0.6, 1.0, 0.5)},
		{"name": "Os spectral", "tint": Color(0.8, 0.8, 0.7), "rim": Color(0.4, 1.0, 0.7, 1.0), "ember": Color(0.4, 1.0, 0.6)},
	],
}

## Titres du palier 5.
const TITLES := {
	"knight": "Porte-Cendre",
	"ranger": "Marcheuse de tombes",
	"pyro": "Incandescence",
	"warden": "Rempart",
	"wraith": "Évanescence",
	"revenant": "Colosse funèbre",
	"necro": "Reine des tombes",
}

## Légendaires de classe offert au palier 4 (id dans legendaries.gd).
const LEGENDARY := {
	"knight": "ember_blade",
	"ranger": "siege_crossbow",
	"pyro": "magma_heart",
	"warden": "boomerang_axe",
	"wraith": "twin_blades",
	"revenant": "thirst_greatsword",
	"necro": "phylactery",
}

## Palier de maîtrise atteint pour une XP cumulée (0 à 5).
static func tier_for(xp: int) -> int:
	var tier := 0
	for t in THRESHOLDS:
		if xp >= t:
			tier += 1
		else:
			break
	return tier

## Prochain seuil d'XP pour le palier donné, -1 si maximum.
static func next_threshold(tier: int) -> int:
	if tier < 0 or tier >= THRESHOLDS.size():
		return -1
	return THRESHOLDS[tier]

## Liste des récompenses du palier avec coche si obtenue.
static func rewards_text(class_id: String, tier: int) -> String:
	var skin1 := ""
	var skin2 := ""
	if SKINS.has(class_id):
		if SKINS[class_id].size() > 0:
			skin1 = SKINS[class_id][0].name
		if SKINS[class_id].size() > 1:
			skin2 = SKINS[class_id][1].name
	var leg_name := "légendaire"
	var leg_id: String = LEGENDARY.get(class_id, "")
	if leg_id != "":
		for entry in Legendaries.LIST:
			if entry.id == leg_id:
				leg_name = entry.name
				break
	var title: String = TITLES.get(class_id, "")
	var lines := [
		"%sCouleur : %s" % ["✓ " if tier >= 1 else "", skin1],
		"%s3e variante de compétence (bientôt)" % ("✓ " if tier >= 2 else ""),
		"%sCouleur : %s" % ["✓ " if tier >= 3 else "", skin2],
		"%sLégendaire : %s" % ["✓ " if tier >= 4 else "", leg_name],
		"%sTitre : %s" % ["✓ " if tier >= 5 else "", title],
	]
	return "\n".join(lines)
