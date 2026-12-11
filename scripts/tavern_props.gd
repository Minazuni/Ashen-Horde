extends RefCounted
## Décor de la Taverne en blockout : chaque fonction rend un Node3D posé au sol
## (origine au pied, face vers +Z). Formes simples, trapues et à facettes
## (cylindres à 8 côtés), couleurs à plat passées par l'habillage sombre du jeu
## (shaders/dark_model.gdshader), comme les modèles KayKit. Les textures viendront
## plus tard : ces volumes servent à valider tailles, silhouettes et agencement.

const ModelStyle := preload("res://scripts/model_style.gd")
const KIT := "res://assets/models/kaykit/halloween/%s.gltf"
const ADV := "res://assets/models/kaykit/adventurers/%s"

# Palette (avant assombrissement par le shader).
const WOOD := Color(0.62, 0.42, 0.26)
const WOOD_DARK := Color(0.42, 0.28, 0.18)
const WOOD_PALE := Color(0.75, 0.58, 0.4)
const STONE := Color(0.62, 0.61, 0.6)
const STONE_DARK := Color(0.42, 0.42, 0.45)
const IRON := Color(0.3, 0.31, 0.34)
const BONE := Color(0.9, 0.86, 0.74)
const PARCH := Color(0.92, 0.82, 0.6)
const CLOTH := Color(0.55, 0.14, 0.12)
const CLOTH_BLUE := Color(0.18, 0.24, 0.42)
const GOLD := Color(0.95, 0.72, 0.3)
const EMBER := Color(1.0, 0.45, 0.12)
const SPIRIT := Color(0.45, 0.85, 1.0)
const GLASS := Color(0.55, 0.8, 0.85)

static var _mats := {}


# ---------- briques ----------

static func mat(color: Color, glow := Color(0, 0, 0, 0)) -> ShaderMaterial:
	return ModelStyle.material_for(null, {"tint": color, "desaturate": 0.2, "darken": 0.85,
			"grime": 0.45, "roughness": 0.95, "emission": glow})


static func _add(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, rot := Vector3.ZERO, glow := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat(color, glow)
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	return mi


## Pavé de taille `size` dont le centre est en `pos`.
static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO, glow := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return _add(parent, m, color, pos, rot, glow)


## Cylindre à facettes (8 côtés par défaut), centre en `pos`.
static func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, color: Color, sides := 8, rot := Vector3.ZERO, glow := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r_top
	m.bottom_radius = r_bot
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return _add(parent, m, color, pos, rot, glow)


static func ball(parent: Node3D, r: float, pos: Vector3, color: Color, glow := Color(0, 0, 0, 0)) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 8
	m.rings = 4
	return _add(parent, m, color, pos, Vector3.ZERO, glow)


static func light(parent: Node3D, pos: Vector3, color: Color, energy := 2.0, rng := 6.0) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	parent.add_child(l)
	return l


## Pièce du kit KayKit (bougies, lanternes...) habillée comme le reste.
static func kit(parent: Node3D, name: String, pos: Vector3, scale := 1.0, rot_y := 0.0, style := "prop") -> Node3D:
	var scene := load(KIT % name) as PackedScene
	if scene == null:
		return null
	var n: Node3D = scene.instantiate()
	n.position = pos
	n.scale = Vector3.ONE * scale
	n.rotation_degrees.y = rot_y
	ModelStyle.apply(n, style)
	parent.add_child(n)
	return n


static func _root(name: String) -> Node3D:
	var n := Node3D.new()
	n.name = name
	return n


# ---------- mobilier ----------

static func barrel(lying := false) -> Node3D:
	var n := _root("Tonneau")
	var body := Node3D.new()
	n.add_child(body)
	cyl(body, 0.38, 0.38, 0.95, Vector3(0, 0.475, 0), WOOD)
	cyl(body, 0.44, 0.44, 0.55, Vector3(0, 0.475, 0), WOOD)
	for y in [0.12, 0.83]:
		cyl(body, 0.42, 0.42, 0.07, Vector3(0, y, 0), IRON)
	if lying:
		body.rotation_degrees = Vector3(90, 0, 0)
		body.position = Vector3(0, 0.44, 0.475)
	return n


static func crate() -> Node3D:
	var n := _root("Caisse")
	box(n, Vector3(0.8, 0.7, 0.8), Vector3(0, 0.35, 0), WOOD_PALE)
	for s in [-1, 1]:
		box(n, Vector3(0.84, 0.1, 0.84), Vector3(0, 0.35 + s * 0.28, 0), WOOD_DARK)
	box(n, Vector3(0.1, 0.9, 0.84), Vector3(0, 0.35, 0), WOOD_DARK, Vector3(0, 0, 45))
	return n


static func stool() -> Node3D:
	var n := _root("Tabouret")
	cyl(n, 0.26, 0.26, 0.1, Vector3(0, 0.55, 0), WOOD)
	for a in 3:
		var ang := a * TAU / 3.0
		box(n, Vector3(0.08, 0.55, 0.08), Vector3(cos(ang) * 0.16, 0.26, sin(ang) * 0.16), WOOD_DARK)
	return n


static func table_round(with_stools := true) -> Node3D:
	var n := _root("Table")
	cyl(n, 0.85, 0.85, 0.12, Vector3(0, 0.82, 0), WOOD)
	cyl(n, 0.14, 0.2, 0.78, Vector3(0, 0.4, 0), WOOD_DARK)
	cyl(n, 0.45, 0.5, 0.08, Vector3(0, 0.04, 0), WOOD_DARK)
	# Chopes et une bougie.
	cyl(n, 0.09, 0.08, 0.18, Vector3(0.3, 0.97, 0.15), WOOD_PALE)
	cyl(n, 0.09, 0.08, 0.18, Vector3(-0.25, 0.97, -0.3), WOOD_PALE)
	kit(n, "candle_melted", Vector3(0, 0.88, 0), 0.8)
	if with_stools:
		for a in 4:
			var ang := a * TAU / 4.0 + 0.4
			var s := stool()
			s.position = Vector3(cos(ang) * 1.25, 0, sin(ang) * 1.25)
			n.add_child(s)
	return n


static func long_table() -> Node3D:
	var n := _root("TableLongue")
	box(n, Vector3(3.2, 0.12, 1.1), Vector3(0, 0.82, 0), WOOD)
	for x in [-1.3, 1.3]:
		box(n, Vector3(0.14, 0.76, 0.9), Vector3(x, 0.4, 0), WOOD_DARK)
	for z in [-0.95, 0.95]:
		box(n, Vector3(3.0, 0.1, 0.4), Vector3(0, 0.48, z), WOOD)
		for x in [-1.2, 1.2]:
			box(n, Vector3(0.1, 0.45, 0.3), Vector3(x, 0.22, z), WOOD_DARK)
	for x in [-0.9, 0.2, 1.0]:
		cyl(n, 0.09, 0.08, 0.18, Vector3(x, 0.97, randf_range(-0.25, 0.25)), WOOD_PALE)
	box(n, Vector3(0.6, 0.08, 0.35), Vector3(-0.3, 0.92, 0.1), WOOD_PALE)  # planche à pain
	ball(n, 0.16, Vector3(-0.3, 1.02, 0.1), Color(0.7, 0.5, 0.3))
	return n


static func shelf(width := 2.4) -> Node3D:
	var n := _root("Etagere")
	for x in [-width * 0.5, width * 0.5]:
		box(n, Vector3(0.12, 2.4, 0.45), Vector3(x, 1.2, 0), WOOD_DARK)
	for y in [0.5, 1.2, 1.9, 2.4]:
		box(n, Vector3(width, 0.08, 0.45), Vector3(0, y, 0), WOOD)
	# Bouteilles et pots.
	var cols := [Color(0.25, 0.45, 0.3), Color(0.5, 0.25, 0.2), Color(0.3, 0.3, 0.5), BONE]
	var k := 0
	for y in [0.5, 1.2, 1.9]:
		var x := -width * 0.5 + 0.25
		while x < width * 0.5 - 0.2:
			var c: Color = cols[k % cols.size()]
			if k % 3 == 2:
				cyl(n, 0.13, 0.15, 0.28, Vector3(x, y + 0.18, 0), c)
			else:
				cyl(n, 0.08, 0.09, 0.32, Vector3(x, y + 0.2, 0), c, 6)
				cyl(n, 0.03, 0.03, 0.12, Vector3(x, y + 0.42, 0), c, 6)
			x += 0.3
			k += 1
	return n


## Comptoir du tavernier (le joueur se tient côté +Z), long de `length`.
static func counter(length := 6.0) -> Node3D:
	var n := _root("Comptoir")
	box(n, Vector3(length, 1.0, 0.9), Vector3(0, 0.5, 0), WOOD_DARK)
	box(n, Vector3(length + 0.2, 0.14, 1.1), Vector3(0, 1.07, 0.05), WOOD)
	var x := -length * 0.5 + 0.5
	while x < length * 0.5:
		box(n, Vector3(0.12, 0.9, 0.06), Vector3(x, 0.5, 0.47), WOOD)
		x += 1.0
	box(n, Vector3(length, 0.12, 0.08), Vector3(0, 0.12, 0.48), IRON)
	# Chopes, bougie, cloche des contrats.
	for i in 4:
		cyl(n, 0.09, 0.08, 0.18, Vector3(-length * 0.35 + i * 0.35, 1.23, 0.1), WOOD_PALE)
	kit(n, "candle_triple", Vector3(length * 0.3, 1.14, 0.1), 0.9)
	cyl(n, 0.06, 0.16, 0.18, Vector3(length * 0.42, 1.25, 0.2), GOLD)
	# Derrière : tonneaux couchés sur un ratelier et étagère.
	for i in 3:
		var b := barrel(true)
		b.position = Vector3(-length * 0.5 + 0.8 + i * 1.0, 0.3, -1.6)
		b.rotation_degrees.y = 0
		n.add_child(b)
	box(n, Vector3(3.2, 0.3, 1.0), Vector3(-length * 0.5 + 1.8, 0.15, -1.15), WOOD_DARK)
	var sh := shelf(length * 0.45)
	sh.position = Vector3(length * 0.25, 0, -1.6)
	n.add_child(sh)
	return n


## Tableau des contrats : panneau couvert, trois parchemins épinglés.
static func contract_board() -> Node3D:
	var n := _root("TableauContrats")
	for x in [-1.1, 1.1]:
		box(n, Vector3(0.18, 2.7, 0.18), Vector3(x, 1.35, 0), WOOD_DARK)
	box(n, Vector3(2.1, 1.4, 0.12), Vector3(0, 1.6, 0), WOOD)
	box(n, Vector3(2.6, 0.12, 0.7), Vector3(0, 2.75, 0.1), WOOD_DARK, Vector3(-20, 0, 0))
	for i in 3:
		var px := -0.62 + i * 0.62
		box(n, Vector3(0.48, 0.66, 0.03), Vector3(px, 1.6 + (0.06 if i == 1 else -0.04), 0.08), PARCH, Vector3(0, 0, (i - 1) * 5.0))
		ball(n, 0.04, Vector3(px, 1.9, 0.11), CLOTH)
	# Panonceau et lanterne.
	box(n, Vector3(1.2, 0.3, 0.06), Vector3(0, 0.62, 0.02), WOOD_PALE)
	kit(n, "lantern_hanging", Vector3(1.25, 2.55, 0.2), 0.7)
	return n


## Cheminée de pierre, feu allumé.
static func fireplace() -> Node3D:
	var n := _root("Cheminee")
	box(n, Vector3(3.0, 1.6, 1.1), Vector3(0, 0.8, 0), STONE)
	box(n, Vector3(1.8, 1.05, 0.9), Vector3(0, 0.55, 0.25), Color(0.08, 0.07, 0.07))  # âtre
	box(n, Vector3(3.3, 0.22, 1.3), Vector3(0, 1.7, 0.05), WOOD_DARK)  # manteau
	box(n, Vector3(2.2, 2.6, 0.9), Vector3(0, 3.1, -0.1), STONE)  # conduit
	box(n, Vector3(3.4, 0.25, 1.4), Vector3(0, 0.12, 0.1), STONE_DARK)
	for x in [-0.35, 0.0, 0.35]:
		cyl(n, 0.09, 0.09, 0.9, Vector3(x * 0.6, 0.25, 0.3), WOOD_DARK, 6, Vector3(0, x * 120.0, 90))
	ball(n, 0.32, Vector3(0, 0.45, 0.35), EMBER, Color(1.0, 0.45, 0.1, 1.0)).scale = Vector3(1.4, 0.9, 0.8)
	ball(n, 0.2, Vector3(0.1, 0.75, 0.35), Color(1, 0.75, 0.3), Color(1.0, 0.7, 0.2, 1.0))
	# Crâne et chandelles sur le manteau, trophée au-dessus.
	kit(n, "skull_candle", Vector3(-1.1, 1.81, 0.1), 0.8)
	kit(n, "candle_thin", Vector3(1.1, 1.81, 0.1), 0.8)
	box(n, Vector3(1.0, 0.7, 0.08), Vector3(0, 2.6, 0.38), WOOD)
	kit(n, "skull", Vector3(0, 2.4, 0.45), 0.55)
	light(n, Vector3(0, 0.9, 1.2), Color(1.0, 0.55, 0.25), 3.0, 8.0)
	return n


## Reliquaire des bénédictions : autel de pierre, châsse de verre aux reliques
## qui luit d'une lumière spectrale, bougies et bannières.
static func reliquary() -> Node3D:
	var n := _root("Reliquaire")
	box(n, Vector3(3.2, 0.25, 2.0), Vector3(0, 0.125, 0), STONE_DARK)  # marche
	box(n, Vector3(2.2, 1.0, 1.0), Vector3(0, 0.75, -0.2), STONE)
	box(n, Vector3(2.4, 0.15, 1.15), Vector3(0, 1.32, -0.2), STONE_DARK)
	box(n, Vector3(2.0, 0.06, 1.18), Vector3(0, 1.2, -0.18), CLOTH)  # nappe
	# Châsse : socle doré, cage de verre, relique au centre.
	box(n, Vector3(1.0, 0.18, 0.6), Vector3(0, 1.49, -0.2), GOLD)
	box(n, Vector3(0.9, 0.7, 0.5), Vector3(0, 1.93, -0.2), GLASS, Vector3.ZERO, Color(0.45, 0.85, 1.0, 0.25))
	cyl(n, 0.0, 0.52, 0.35, Vector3(0, 2.45, -0.2), GOLD, 4, Vector3(0, 45, 0))
	ball(n, 0.16, Vector3(0, 1.95, -0.2), SPIRIT, Color(0.45, 0.85, 1.0, 1.0))
	for x in [-0.45, 0.45]:
		box(n, Vector3(0.06, 0.75, 0.06), Vector3(x, 1.93, 0.05), GOLD)
	# Bougies et ossements offerts.
	kit(n, "candle_triple", Vector3(-0.85, 1.4, 0.0), 0.9)
	kit(n, "candle_triple", Vector3(0.85, 1.4, 0.0), 0.9)
	kit(n, "skull", Vector3(-1.3, 0.25, 0.6), 0.45, 30)
	kit(n, "bone_A", Vector3(1.2, 0.25, 0.7), 0.9, 70)
	# Deux bannières.
	for x in [-1.5, 1.5]:
		box(n, Vector3(0.12, 3.4, 0.12), Vector3(x, 1.7, -0.9), WOOD_DARK)
		box(n, Vector3(0.7, 0.08, 0.08), Vector3(x, 3.3, -0.85), WOOD_DARK)
		box(n, Vector3(0.62, 1.5, 0.04), Vector3(x, 2.5, -0.82), CLOTH_BLUE)
		cyl(n, 0.0, 0.31, 0.3, Vector3(x, 1.6, -0.82), CLOTH_BLUE, 3, Vector3(180, 90, 0))
	light(n, Vector3(0, 2.0, 0.5), SPIRIT, 2.5, 6.0)
	return n


## Forge : foyer de pierre aux braises, hotte, soufflet, enclume, bac de trempe,
## ratelier d'armes.
static func forge() -> Node3D:
	var n := _root("Forge")
	box(n, Vector3(2.0, 0.9, 1.6), Vector3(0, 0.45, -0.4), STONE)
	box(n, Vector3(1.4, 0.12, 1.0), Vector3(0, 0.92, -0.3), Color(0.1, 0.08, 0.07))
	for i in 7:
		ball(n, 0.13, Vector3(randf_range(-0.5, 0.5), 0.98, randf_range(-0.6, 0.0)), EMBER, Color(1.0, 0.35, 0.05, 1.0))
	# Hotte en pyramide tronquée et conduit.
	cyl(n, 0.45, 1.25, 1.1, Vector3(0, 2.6, -0.4), STONE_DARK, 4, Vector3(0, 45, 0))
	box(n, Vector3(0.75, 2.0, 0.75), Vector3(0, 4.1, -0.4), STONE_DARK)
	for x in [-0.85, 0.85]:
		box(n, Vector3(0.2, 1.3, 0.2), Vector3(x, 1.55, 0.25), WOOD_DARK)
	# Soufflet.
	box(n, Vector3(0.5, 0.2, 0.9), Vector3(-1.35, 0.95, -0.2), CLOTH, Vector3(0, 0, 12))
	box(n, Vector3(0.3, 0.7, 0.3), Vector3(-1.35, 0.4, -0.2), WOOD_DARK)
	# Enclume sur sa souche.
	var anvil := Node3D.new()
	anvil.position = Vector3(1.0, 0, 1.3)
	anvil.rotation_degrees.y = -20
	n.add_child(anvil)
	cyl(anvil, 0.38, 0.45, 0.6, Vector3(0, 0.3, 0), WOOD_DARK)
	box(anvil, Vector3(0.35, 0.3, 0.3), Vector3(0, 0.75, 0), IRON)
	box(anvil, Vector3(0.9, 0.22, 0.38), Vector3(0, 1.0, 0), IRON)
	cyl(anvil, 0.0, 0.15, 0.4, Vector3(0.62, 1.0, 0), IRON, 6, Vector3(0, 0, 90))
	box(anvil, Vector3(0.12, 0.12, 0.6), Vector3(-0.1, 1.17, 0), WOOD, Vector3(0, 20, 0))  # marteau
	box(anvil, Vector3(0.24, 0.16, 0.14), Vector3(-0.1, 1.17, 0.3), IRON, Vector3(0, 20, 0))
	# Bac de trempe.
	box(n, Vector3(1.0, 0.55, 0.6), Vector3(-1.1, 0.28, 1.3), WOOD)
	box(n, Vector3(0.86, 0.05, 0.46), Vector3(-1.1, 0.53, 1.3), Color(0.15, 0.2, 0.25))
	# Ratelier d'armes derrière.
	var rack := Node3D.new()
	rack.position = Vector3(2.0, 0, -0.6)
	rack.rotation_degrees.y = -90
	n.add_child(rack)
	box(rack, Vector3(1.6, 0.12, 0.3), Vector3(0, 0.3, 0), WOOD_DARK)
	box(rack, Vector3(1.6, 0.12, 0.12), Vector3(0, 1.4, -0.1), WOOD_DARK)
	for x in [-0.75, 0.75]:
		box(rack, Vector3(0.12, 1.6, 0.12), Vector3(x, 0.8, -0.1), WOOD_DARK)
	for w in [["sword_2handed.gltf", -0.45], ["axe_2handed.gltf", 0.05], ["sword_1handed.gltf", 0.45]]:
		var sc := load(ADV % w[0]) as PackedScene
		if sc:
			var wn: Node3D = sc.instantiate()
			wn.position = Vector3(w[1], 0.4, 0.02)
			wn.rotation_degrees = Vector3(0, 90, 0)
			wn.scale = Vector3.ONE * 0.8
			ModelStyle.apply(wn, "prop")
			rack.add_child(wn)
	light(n, Vector3(0, 1.6, 0.6), Color(1.0, 0.5, 0.2), 3.0, 7.0)
	return n


## Portail des Cendres : arche de pierre, voile de cendre incandescente.
## Le traverser lance une partie (choix du héros et de la carte).
static func ash_portal() -> Node3D:
	var n := _root("PortailCendres")
	box(n, Vector3(4.2, 0.3, 1.6), Vector3(0, 0.15, 0), STONE_DARK)
	for x in [-1.6, 1.6]:
		box(n, Vector3(0.7, 3.4, 0.9), Vector3(x, 1.85, 0), STONE)
		box(n, Vector3(0.9, 0.35, 1.1), Vector3(x, 0.47, 0), STONE_DARK)
		kit(n, "skull_candle", Vector3(x, 3.55, 0.0), 0.9)
	# Arc en claveaux.
	for i in 7:
		var a := PI * (i + 0.5) / 7.0
		box(n, Vector3(0.55, 0.6, 0.9), Vector3(cos(a) * 1.6, 3.55 + sin(a) * 1.0, 0), STONE, Vector3(0, 0, rad_to_deg(a) - 90.0))
	# Voile.
	var veil := QuadMesh.new()
	veil.size = Vector2(2.5, 3.7)
	var vm := StandardMaterial3D.new()
	vm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vm.cull_mode = BaseMaterial3D.CULL_DISABLED
	vm.albedo_color = Color(1.0, 0.45, 0.15, 0.55)
	var mi := MeshInstance3D.new()
	mi.mesh = veil
	mi.material_override = vm
	mi.position = Vector3(0, 2.15, 0)
	n.add_child(mi)
	light(n, Vector3(0, 2.0, 1.0), Color(1.0, 0.5, 0.2), 3.0, 8.0)
	return n


## Brasero des Braises : la difficulté. Une coupe de fer à cinq braises.
static func braises_brazier() -> Node3D:
	var n := _root("BraseroBraises")
	for a in 3:
		var ang := a * TAU / 3.0
		box(n, Vector3(0.1, 1.2, 0.1), Vector3(cos(ang) * 0.35, 0.55, sin(ang) * 0.35), IRON, Vector3(sin(ang) * 15.0, 0, -cos(ang) * 15.0))
	cyl(n, 0.7, 0.35, 0.4, Vector3(0, 1.25, 0), IRON)
	for i in 5:
		var ang := i * TAU / 5.0
		ball(n, 0.15, Vector3(cos(ang) * 0.35, 1.48, sin(ang) * 0.35), EMBER, Color(1.0, 0.35, 0.05, 1.0))
	ball(n, 0.22, Vector3(0, 1.55, 0), Color(1, 0.7, 0.3), Color(1.0, 0.6, 0.2, 1.0))
	light(n, Vector3(0, 2.0, 0), EMBER, 2.5, 6.0)
	return n


## Mannequin d'un héros (choix de la classe) : un des quatre aventuriers du jeu
## sur un socle, avec sa plaque.
static func hero_stand(model := "Knight") -> Node3D:
	var n := _root("Heros_" + model)
	cyl(n, 0.6, 0.7, 0.3, Vector3(0, 0.15, 0), STONE_DARK)
	var sc := load(ADV % (model + ".glb")) as PackedScene
	if sc:
		var h: Node3D = sc.instantiate()
		h.scale = Vector3.ONE * 0.78
		h.position = Vector3(0, 0.3, 0)
		ModelStyle.apply(h, "hero")
		n.add_child(h)
		var ap := h.find_children("*", "AnimationPlayer", true, false)
		if not ap.is_empty():
			var p: AnimationPlayer = ap[0]
			for an in ["Idle", "idle"]:
				if p.has_animation(an):
					p.play(an)
					break
	box(n, Vector3(0.6, 0.2, 0.05), Vector3(0, 0.18, 0.66), GOLD)
	return n


## Lutrin au grand livre (Codex des bénédictions) et bibliothèque.
static func codex_lectern() -> Node3D:
	var n := _root("Codex")
	cyl(n, 0.12, 0.18, 1.0, Vector3(0, 0.5, 0), WOOD_DARK, 6)
	cyl(n, 0.3, 0.35, 0.1, Vector3(0, 0.05, 0), WOOD_DARK, 6)
	box(n, Vector3(0.8, 0.08, 0.6), Vector3(0, 1.08, 0), WOOD, Vector3(25, 0, 0))
	box(n, Vector3(0.36, 0.06, 0.5), Vector3(-0.19, 1.16, 0.0), PARCH, Vector3(25, 0, -6))
	box(n, Vector3(0.36, 0.06, 0.5), Vector3(0.19, 1.16, 0.0), PARCH, Vector3(25, 0, 6))
	kit(n, "candle", Vector3(0.5, 0.0, 0.3), 1.0)
	var books := Node3D.new()
	books.position = Vector3(0, 0, -1.3)
	n.add_child(books)
	for x in [-1.2, 1.2]:
		box(books, Vector3(0.12, 2.6, 0.5), Vector3(x, 1.3, 0), WOOD_DARK)
	var cols := [CLOTH, CLOTH_BLUE, Color(0.25, 0.4, 0.25), Color(0.5, 0.4, 0.25)]
	var k := 0
	for y in [0.1, 0.75, 1.4, 2.05]:
		box(books, Vector3(2.4, 0.08, 0.5), Vector3(0, y, 0), WOOD)
		var x := -1.05
		while x < 1.05:
			var h := randf_range(0.35, 0.5)
			box(books, Vector3(0.1, h, 0.36), Vector3(x, y + 0.04 + h * 0.5, 0), cols[k % 4], Vector3(0, 0, randf_range(-6, 6)))
			x += 0.13
			k += 1
	box(books, Vector3(2.5, 0.1, 0.55), Vector3(0, 2.62, 0), WOOD_DARK)
	return n


## Coffre de l'équipement (s'équiper avant de partir).
static func gear_chest() -> Node3D:
	var n := _root("Coffre")
	box(n, Vector3(1.3, 0.7, 0.8), Vector3(0, 0.35, 0), WOOD)
	cyl(n, 0.4, 0.4, 1.3, Vector3(0, 0.7, 0), WOOD, 8, Vector3(0, 0, 90))
	for x in [-0.5, 0.5]:
		box(n, Vector3(0.1, 0.75, 0.84), Vector3(x, 0.38, 0), IRON)
	box(n, Vector3(0.2, 0.25, 0.06), Vector3(0, 0.65, 0.42), GOLD)
	return n


## Lustre de bougies suspendu (à placer à la hauteur des poutres).
static func chandelier() -> Node3D:
	var n := _root("Lustre")
	n.set_meta("walkable", true)  # ne gêne pas le passage (tavern_hub.gd)
	cyl(n, 0.9, 0.9, 0.12, Vector3(0, 0, 0), IRON, 8)
	cyl(n, 0.75, 0.75, 0.14, Vector3(0, 0, 0), Color(0.05, 0.05, 0.05), 8)
	for i in 6:
		var a := i * TAU / 6.0
		kit(n, "candle_thin", Vector3(cos(a) * 0.82, 0.06, sin(a) * 0.82), 0.7)
	for i in 3:
		var a := i * TAU / 3.0
		box(n, Vector3(0.04, 1.8, 0.04), Vector3(cos(a) * 0.4, 0.9, sin(a) * 0.4), IRON, Vector3(cos(a + PI * 0.5) * 12.0, 0, sin(a + PI * 0.5) * 12.0))
	light(n, Vector3(0, -0.3, 0), Color(1.0, 0.7, 0.4), 1.6, 7.0)
	return n


# ---------- architecture ----------

## Pan de mur à colombages, `length` le long de X, épaisseur 0.4, hauteur `h`.
## Une base de pierre, un enduit et des poutres.
static func wall(length: float, h := 4.0, door := 0.0) -> Node3D:
	var n := _root("Mur")
	var segs := []
	if door > 0.0:
		var side := (length - door) * 0.5
		segs = [[-length * 0.5 + side * 0.5, side], [length * 0.5 - side * 0.5, side]]
		box(n, Vector3(door, h - 2.8, 0.4), Vector3(0, 2.8 + (h - 2.8) * 0.5, 0), Color(0.6, 0.55, 0.47))
		box(n, Vector3(door + 0.3, 0.25, 0.5), Vector3(0, 2.8, 0), WOOD_DARK)
	else:
		segs = [[0.0, length]]
	for s in segs:
		var cx: float = s[0]
		var w: float = s[1]
		box(n, Vector3(w, 1.0, 0.5), Vector3(cx, 0.5, 0), STONE_DARK)
		if h > 1.0:
			var wall_h := h - 1.0 - 0.22
			box(n, Vector3(w, wall_h, 0.4), Vector3(cx, 1.0 + wall_h * 0.5, 0), Color(0.6, 0.55, 0.47))
			var x := cx - w * 0.5 + 0.1
			while x <= cx + w * 0.5 - 0.05:
				box(n, Vector3(0.22, wall_h, 0.46), Vector3(x, 1.0 + wall_h * 0.5, 0), WOOD_DARK)
				x += 2.0
			box(n, Vector3(w, 0.22, 0.46), Vector3(cx, h - 0.11, 0), WOOD_DARK)
			box(n, Vector3(w, 0.18, 0.46), Vector3(cx, 1.05, 0), WOOD_DARK)
	return n


static func pillar(h := 4.0) -> Node3D:
	var n := _root("Pilier")
	box(n, Vector3(0.45, h, 0.45), Vector3(0, h * 0.5, 0), WOOD_DARK)
	box(n, Vector3(0.7, 0.4, 0.7), Vector3(0, 0.2, 0), STONE_DARK)
	box(n, Vector3(0.9, 0.2, 0.3), Vector3(0, h - 0.4, 0), WOOD_DARK)
	return n


## Sol de planches (w × d) centré sur l'origine.
static func plank_floor(w: float, d: float, color := WOOD_DARK) -> Node3D:
	var n := _root("Plancher")
	n.set_meta("walkable", true)  # ne gêne pas le passage (tavern_hub.gd)
	var z := -d * 0.5 + 0.3
	var i := 0
	while z < d * 0.5:
		var c := color.lerp(WOOD, 0.15 if i % 2 == 0 else 0.0)
		box(n, Vector3(w, 0.1, 0.58), Vector3(0, -0.05, z), c)
		z += 0.6
		i += 1
	return n


static func stone_floor(w: float, d: float, color := STONE_DARK) -> Node3D:
	var n := _root("Dallage")
	n.set_meta("walkable", true)  # ne gêne pas le passage (tavern_hub.gd)
	box(n, Vector3(w, 0.1, d), Vector3(0, -0.05, 0), color)
	return n


## Foyer central rond, hotte suspendue en entonnoir (plan « en croix »).
static func central_hearth() -> Node3D:
	var n := _root("FoyerCentral")
	cyl(n, 1.7, 1.8, 0.5, Vector3(0, 0.25, 0), STONE, 10)
	cyl(n, 1.3, 1.3, 0.52, Vector3(0, 0.27, 0), Color(0.08, 0.07, 0.07), 10)
	for i in 5:
		var a := i * TAU / 5.0
		cyl(n, 0.1, 0.1, 1.3, Vector3(cos(a) * 0.3, 0.6, sin(a) * 0.3), WOOD_DARK, 6, Vector3(70, rad_to_deg(a), 0))
	ball(n, 0.55, Vector3(0, 0.8, 0), EMBER, Color(1.0, 0.45, 0.1, 1.0)).scale = Vector3(1, 1.3, 1)
	ball(n, 0.3, Vector3(0, 1.3, 0), Color(1, 0.75, 0.3), Color(1.0, 0.7, 0.2, 1.0))
	cyl(n, 0.5, 2.0, 1.2, Vector3(0, 4.0, 0), IRON, 8)
	cyl(n, 0.5, 0.5, 3.0, Vector3(0, 6.0, 0), IRON, 8)
	for i in 4:
		var a := i * TAU / 4.0 + PI * 0.25
		box(n, Vector3(0.06, 1.4, 0.06), Vector3(cos(a) * 1.9, 4.0, sin(a) * 1.9), IRON)
	light(n, Vector3(0, 1.5, 0), Color(1.0, 0.55, 0.25), 4.0, 11.0)
	return n


## Construit un élément par son nom (plans de scripts/tavern_layouts.gd).
static func make(fn: String, arg: Variant = null) -> Node3D:
	match fn:
		"barrel": return barrel()
		"crate": return crate()
		"stool": return stool()
		"table_round": return table_round()
		"long_table": return long_table()
		"shelf": return shelf()
		"counter": return counter(arg if arg != null else 6.0)
		"contract_board": return contract_board()
		"fireplace": return fireplace()
		"reliquary": return reliquary()
		"forge": return forge()
		"ash_portal": return ash_portal()
		"braises_brazier": return braises_brazier()
		"hero_stand": return hero_stand(arg if arg != null else "Knight")
		"codex_lectern": return codex_lectern()
		"gear_chest": return gear_chest()
		"chandelier": return chandelier()
		"pillar": return pillar()
		"central_hearth": return central_hearth()
		"npc": return npc(arg)
	push_error("TavernProps : élément inconnu " + fn)
	return Node3D.new()


# ---------- PNJ ----------

const NPC_DIR := "res://assets/models/npcs/"
## PNJ de la Taverne, modèles générés (Higgsfield, Rodin Gen-2.5 Fast) sans squelette :
## file, height (taille en jeu, m), yaw (degrés, pour qu'il regarde vers +Z).
const NPCS := {
	"blacksmith": {"file": "blacksmith.glb", "height": 1.7, "yaw": 0.0},
	"relic_keeper": {"file": "relic_keeper.glb", "height": 1.75, "yaw": 0.0},
	"tavern_keeper": {"file": "tavern_keeper.glb", "height": 1.75, "yaw": 0.0},
}


## Un PNJ posé au sol, à sa taille, face à +Z, habillé comme les héros.
static func npc(id: String) -> Node3D:
	var n := _root("PNJ_" + id)
	var d: Dictionary = NPCS.get(id, {})
	var sc := load(NPC_DIR + d.get("file", "")) as PackedScene if not d.is_empty() else null
	if sc == null:
		push_error("TavernProps : PNJ introuvable " + id)
		return n
	var m: Node3D = sc.instantiate()
	var pivot := Node3D.new()
	pivot.rotation_degrees.y = d.get("yaw", 0.0)
	n.add_child(pivot)
	pivot.add_child(m)
	var box := AABB()
	var first := true
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var b := _local_aabb(m, mi)
		box = b if first else box.merge(b)
		first = false
	var s: float = d.height / maxf(box.size.y, 0.001)
	m.scale = Vector3.ONE * s
	m.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * s
	# Les modèles générés rangent leur couleur dans l'albédo ou dans l'émission.
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		for si in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(si) as BaseMaterial3D
			var tex: Texture2D = null
			if src:
				tex = src.albedo_texture if src.albedo_texture else src.emission_texture
			mi.set_surface_override_material(si, ModelStyle.material_for(tex, ModelStyle.STYLES.hero))
	return n


## AABB d'un maillage dans le repère de `root` (hors de l'arbre de scène).
static func _local_aabb(root: Node3D, mi: MeshInstance3D) -> AABB:
	var t := Transform3D.IDENTITY
	var node: Node = mi
	while node != null and node != root:
		if node is Node3D:
			t = (node as Node3D).transform * t
		node = node.get_parent()
	return t * mi.mesh.get_aabb()
