extends RefCounted
## Plans de la Taverne 3D (propositions). Chaque plan décrit sols, murs, décor et
## zones de service ; `build(id)` le monte en blockout avec scripts/tavern_props.gd.
## Unité : le mètre (un héros fait ~1,9 m). Le nord est -Z, l'entrée au sud (+Z).
##
## Format :
##   floors : [x1, z1, x2, z2, "plank"|"stone"|"dirt"]
##   walls  : [x1, z1, x2, z2, hauteur, devant?]  (segments droits ; les vides sont
##            des passages ; « devant » = mur côté caméra, abaissé dans la vue 3/4)
##   props  : [fonction de TavernProps, x, z, rotation_y, (argument), (y)]
##   zones  : [libellé, x1, z1, x2, z2, couleur]

const P := preload("res://scripts/tavern_props.gd")

const C_BAR := Color(0.95, 0.7, 0.25)
const C_RELIC := Color(0.4, 0.8, 1.0)
const C_FORGE := Color(1.0, 0.35, 0.2)
const C_START := Color(1.0, 0.55, 0.1)
const C_HERO := Color(0.45, 0.9, 0.4)
const C_CODEX := Color(0.75, 0.5, 1.0)
const C_MULTI := Color(0.95, 0.9, 0.75)

const LAYOUTS := {
	"A": {
		"name": "A · La salle commune",
		"pitch": "Une grande salle rectangulaire : tout est visible d'un coup d'œil ; Reliquaire en alcôve, Forge dans une annexe derrière le comptoir.",
		"size": Vector2(30, 22), "center": Vector3(2, 0, -3),
		"floors": [[-11, -7, 11, 7, "plank"], [11, -3, 15, 3, "stone"], [4, -13, 11, -7, "stone"]],
		"walls": [
			[-11, -7, 6.3, -7, 4.0], [8.7, -7, 11, -7, 4.0],
			[-11, 7, -1.8, 7, 4.0, true], [1.8, 7, 11, 7, 4.0, true],
			[-11, -7, -11, 7, 4.0], [11, -7, 11, -3, 4.0], [11, 3, 11, 7, 4.0],
			[11, -3, 15, -3, 4.0], [11, 3, 15, 3, 4.0, true], [15, -3, 15, 3, 4.0],
			[4, -13, 4, -7, 4.0], [11, -13, 11, -7, 4.0], [4, -13, 11, -13, 4.0],
		],
		"props": [
			["counter", -2, -5.0, 0, 6.0], ["contract_board", 3.2, -6.4, 0],
			["fireplace", -10.4, 0, 90], ["long_table", -7.6, 0, 90],
			["table_round", -2, -0.5, 0], ["table_round", 3, 1.5, 0], ["table_round", 6.5, -2.5, 0],
			["codex_lectern", -8.6, -4.7, 0],
			["hero_stand", -9.2, 5.6, 180, "Knight"], ["hero_stand", -7.4, 5.6, 180, "Barbarian"],
			["hero_stand", -5.6, 5.6, 180, "Mage"], ["hero_stand", -3.8, 5.6, 180, "Rogue_Hooded"],
			["gear_chest", -9.9, 3.3, 90],
			["ash_portal", 0, 7.2, 180], ["braises_brazier", 3.2, 5.2, 0],
			["reliquary", 14.0, 0, -90],
			["forge", 7.5, -11, 0],
			["barrel", 9.9, 6.0, 0], ["barrel", 9.0, 6.2, 0], ["crate", 10.0, 4.9, 20],
			["barrel", 4.8, -8.2, 0], ["crate", 10.1, -8.0, 0],
			["pillar", -4.5, 2.2, 0], ["pillar", 4.5, -0.5, 0],
			["chandelier", -2, 0, 0, null, 3.3], ["chandelier", 4.5, 2.5, 0, null, 3.3],
		],
		"zones": [
			["Comptoir · Contrats · Défis", -5.6, -7, 4.6, -3.8, C_BAR],
			["Codex", -11, -7, -6.8, -3.4, C_CODEX],
			["Table des compagnons\n(multijoueur)", -11, -2.2, -6.2, 2.2, C_MULTI],
			["Héros · Coffre", -11, 2.8, -2.8, 7, C_HERO],
			["Portail des Cendres\nBraises", -2.2, 4.2, 4.6, 7.8, C_START],
			["Reliquaire", 11, -3, 15, 3, C_RELIC],
			["Forge", 4, -13, 11, -7, C_FORGE],
		],
	},
	"B": {
		"name": "B · Le foyer en croix",
		"pitch": "Une salle centrale autour d'un grand foyer, quatre ailes, une par service : on revient toujours au feu entre deux échoppes.",
		"size": Vector2(30, 28), "center": Vector3(0, 0, -0.5),
		"floors": [[-6, -6, 6, 6, "stone"], [-4, -13, 4, -6, "plank"], [-4, 6, 4, 12, "stone"],
				[6, -4, 13, 4, "stone"], [-13, -4, -6, 4, "stone"]],
		"walls": [
			[-6, -6, -4, -6, 4.5], [4, -6, 6, -6, 4.5], [-6, 6, -4, 6, 4.5, true], [4, 6, 6, 6, 4.5, true],
			[-6, -6, -6, -4, 4.5], [-6, 4, -6, 6, 4.5], [6, -6, 6, -4, 4.5], [6, 4, 6, 6, 4.5],
			[-4, -13, -4, -6, 4.0], [4, -13, 4, -6, 4.0], [-4, -13, 4, -13, 4.0],
			[-4, 6, -4, 12, 4.0], [4, 6, 4, 12, 4.0], [-4, 12, -1.8, 12, 4.0, true], [1.8, 12, 4, 12, 4.0, true],
			[6, -4, 13, -4, 4.0], [6, 4, 13, 4, 4.0, true], [13, -4, 13, 4, 4.0],
			[-13, -4, -6, -4, 4.0], [-13, 4, -6, 4, 4.0, true], [-13, -4, -13, 4, 4.0],
		],
		"props": [
			["central_hearth", 0, 0, 0],
			["table_round", -3.6, -3.6, 0], ["table_round", 3.6, -3.6, 0],
			["table_round", -3.6, 3.6, 0], ["table_round", 3.6, 3.6, 0],
			["counter", 0, -10.6, 0, 6.0], ["contract_board", -3.5, -8.2, 90],
			["barrel", 3.3, -7.0, 0], ["crate", 3.2, -8.0, 0],
			["reliquary", 12.2, 0, -90], ["codex_lectern", 8.2, -2.4, 0],
			["forge", -11.2, 0, 90], ["barrel", -7.5, -3.2, 0], ["crate", -7.2, 3.1, 0],
			["ash_portal", 0, 12.2, 180], ["braises_brazier", -2.2, 9.6, 0],
			["hero_stand", -3.2, 7.4, 90, "Knight"], ["hero_stand", -3.2, 9.8, 90, "Barbarian"],
			["hero_stand", 3.2, 7.4, -90, "Mage"], ["hero_stand", 3.2, 9.8, -90, "Rogue_Hooded"],
			["gear_chest", 2.0, 11.3, 180],
		],
		"zones": [
			["Foyer · Table des compagnons\n(multijoueur)", -6, -6, 6, 6, C_MULTI],
			["Comptoir · Contrats · Défis", -4, -13, 4, -6, C_BAR],
			["Reliquaire · Codex", 6, -4, 13, 4, C_RELIC],
			["Forge", -13, -4, -6, 4, C_FORGE],
			["Héros · Portail des Cendres\nBraises", -4, 6, 4, 12.6, C_START],
		],
	},
	"C": {
		"name": "C · La taverne et sa cour",
		"pitch": "Dedans, la chaleur (comptoir, cheminée, héros) ; dehors, une cour murée : forge en plein air, chapelle en ruine du Reliquaire, portail au fond.",
		"size": Vector2(28, 28), "center": Vector3(0, 0, 0.5),
		"floors": [[-9, -12, 9, 0, "plank"], [-11, 0, 11, 13, "dirt"], [-2, 0, 2, 13, "stone"], [7, 3, 11, 9, "stone"]],
		"walls": [
			[-9, -12, 9, -12, 4.0], [-9, -12, -9, 0, 4.0], [9, -12, 9, 0, 4.0],
			[-9, 0, -1.8, 0, 4.0, true], [1.8, 0, 9, 0, 4.0, true],
			[-11, 0, -9, 0, 1.3], [9, 0, 11, 0, 1.3],
			[-11, 0, -11, 13, 1.3], [11, 0, 11, 13, 1.3],
			[-11, 13, -2, 13, 1.3, true], [2, 13, 11, 13, 1.3, true],
		],
		"props": [
			["counter", 0, -10.0, 0, 7.0], ["contract_board", 5.6, -11.3, 0],
			["fireplace", -8.4, -6, 90], ["long_table", -5.6, -6, 90],
			["table_round", 1.5, -5.5, 0], ["table_round", 5.6, -4.5, 0],
			["codex_lectern", 7.4, -7.6, -90],
			["hero_stand", -7.8, -1.3, 180, "Knight"], ["hero_stand", -6.0, -1.3, 180, "Barbarian"],
			["hero_stand", -4.2, -1.3, 180, "Mage"], ["hero_stand", 4.2, -1.3, 180, "Rogue_Hooded"],
			["gear_chest", 6.6, -1.2, 180],
			["chandelier", 0, -5, 0, null, 3.3],
			["forge", -8.2, 5.5, 90], ["barrel", -10, 9.5, 0], ["crate", -9.8, 10.6, 15], ["barrel", -9.0, 10.3, 0],
			["reliquary", 9.6, 6, -90], ["pillar", 7.4, 3.4, 0], ["pillar", 7.4, 8.6, 0],
			["ash_portal", 0, 13.2, 180], ["braises_brazier", -2.8, 10.6, 0],
			["npc", 1.6, -10.9, 0, "tavern_keeper"], ["npc", -6.2, 6.6, 90, "blacksmith"],
			["npc", 8.0, 4.4, -90, "relic_keeper"],
		],
		"kit": [["post_lantern", -2.6, 1.6, 0, 1.0], ["post_lantern", 2.6, 1.6, 0, 1.0],
				["tree_dead_medium", 5.5, 11, 40, 1.0], ["gravestone", 9.5, 11.5, -30, 1.0],
				["fence_pillar_broken", 7.4, 6.0, 0, 1.0], ["skull", 5.0, 9.6, 0, 0.5]],
		# Échoppes de la Taverne jouable (tavern_hub.gd) : [id, x, z, rayon, invite, écran].
		"spawn": Vector3(0, 0, -4.5),
		"stations": [
			["tavernier", 1.6, -8.6, 2.0, "Le tavernier : contrats", "contracts"],
			["tableau", 5.6, -9.8, 1.6, "Tableau des défis", "challenges"],
			["codex", 6.3, -7.6, 1.6, "Livre du survivant : guide", "guide"],
			["compagnons", -5.6, -3.6, 2.2, "Table des compagnons : multijoueur", "multiplayer"],
			["heros_g", -6.0, -2.6, 2.4, "Choisir son héros", "class"],
			["heros_d", 5.3, -2.6, 2.0, "Choisir son héros et s'équiper", "class"],
			["forge", -5.0, 6.6, 2.0, "Le forgeron : forge", "forge"],
			["reliquaire", 7.0, 4.6, 2.0, "La gardienne : Reliquaire", "relic"],
			["braises", -2.8, 9.4, 1.6, "Brasero des Braises : difficulté", "braises"],
			["portail", 0.0, 11.4, 1.8, "Portail des Cendres : partir", "class"],
		],
		# Hors de la Taverne : décor visible mais inaccessible (rectangle à laisser libre).
		"exterior": Rect2(-12, -13, 24, 27),
		"zones": [
			["Comptoir · Contrats · Défis", -4.2, -12, 7, -8.6, C_BAR],
			["Cheminée · Table des compagnons\n(multijoueur)", -9, -8.4, -3.6, -3.6, C_MULTI],
			["Codex", 6.2, -8.8, 9, -6.2, C_CODEX],
			["Héros · Coffre", -9, -2.6, 7.6, 0, C_HERO],
			["Forge (plein air)", -11, 2.5, -6, 11.5, C_FORGE],
			["Reliquaire (chapelle)", 6.6, 2.6, 11, 9.4, C_RELIC],
			["Portail des Cendres\nBraises", -4.4, 9.2, 2.4, 13.6, C_START],
		],
	},
}


## Monte le plan `id`. `cutaway` abaisse les murs « devant » (vue 3/4).
## `zones` ajoute les aplats colorés et les libellés au sol (vue de plan).
static func build(id: String, cutaway := false, zones := false) -> Node3D:
	var L: Dictionary = LAYOUTS[id]
	var root := Node3D.new()
	root.name = "Taverne_" + id
	for f in L.floors:
		var w: float = f[2] - f[0]
		var d: float = f[3] - f[1]
		var fl: Node3D
		match f[4]:
			"plank": fl = P.plank_floor(w, d)
			"stone": fl = P.stone_floor(w, d)
			_: fl = P.stone_floor(w, d, Color(0.36, 0.3, 0.24))
		fl.position = Vector3(f[0] + w * 0.5, 0.0 if f[4] != "stone" else 0.01, f[1] + d * 0.5)
		root.add_child(fl)
	for wd in L.walls:
		var a := Vector2(wd[0], wd[1])
		var b := Vector2(wd[2], wd[3])
		var h: float = wd[4]
		if cutaway and wd.size() > 5 and wd[5]:
			h = minf(h, 1.0)
		var wall := P.wall(a.distance_to(b) + 0.4, h)
		var mid := (a + b) * 0.5
		var y_off := 0.012 if absf(a.x - b.x) < 0.001 else 0.0
		wall.position = Vector3(mid.x, y_off, mid.y)
		wall.rotation.y = -(b - a).angle()
		wall.set_meta("wall", true)
		wall.set_meta("wall_h", h)
		root.add_child(wall)
	for p in L.props:
		var n := P.make(p[0], p[4] if p.size() > 4 else null)
		n.position = Vector3(p[1], p[5] if p.size() > 5 else 0.0, p[2])
		n.rotation_degrees.y = p[3]
		root.add_child(n)
	for k in L.get("kit", []):
		P.kit(root, k[0], Vector3(k[1], 0, k[2]), k[4], k[3])
	if L.has("exterior") and not zones:
		root.add_child(exterior(L.exterior))
	if zones:
		for z in L.zones:
			_zone(root, z)
	return root


static func _zone(root: Node3D, z: Array) -> void:
	var c: Color = z[5]
	var w: float = z[3] - z[1]
	var d: float = z[4] - z[2]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(c, 0.28)
	m.no_depth_test = true
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(w, d)
	mi.mesh = q
	mi.material_override = m
	mi.position = Vector3(z[1] + w * 0.5, 6.0, z[2] + d * 0.5)
	root.add_child(mi)
	# Bordure.
	var bm := m.duplicate()
	bm.albedo_color = Color(c, 0.95)
	for e in [[Vector2(w, 0.12), Vector3(0, 0, -d * 0.5)], [Vector2(w, 0.12), Vector3(0, 0, d * 0.5)],
			[Vector2(0.12, d), Vector3(-w * 0.5, 0, 0)], [Vector2(0.12, d), Vector3(w * 0.5, 0, 0)]]:
		var bi := MeshInstance3D.new()
		var bq := PlaneMesh.new()
		bq.size = e[0]
		bi.mesh = bq
		bi.material_override = bm
		bi.position = mi.position + e[1] + Vector3(0, 0.01, 0)
		root.add_child(bi)
	var lab := Label3D.new()
	lab.text = z[0]
	lab.font_size = 64
	lab.pixel_size = 0.008
	lab.outline_size = 18
	lab.modulate = Color(1, 1, 1)
	lab.outline_modulate = Color(0, 0, 0, 0.9)
	lab.no_depth_test = true
	lab.rotation_degrees = Vector3(-90, 0, 0)
	lab.position = mi.position + Vector3(0, 0.5, 0)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(lab)


## Alentours de la Taverne, autour du rectangle `keep` (x, z) : sol, route vers le sud,
## maisons en ruine, arbres morts, tombes, collines au loin. Rien n'y est accessible
## (marqué « walkable » pour que tavern_hub.gd n'en fasse pas d'obstacles). Une
## soixantaine d'objets, des modèles partagés et peu de lumières : peu coûteux.
static func exterior(keep: Rect2) -> Node3D:
	var n := Node3D.new()
	n.name = "Exterieur"
	n.set_meta("walkable", true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var ground := PlaneMesh.new()
	ground.size = Vector2(180, 180)
	var gi := MeshInstance3D.new()
	gi.mesh = ground
	gi.material_override = P.mat(Color(0.36, 0.31, 0.26))
	gi.position = Vector3(keep.get_center().x, -0.03, keep.get_center().y)
	n.add_child(gi)
	# Route du portail vers le sud, bordée de lanternes et de clôtures.
	var road_start := keep.end.y
	P.box(n, Vector3(4.0, 0.06, 70.0), Vector3(0, -0.01, road_start + 35.0), P.STONE_DARK)
	for i in 5:
		var z := road_start + 4.0 + i * 9.0
		P.kit(n, "post_lantern", Vector3(-3.0, 0, z), 1.0, 0)
		P.kit(n, "fence", Vector3(3.2, 0, z), 1.0, 90)
		P.kit(n, "fence_broken" if i % 2 else "fence", Vector3(-3.4, 0, z + 4.0), 1.0, 90)
	# Maisons en ruine (quelques fenêtres encore éclairées).
	var houses := [[-24, 0, 20], [-20, 22, -10], [22, 20, 15], [26, -4, -25], [-6, -26, 5], [14, -24, 40], [-30, -20, 60]]
	for h in houses:
		var house := ruined_house(rng, int(h[0]) % 3 == 0)
		house.position = Vector3(h[0], 0, h[1])
		house.rotation_degrees.y = h[2]
		n.add_child(house)
	# Arbres morts, tombes, rochers : semés hors du rectangle libre et de la route.
	var kinds := [["tree_dead_large", 1.2], ["tree_dead_medium", 1.2], ["tree_dead_small", 1.2],
			["tree_dead_large_decorated", 1.2], ["gravestone", 1.0], ["grave_A_destroyed", 1.0],
			["gravemarker_A", 1.0], ["gravemarker_B", 1.0]]
	var placed := 0
	var tries := 0
	while placed < 46 and tries < 400:
		tries += 1
		var p := Vector2(rng.randf_range(-40, 40), rng.randf_range(-38, 45)) + keep.get_center()
		if keep.grow(1.5).has_point(p) or (absf(p.x) < 5.0 and p.y > keep.end.y - 1.0):
			continue
		var k: Array = kinds[rng.randi() % kinds.size()]
		P.kit(n, k[0], Vector3(p.x, 0, p.y), k[1] * rng.randf_range(0.8, 1.3), rng.randf_range(0, 360), "wood" if String(k[0]).begins_with("tree") else "prop")
		placed += 1
	for i in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(16, 36)
		var p := keep.get_center() + Vector2(cos(a), sin(a)) * r
		if keep.grow(1.5).has_point(p) or (absf(p.x) < 5.0 and p.y > keep.end.y - 1.0):
			continue
		var rock := P.ball(n, rng.randf_range(0.5, 1.4), Vector3(p.x, 0, p.y), P.STONE_DARK)
		rock.scale = Vector3(1.3, 0.6, 1.0)
		rock.rotation_degrees.y = rng.randf_range(0, 360)
	# Collines et grands rochers au loin, qui ferment l'horizon.
	for i in 16:
		var a := i * TAU / 16.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(58, 72)
		var hill := P.ball(n, rng.randf_range(12, 20), Vector3(cos(a) * r + keep.get_center().x, -4.0, sin(a) * r + keep.get_center().y), Color(0.24, 0.22, 0.22))
		hill.scale = Vector3(1.6, rng.randf_range(0.45, 0.8), 1.2)
	return n


## Maison effondrée : murs de pierre ébréchés, poutres, toit à moitié tombé.
static func ruined_house(rng: RandomNumberGenerator, lit := false) -> Node3D:
	var n := Node3D.new()
	n.name = "Ruine"
	var w := rng.randf_range(5.0, 7.0)
	var d := rng.randf_range(4.0, 5.5)
	var hs := [rng.randf_range(1.2, 3.2), rng.randf_range(2.4, 3.4), rng.randf_range(0.6, 2.0), rng.randf_range(2.0, 3.4)]
	P.box(n, Vector3(w, hs[0], 0.5), Vector3(0, hs[0] * 0.5, -d * 0.5), P.STONE)
	P.box(n, Vector3(w * 0.55, hs[2], 0.5), Vector3(-w * 0.22, hs[2] * 0.5, d * 0.5), P.STONE)
	P.box(n, Vector3(0.5, hs[1], d), Vector3(-w * 0.5, hs[1] * 0.5, 0), P.STONE_DARK)
	P.box(n, Vector3(0.5, hs[3], d), Vector3(w * 0.5, hs[3] * 0.5, 0), P.STONE)
	# Pignon et toit effondré en biais.
	P.cyl(n, 0.0, w * 0.45, 2.0, Vector3(0, hs[1] + 1.0, -d * 0.5 + 0.2), P.STONE_DARK, 3, Vector3(90, 0, 0)).scale = Vector3(1, 0.15, 1)
	P.box(n, Vector3(w * 0.6, 0.18, d * 0.75), Vector3(w * 0.15, 1.2, 0), P.WOOD_DARK, Vector3(0, 0, -24))
	for i in 3:
		P.box(n, Vector3(0.2, 0.2, d * 1.1), Vector3(-w * 0.3 + i * w * 0.3, hs[1] * 0.8 - i * 0.6, 0), P.WOOD_DARK, Vector3(rng.randf_range(-15, 15), 0, rng.randf_range(-20, 20)))
	# Gravats.
	for i in 4:
		P.box(n, Vector3.ONE * rng.randf_range(0.3, 0.6), Vector3(rng.randf_range(-w, w) * 0.5, 0.15, rng.randf_range(-d, d) * 0.6), P.STONE_DARK, Vector3(rng.randf_range(0, 40), rng.randf_range(0, 90), 0))
	if lit:
		P.box(n, Vector3(0.6, 0.6, 0.1), Vector3(w * 0.15, 1.6, -d * 0.5 + 0.28), Color(1, 0.6, 0.25), Vector3.ZERO, Color(1.0, 0.55, 0.2, 1.0))
		P.light(n, Vector3(w * 0.15, 1.6, -d * 0.5 + 1.0), Color(1.0, 0.55, 0.25), 1.5, 5.0)
	return n
