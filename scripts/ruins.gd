extends Node3D
## Génère le décor de l'arène : cryptes, carrés de tombes clôturés, arches, colonnes,
## tombes, arbres morts, braseros, autels à bougies, lanternes, cercueils et ossements.
## Modèles du pack KayKit Halloween (habillés en sombre) et formes procédurales ;
## changer `seed` donne une autre disposition.

@export var seed := 7
@export var arena_half_size := 85.0
## Zone dégagée autour du point de départ.
@export var clear_radius := 11.0
@export var pillar_count := 64
@export var grave_count := 100
@export var tree_count := 55
@export var brazier_count := 22
@export var crypt_count := 6
@export var plot_count := 9
@export var arch_count := 9
@export var shrine_count := 11
@export var lantern_count := 18
@export var coffin_count := 14
@export var bones_count := 150
## Pièces propres à certaines cartes (0 ailleurs).
@export var pine_count := 0
@export var rock_count := 0
@export var crystal_count := 0
@export var giant_bone_count := 0

const Terrain := preload("res://scripts/terrain.gd")
const STONE_SHADER := preload("res://shaders/stone.gdshader")
const GRASS_SHADER := preload("res://shaders/grass.gdshader")
const ModelStyle := preload("res://scripts/model_style.gd")
## Décor KayKit (pack Halloween, CC0) mis à l'échelle des personnages.
const KIT := "res://assets/models/kaykit/halloween/%s.gltf"
const KIT_SCALE := 0.8

## Nombre de touffes d'herbe et de gravats selon la qualité (Basse → Ultra).
const GRASS_BY_QUALITY := [0, 5500, 13000, 26000]
const RUBBLE_BY_QUALITY := [350, 900, 1800, 3200]

var _stone: ShaderMaterial
var _bark: StandardMaterial3D
var _flame_mat: StandardMaterial3D
var _coal_mat: StandardMaterial3D
var _lights: Array[OmniLight3D] = []
var _phases: Array[float] = []
var _time := 0.0
var _pillar_spots: Array[Vector3] = []
var _quality := 3
var _scenes := {}
## Emplacements déjà pris par les grandes pièces (position, rayon).
var _taken: Array = []
var _flickers: Array = []
## Couleurs de la carte en cours (pierre, herbe) et part d'herbe gardée (0 à 1).
var palette := {}
var grass_amount := 1.0
## Neige sur les rochers et les pins ; cristaux qui flottent (abîme).
var snowcap := false
var floating := false
var crystal_color := Color(0.6, 0.4, 1.0)
var _floaters: Array = []
var _shared := {}
var _batches := {}


func _ready() -> void:
	_quality = GameData.graphics_quality()
	# En partie : disposition de la première carte tirée au sort (voir zone_manager.gd).
	set_map(GameData.run_map(1) if get_node_or_null("/root/Main") else GameData.Maps.MAPS[0])
	_build()


## Carte : relief (terrain.gd, avant de poser le décor) et disposition.
func set_map(m: Dictionary) -> void:
	var layout: Dictionary = m.get("layout", {})
	Terrain.configure(m.get("terrain", {}), layout.get("seed", 7))
	apply_profile(layout)


const COUNT_KEYS := ["seed", "pillar_count", "grave_count", "tree_count", "brazier_count", "crypt_count",
	"plot_count", "arch_count", "shrine_count", "lantern_count", "coffin_count", "bones_count",
	"pine_count", "rock_count", "crystal_count", "giant_bone_count"]
var _defaults := {}


func _init() -> void:
	for k in COUNT_KEYS:
		_defaults[k] = get(k)


## Carte : nombre de chaque pièce, graine de la disposition et couleurs.
func apply_profile(p: Dictionary) -> void:
	# Une carte ne donne que ce qui la distingue : le reste reprend les valeurs par défaut.
	for k in _defaults:
		set(k, _defaults[k])
	grass_amount = 1.0
	for key in p:
		if key in ["palette"]:
			continue
		if key == "grass":
			grass_amount = p.grass
		elif key in self:
			set(key, p[key])
	palette = p.get("palette", {})
	snowcap = palette.get("snowcap", false)
	floating = palette.get("floating", false)
	crystal_color = palette.get("crystal", Color(0.6, 0.4, 1.0))


## Change de carte : efface le décor et le reconstruit (pendant le fondu au noir).
func rebuild(m: Dictionary) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_lights.clear()
	_phases.clear()
	_pillar_spots.clear()
	_taken.clear()
	_flickers.clear()
	_floaters.clear()
	_shared.clear()
	_batches.clear()
	set_map(m)
	_build()


func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	_make_materials()
	# Grandes pièces d'abord, pour que le reste se place autour.
	for i in crypt_count:
		_add_crypt(rng)
	for i in plot_count:
		_add_grave_plot(rng)
	for i in arch_count:
		_add_arch(rng)
	for i in pillar_count:
		_add_pillar(rng)
	for i in grave_count:
		_add_grave(rng)
	for i in tree_count:
		_add_dead_tree(rng)
	for i in brazier_count:
		_add_brazier(rng)
	for i in shrine_count:
		_add_shrine(rng)
	for i in lantern_count:
		_add_lantern_post(rng)
	for i in coffin_count:
		_add_coffin(rng)
	for i in bones_count:
		_add_bones(rng)
	for i in giant_bone_count:
		_add_giant_bone(rng)
	for i in rock_count:
		_add_rock(rng)
	for i in pine_count:
		_add_pine(rng)
	for i in crystal_count:
		_add_crystal(rng)
	_add_boundary(arena_half_size + 6.0)
	_add_grass(rng, int(GRASS_BY_QUALITY[_quality] * grass_amount))
	_add_rubble(rng, RUBBLE_BY_QUALITY[_quality])
	_flush_batches()


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"decor", prof_t)


func _process_step(delta: float) -> void:
	_time += delta
	# Flammes vacillantes.
	for i in _lights.size():
		var p := _phases[i]
		_lights[i].light_energy = 2.6 + sin(_time * 9.0 + p) * 0.35 + sin(_time * 23.0 + p * 2.0) * 0.2
	for f in _flickers:
		f[0].light_energy = f[1] * (1.0 + sin(_time * 7.0 + f[2]) * 0.12 + sin(_time * 19.0 + f[2] * 3.0) * 0.08)
	# Cristaux flottants : ils tournent et ondulent.
	for f in _floaters:
		f[0].position.y = f[1] + sin(_time * 0.9 + f[2]) * 0.35
		f[0].rotation.y += 0.25 * delta


func _make_materials() -> void:
	_stone = ShaderMaterial.new()
	_stone.shader = STONE_SHADER
	if palette.has("stone"):
		_stone.set_shader_parameter("base_color", palette.stone)
		_stone.set_shader_parameter("dark_color", palette.stone.darkened(0.6))
		_stone.set_shader_parameter("moss", palette.moss)
	_bark = StandardMaterial3D.new()
	_bark.albedo_color = Color(0.11, 0.09, 0.075)
	_bark.roughness = 1.0
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flame_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_flame_mat.vertex_color_use_as_albedo = true
	var soft := Gradient.new()
	soft.set_color(0, Color(1, 1, 1, 1))
	soft.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = soft
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_flame_mat.albedo_texture = tex
	_coal_mat = StandardMaterial3D.new()
	_coal_mat.albedo_color = Color(0.2, 0.06, 0.02)
	_coal_mat.emission_enabled = true
	_coal_mat.emission = Color(1.0, 0.35, 0.08)
	_coal_mat.emission_energy_multiplier = 4.0


func _random_pos(rng: RandomNumberGenerator) -> Vector3:
	for attempt in 30:
		var p := Vector3(rng.randf_range(-arena_half_size, arena_half_size), 0.0,
				rng.randf_range(-arena_half_size, arena_half_size))
		if p.length() > clear_radius:
			return p
	return Vector3(arena_half_size, 0.0, arena_half_size)


func _mesh(mesh: Mesh, material: Material, parent: Node3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _body(pos: Vector3, shape: Shape3D, shape_y: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos + Vector3.UP * Terrain.lowest(pos.x, pos.z, 0.5)
	add_child(body)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = shape_y
	body.add_child(cs)
	return body


func _add_pillar(rng: RandomNumberGenerator) -> void:
	var pos := _random_pos(rng)
	var r := rng.randf_range(0.4, 0.65)
	var h := rng.randf_range(1.0, 6.5)
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = h
	var body := _body(pos, shape, h * 0.5)
	body.rotation.y = rng.randf() * TAU
	_pillar_spots.append(pos)

	var plinth := BoxMesh.new()
	plinth.size = Vector3(r * 2.6, 0.4, r * 2.6)
	_mesh(plinth, _stone, body, Vector3(0, 0.2, 0))
	var shaft := CylinderMesh.new()
	shaft.top_radius = r * 0.9
	shaft.bottom_radius = r
	shaft.height = h
	shaft.radial_segments = 10
	var tilt := Vector3(rng.randf_range(-0.05, 0.05), 0.0, rng.randf_range(-0.05, 0.05))
	_mesh(shaft, _stone, body, Vector3(0, h * 0.5, 0), tilt)
	if h > 4.5 and rng.randf() < 0.5:
		var capital := BoxMesh.new()
		capital.size = Vector3(r * 2.4, 0.35, r * 2.4)
		_mesh(capital, _stone, body, Vector3(0, h + 0.15, 0), tilt)
	# Tambour de colonne tombé au pied.
	if rng.randf() < 0.45:
		var drum := CylinderMesh.new()
		drum.top_radius = r * 0.9
		drum.bottom_radius = r * 0.9
		drum.height = rng.randf_range(0.8, 1.6)
		drum.radial_segments = 10
		var side := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * (r * 2.5)
		_mesh(drum, _stone, body, side + Vector3(0, r * 0.85, 0), Vector3(0, rng.randf() * TAU, PI / 2))


func _add_grave(rng: RandomNumberGenerator) -> void:
	var kinds := ["grave_A", "grave_B", "grave_A_destroyed", "gravestone", "gravestone", "gravemarker_A", "gravemarker_B"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	var pos := _random_pos(rng)
	var prop := _prop(kind, pos, rng.randf() * TAU, KIT_SCALE * rng.randf_range(0.9, 1.1), kind.begins_with("grave_"))
	# Les stèles penchent un peu : le sol a bougé.
	if not kind.begins_with("grave_"):
		prop.rotation.x = rng.randf_range(-0.15, 0.15)
		prop.rotation.z = rng.randf_range(-0.15, 0.15)


func _add_dead_tree(rng: RandomNumberGenerator) -> void:
	var kinds := ["tree_dead_large", "tree_dead_large", "tree_dead_medium", "tree_dead_small", "tree_dead_large_decorated"]
	var pos := _random_pos(rng)
	var s := KIT_SCALE * rng.randf_range(0.9, 1.35)
	_prop(kinds[rng.randi() % kinds.size()], pos, rng.randf() * TAU, s, false, "wood")
	var shape := CylinderShape3D.new()
	shape.radius = 0.3 * s
	shape.height = 4.0
	_body(pos, shape, 2.0)

func _add_brazier(rng: RandomNumberGenerator) -> void:
	var pos := _random_pos(rng)
	var shape := CylinderShape3D.new()
	shape.radius = 0.35
	shape.height = 1.4
	var body := _body(pos, shape, 0.7)
	var column := CylinderMesh.new()
	column.top_radius = 0.18
	column.bottom_radius = 0.3
	column.height = 1.1
	_mesh(column, _stone, body, Vector3(0, 0.55, 0))
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.55
	bowl.bottom_radius = 0.22
	bowl.height = 0.3
	_mesh(bowl, _stone, body, Vector3(0, 1.25, 0))
	var coals := CylinderMesh.new()
	coals.top_radius = 0.45
	coals.bottom_radius = 0.45
	coals.height = 0.05
	_mesh(coals, _coal_mat, body, Vector3(0, 1.4, 0))

	var flames := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	quad.material = _flame_mat
	flames.mesh = quad
	flames.amount = 14
	flames.lifetime = 0.8
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.25
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.gravity = Vector3(0, 2.0, 0)
	flames.initial_velocity_min = 0.6
	flames.initial_velocity_max = 1.4
	flames.scale_amount_min = 0.6
	flames.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.75, 0.3, 0.9))
	ramp.set_color(1, Color(0.6, 0.1, 0.02, 0.0))
	ramp.add_point(0.4, Color(1.0, 0.4, 0.08, 0.7))
	flames.color_ramp = ramp
	flames.position = Vector3(0, 1.45, 0)
	body.add_child(flames)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 2.6
	light.omni_range = 10.0
	light.light_volumetric_fog_energy = 1.5
	# Ombres portées des braseros en qualité Haute et Ultra.
	light.shadow_enabled = _quality >= 2
	light.shadow_blur = 1.5
	# Au loin (brouillard), la lumière puis son ombre s'éteignent : économise le rendu.
	light.distance_fade_enabled = true
	light.distance_fade_begin = 45.0
	light.distance_fade_shadow = 28.0
	light.distance_fade_length = 8.0
	light.position = Vector3(0, 2.0, 0)
	body.add_child(light)
	_lights.append(light)
	_phases.append(rng.randf() * TAU)


## Murs invisibles qui gardent le joueur et les ennemis dans l'arène.
func _add_boundary(half: float) -> void:
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.0 if side.x != 0.0 else half * 2.0 + 2.0, 10.0, 1.0 if side.z != 0.0 else half * 2.0 + 2.0)
		_body(side * half, shape, 5.0)


## Touffes d'herbes sèches, regroupées en plaques grâce à un bruit.
func _add_grass(rng: RandomNumberGenerator, count: int) -> void:
	if count <= 0:
		return
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.frequency = 0.05
	var quad := QuadMesh.new()
	quad.size = Vector2(0.7, 0.55)
	quad.center_offset = Vector3(0, 0.27, 0)
	var mat := ShaderMaterial.new()
	mat.shader = GRASS_SHADER
	if palette.has("grass_base"):
		mat.set_shader_parameter("base_color", palette.grass_base)
		mat.set_shader_parameter("tip_color", palette.grass_tip)
	quad.material = mat

	var transforms: Array[Transform3D] = []
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 6:
		tries += 1
		var p := Vector3(rng.randf_range(-arena_half_size, arena_half_size), 0.0,
				rng.randf_range(-arena_half_size, arena_half_size))
		if noise.get_noise_2d(p.x, p.z) < rng.randf_range(-0.35, 0.25):
			continue
		var s := rng.randf_range(0.6, 1.5)
		p.y = Terrain.height(p.x, p.z)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		transforms.append(Transform3D(basis, p))
		placed += 1
	_add_chunked(quad, transforms, null, false)


## Gravats et éclats de pierre, surtout au pied des colonnes.
func _add_rubble(rng: RandomNumberGenerator, count: int) -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var transforms: Array[Transform3D] = []
	for i in count:
		var p: Vector3
		if not _pillar_spots.is_empty() and rng.randf() < 0.7:
			var around: Vector3 = _pillar_spots[rng.randi() % _pillar_spots.size()]
			var a := rng.randf() * TAU
			p = around + Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.7, 2.8)
		else:
			p = Vector3(rng.randf_range(-arena_half_size, arena_half_size), 0.0,
					rng.randf_range(-arena_half_size, arena_half_size))
		var size := Vector3(rng.randf_range(0.08, 0.4), rng.randf_range(0.05, 0.22), rng.randf_range(0.08, 0.35))
		var basis := Basis.from_euler(Vector3(rng.randf_range(-0.4, 0.4), rng.randf() * TAU, rng.randf_range(-0.4, 0.4))).scaled(size)
		p.y = Terrain.height(p.x, p.z) + size.y * 0.3
		transforms.append(Transform3D(basis, p))
	_add_chunked(box, transforms, _stone, true)


## Répartit des instances en blocs de ~CHUNK m de côté : chaque bloc hors champ
## n'est pas dessiné (un seul MultiMesh géant l'était toujours en entier).
const CHUNK := 24.0


func _add_chunked(mesh: Mesh, transforms: Array[Transform3D], material: Material, shadows: bool) -> void:
	var buckets := {}
	for t in transforms:
		var key := Vector2i(floori(t.origin.x / CHUNK), floori(t.origin.z / CHUNK))
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(t)
	for key in buckets:
		var list: Array = buckets[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if material:
			mmi.material_override = material
		if not shadows:
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


# ---------- décor KayKit ----------

## Place un modèle du pack. `collide` : boîte de collision ajustée à sa taille.
func _prop(kind: String, pos: Vector3, yaw: float, s := KIT_SCALE, collide := false, style := "prop") -> Node3D:
	if not _scenes.has(kind):
		_scenes[kind] = load(KIT % kind)
	var inst: Node3D = _scenes[kind].instantiate()
	pos.y += Terrain.lowest(pos.x, pos.z, 0.6 if collide else 0.2)
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * s
	add_child(inst)
	ModelStyle.apply(inst, style)
	if collide:
		var box := _local_aabb(inst)
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.size.x * s, box.size.y * s, box.size.z * s)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = pos
		body.rotation.y = yaw
		add_child(body)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = (box.position + box.size * 0.5) * s
		body.add_child(cs)
	return inst


## Boîte englobant tous les maillages d'un modèle, dans son repère.
func _local_aabb(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			t = n.transform * t
			n = n.get_parent()
		var b: AABB = t * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


## Position libre, loin du départ et des grandes pièces déjà posées.
func _free_spot(rng: RandomNumberGenerator, radius: float, min_dist := 0.0) -> Vector3:
	for attempt in 60:
		var p := _random_pos(rng)
		if p.length() < maxf(clear_radius + radius, min_dist):
			continue
		var ok := true
		for t in _taken:
			if p.distance_to(t[0]) < radius + t[1]:
				ok = false
				break
		if ok:
			_taken.append([p, radius])
			return p
	return _random_pos(rng)


func _add_crypt(rng: RandomNumberGenerator) -> void:
	var pos := _free_spot(rng, 6.0, 24.0)
	# Face tournée vers le centre de l'arène.
	var yaw := atan2(-pos.x, -pos.z) + PI
	_prop("crypt", pos, yaw, KIT_SCALE * 1.1, true)
	for side in [-1.0, 1.0]:
		var offset := Vector3(side * 3.6, 0, -4.2).rotated(Vector3.UP, yaw)
		_prop("lantern_standing", pos + offset, yaw, KIT_SCALE)
		_add_flicker_light(pos + offset + Vector3.UP * 0.9, Color(1.0, 0.6, 0.3), 1.6, 5.0)


## Carré de tombes entouré d'une grille en partie effondrée.
func _add_grave_plot(rng: RandomNumberGenerator) -> void:
	var center := _free_spot(rng, 7.5, 16.0)
	var yaw := rng.randf() * TAU
	var basis := Basis(Vector3.UP, yaw)
	var seg := 4.0 * KIT_SCALE
	var nx := 3
	var nz := 4
	var half := Vector3(nx * seg * 0.5, 0, nz * seg * 0.5)
	# Grille : segments le long des 4 côtés, avec une entrée et des trous.
	for side in 4:
		var count := nx if side % 2 == 0 else nz
		for i in count:
			if side == 0 and i == count / 2:
				_prop("fence_gate", center + basis * (Vector3((i + 0.5) * seg, 0, 0) - Vector3(half.x, 0, half.z)), yaw, KIT_SCALE, false)
				continue
			if rng.randf() < 0.18:
				continue
			var local: Vector3
			var seg_yaw := yaw
			var along := (i + 0.5) * seg
			if side == 0:
				local = Vector3(along - half.x, 0, -half.z)
			elif side == 1:
				local = Vector3(half.x, 0, along - half.z)
				seg_yaw += PI / 2
			elif side == 2:
				local = Vector3(along - half.x, 0, half.z)
			else:
				local = Vector3(-half.x, 0, along - half.z)
				seg_yaw += PI / 2
			var kind := "fence_broken" if rng.randf() < 0.35 else "fence"
			_prop(kind, center + basis * local, seg_yaw, KIT_SCALE, true)
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var kind := "fence_pillar_broken" if rng.randf() < 0.3 else "fence_pillar"
		_prop(kind, center + basis * (corner * half), yaw, KIT_SCALE, true)
	# Rangées de tombes à l'intérieur.
	for gx in 2:
		for gz in 3:
			var local := Vector3((gx - 0.5) * 4.0, 0, (gz - 1) * 3.6)
			var kinds := ["grave_A", "grave_B", "grave_A_destroyed"]
			_prop(kinds[rng.randi() % 3], center + basis * local, yaw + rng.randf_range(-0.1, 0.1), KIT_SCALE, true)
	if rng.randf() < 0.6:
		_prop("tree_dead_large_decorated", center + basis * Vector3(half.x - 1.5, 0, half.z - 1.5), rng.randf() * TAU, KIT_SCALE * 1.2, false, "wood")


func _add_arch(rng: RandomNumberGenerator) -> void:
	var pos := _free_spot(rng, 3.5, 14.0)
	var yaw := rng.randf() * TAU
	var kind := "arch_gate" if rng.randf() < 0.4 else "arch"
	var arch := _prop(kind, pos, yaw, KIT_SCALE * 1.15, false)
	# Collision sur les deux piliers seulement : on passe sous l'arche.
	var box := _local_aabb(arch)
	var s := KIT_SCALE * 1.15
	if kind == "arch":
		for side in [-1.0, 1.0]:
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.8, box.size.y, 0.8) * s
			var p := pos + Vector3(side * (box.size.x * 0.5 - 0.4) * s, 0, 0).rotated(Vector3.UP, yaw)
			var body := _body(p, shape, shape.size.y * 0.5)
			body.rotation.y = yaw
	else:
		var shape := BoxShape3D.new()
		shape.size = Vector3(box.size.x, box.size.y, 0.6) * s
		var body := _body(pos, shape, shape.size.y * 0.5)
		body.rotation.y = yaw


func _add_shrine(rng: RandomNumberGenerator) -> void:
	var pos := _free_spot(rng, 2.0, 12.0)
	var yaw := rng.randf() * TAU
	_prop("shrine_candles" if rng.randf() < 0.6 else "shrine", pos, yaw, KIT_SCALE, true)
	for i in rng.randi_range(2, 4):
		var off := Vector3(rng.randf_range(-1.4, 1.4), 0, rng.randf_range(0.9, 1.6)).rotated(Vector3.UP, yaw)
		var kinds := ["candle", "candle_melted", "candle_thin", "candle_triple", "skull_candle"]
		_prop(kinds[rng.randi() % kinds.size()], pos + off, rng.randf() * TAU, KIT_SCALE)
	_add_flicker_light(pos + Vector3.UP * 1.2, Color(1.0, 0.7, 0.35), 1.2, 4.0)


func _add_lantern_post(rng: RandomNumberGenerator) -> void:
	var pos := _free_spot(rng, 1.5, 12.0)
	var yaw := rng.randf() * TAU
	var kind := "post_lantern" if rng.randf() < 0.7 else "post_skull"
	_prop(kind, pos, yaw, KIT_SCALE, false)
	var shape := CylinderShape3D.new()
	shape.radius = 0.2
	shape.height = 2.6
	_body(pos, shape, 1.3)
	if kind == "post_lantern":
		# La lanterne pend au bout du bras (vers +Z du modèle).
		var lamp := pos + Vector3(0, 2.0, 0.85).rotated(Vector3.UP, yaw)
		_add_flicker_light(lamp, Color(1.0, 0.65, 0.3), 1.8, 6.0)


func _add_coffin(rng: RandomNumberGenerator) -> void:
	var pos := _free_spot(rng, 2.0, 12.0)
	var kind := "coffin" if rng.randf() < 0.5 else "coffin_decorated"
	var coffin := _prop(kind, pos, rng.randf() * TAU, KIT_SCALE * 0.8, true, "wood")
	if rng.randf() < 0.5:
		# Certains gisent de travers, à moitié renversés.
		coffin.rotation.z = rng.randf_range(-0.3, 0.3)


func _add_bones(rng: RandomNumberGenerator) -> void:
	var kinds := ["bone_A", "bone_B", "bone_C", "skull", "ribcage", "bone_A", "bone_C"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	var pos := _random_pos(rng)
	pos.y = 0.05
	var bone := _prop(kind, pos, rng.randf() * TAU, KIT_SCALE * rng.randf_range(0.5, 0.8), false, "undead")
	bone.rotation.x = rng.randf_range(-0.4, 0.4)


## Petite lumière chaude qui vacille (lanternes, bougies) ; sans ombre, pour rester légère.
func _add_flicker_light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = light_range
	light.position = pos + Vector3.UP * Terrain.height(pos.x, pos.z)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 45.0
	light.distance_fade_length = 8.0
	add_child(light)
	_flickers.append([light, energy, randf() * TAU])


# ---------- pièces propres à certaines cartes ----------

func _shared_mat(key: String) -> StandardMaterial3D:
	if _shared.has(key):
		return _shared[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.95
	match key:
		"snow":
			m.albedo_color = Color(0.86, 0.9, 0.97)
			m.roughness = 0.6
		"needles":
			m.albedo_color = Color(0.05, 0.1, 0.08)
		"crystal":
			m.albedo_color = crystal_color.darkened(0.4)
			m.roughness = 0.15
			m.metallic = 0.3
			m.emission_enabled = true
			m.emission = crystal_color
			m.emission_energy_multiplier = 1.8
	_shared[key] = m
	return m


## Pièces répétées (pins, rochers) : regroupées en MultiMesh par bloc à la fin de
## _build ; des centaines de maillages séparés coûtaient trop cher (ombres comprises).
func _batch(key: String, mesh: Mesh, mat: Material, shadows: bool, xf: Transform3D) -> void:
	if not _batches.has(key):
		var list: Array[Transform3D] = []
		_batches[key] = [mesh, mat, shadows, list]
	_batches[key][3].append(xf)


func _flush_batches() -> void:
	for key in _batches:
		var b: Array = _batches[key]
		_add_chunked(b[0], b[3], b[1], b[2])
	_batches.clear()


func _xf(origin: Vector3, rot: Vector3, scl: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(rot) * Basis.from_scale(scl), origin)


## Rocher à demi enterré (neigeux sur la carte de neige).
func _add_rock(rng: RandomNumberGenerator) -> void:
	var r := rng.randf_range(0.6, 2.4)
	var pos := _free_spot(rng, r, 12.0)
	if not _shared.has("rock_mesh"):
		var s := SphereMesh.new()
		s.radial_segments = 9
		s.rings = 5
		_shared["rock_mesh"] = s
	var shape := CylinderShape3D.new()
	shape.radius = r * 0.85
	shape.height = r * 1.4
	var body := _body(pos, shape, r * 0.35)
	body.position.y -= r * 0.35
	var base := body.position + Vector3(0, r * 0.35, 0)
	var size := Vector3(r * rng.randf_range(1.6, 2.4), r * rng.randf_range(1.2, 1.7), r * rng.randf_range(1.6, 2.2))
	var rot := Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
	_batch("rock", _shared.rock_mesh, _stone, true, _xf(base, rot, size))
	if snowcap:
		_batch("rock_snow", _shared.rock_mesh, _shared_mat("snow"), false,
				_xf(base + Vector3(0, size.y * 0.22, 0), rot, Vector3(size.x * 0.92, size.y * 0.6, size.z * 0.92)))


## Pin sombre (et enneigé sur la carte de neige) : tronc et trois étages d'aiguilles.
func _add_pine(rng: RandomNumberGenerator) -> void:
	var pos := _random_pos(rng)
	var s := rng.randf_range(0.8, 1.6)
	var shape := CylinderShape3D.new()
	shape.radius = 0.35 * s
	shape.height = 3.0 * s
	var body := _body(pos, shape, 1.5 * s)
	var at := body.position
	if not _shared.has("trunk"):
		var t := CylinderMesh.new()
		t.top_radius = 0.12
		t.bottom_radius = 0.2
		t.height = 1.6
		t.radial_segments = 6
		_shared["trunk"] = t
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 1.0
		cone.height = 1.0
		cone.radial_segments = 8
		_shared["cone"] = cone
	_batch("trunk", _shared.trunk, _bark, true, _xf(at + Vector3(0, 0.8 * s, 0), Vector3.ZERO, Vector3.ONE * s))
	for tier in 3:
		var w := (1.5 - tier * 0.38) * s
		var h := (1.9 - tier * 0.3) * s
		var y := (1.3 + tier * 1.15) * s
		var rot := Vector3(0, rng.randf() * TAU, 0)
		_batch("needles", _shared.cone, _shared_mat("needles"), true, _xf(at + Vector3(0, y + h * 0.5, 0), rot, Vector3(w, h, w)))
		if snowcap:
			_batch("needles_snow", _shared.cone, _shared_mat("snow"), false,
					_xf(at + Vector3(0, y + h * 0.62, 0), rot, Vector3(w * 0.82, h * 0.78, w * 0.82)))


## Amas de cristaux lumineux ; sur l'abîme, ils flottent au-dessus du sol.
func _add_crystal(rng: RandomNumberGenerator) -> void:
	var pos := _free_spot(rng, 1.5, 12.0)
	if not _shared.has("shard"):
		var sh := CylinderMesh.new()
		sh.top_radius = 0.0
		sh.bottom_radius = 0.3
		sh.height = 1.0
		sh.radial_segments = 5
		_shared["shard"] = sh
	var cluster := Node3D.new()
	var ground := Terrain.height(pos.x, pos.z)
	var lift := rng.randf_range(1.6, 4.5) if floating else -0.1
	cluster.position = Vector3(pos.x, ground + lift, pos.z)
	add_child(cluster)
	for i in rng.randi_range(3, 6):
		var h := rng.randf_range(0.8, 2.8)
		var shard := _mesh(_shared.shard, _shared_mat("crystal"), cluster,
				Vector3(rng.randf_range(-0.5, 0.5), h * 0.4, rng.randf_range(-0.5, 0.5)),
				Vector3(rng.randf_range(-0.45, 0.45), rng.randf() * TAU, rng.randf_range(-0.45, 0.45)))
		shard.scale = Vector3(1.0, h, 1.0) * rng.randf_range(0.8, 1.4)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if floating:
			# Les éclats flottants pointent aussi vers le bas : un amas en étoile.
			var under := _mesh(_shared.shard, _shared_mat("crystal"), cluster, Vector3(0, -h * 0.3, 0), Vector3(PI, rng.randf() * TAU, 0))
			under.scale = Vector3(0.8, h * 0.6, 0.8)
			under.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if floating:
		_floaters.append([cluster, cluster.position.y, rng.randf() * TAU])
	else:
		var shape := CylinderShape3D.new()
		shape.radius = 0.7
		shape.height = 2.0
		_body(Vector3(pos.x, 0, pos.z), shape, 1.0)
	# Une lumière pour un amas sur trois (sans ombre) : la carte reste légère.
	if rng.randf() < 0.35:
		var light := OmniLight3D.new()
		light.light_color = crystal_color
		light.light_energy = 1.4
		light.omni_range = 7.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 8.0
		light.position = Vector3(0, 1.0, 0)
		cluster.add_child(light)


## Restes de créatures géantes : côtes, crânes et os démesurés, à demi enterrés.
func _add_giant_bone(rng: RandomNumberGenerator) -> void:
	var kinds := ["ribcage", "ribcage", "skull", "bone_A", "bone_C"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	var s := KIT_SCALE * (rng.randf_range(4.0, 6.5) if kind != "skull" else rng.randf_range(3.0, 4.5))
	var pos := _free_spot(rng, 3.0, 16.0)
	pos.y = -0.4 * s * 0.25
	var bone := _prop(kind, pos, rng.randf() * TAU, s, true, "undead")
	bone.rotation.x = rng.randf_range(-0.25, 0.25)
	bone.rotation.z = rng.randf_range(-0.2, 0.2)
