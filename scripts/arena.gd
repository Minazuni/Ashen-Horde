extends Node3D
## Décor partagé (écran titre et partie) : applique le niveau de graphismes choisi.
##   Basse   : sans brouillard volumétrique ni occlusion ambiante, ombres simples
##   Moyenne : brouillard volumétrique, occlusion ambiante, MSAA 2x
##   Haute   : + réflexions (flaques), lumière indirecte écran, ombres des braseros, TAA
##   Ultra   : + illumination globale (SDFGI), ombres très fines, MSAA 4x

@onready var _env: Environment = $WorldEnvironment.environment
@onready var _moon: DirectionalLight3D = $Moon
const Terrain := preload("res://scripts/terrain.gd")
const Weather := preload("res://scripts/weather.gd")
const Braises := preload("res://scripts/braises.gd")
## Maillage du sol : un point tous les MESH_STEP m sur 2 x MESH_HALF m de côté.
const MESH_STEP := 2.0
const MESH_HALF := 200.0
## Collisions du sol : un point par mètre sur la zone jouable (et un peu plus).
const COLLISION_HALF := 96
var _weather: Node3D
## Réglages du sol remis à zéro à chaque carte (une carte ne règle que ce qui la distingue).
const GROUND_DEFAULTS := {
	"tile_amount": 0.6, "snow_amount": 0.0, "glow_amount": 0.0, "glow_color": Color(1.0, 0.35, 0.08),
	"ripple": 0.0, "earth": Color(0.1, 0.09, 0.08), "rock_color": Color(0.2, 0.19, 0.18),
}
## Carte dont le décor est construit (voir ruins.gd, rebuild).
var _map_id := ""


func _ready() -> void:
	# Copie propre de l'environnement : changer de zone ne doit pas modifier la
	# ressource partagée par toutes les scènes qui utilisent ce décor.
	_env = _env.duplicate(true)
	_env.sky = _env.sky.duplicate(true)
	$WorldEnvironment.environment = _env
	apply_quality(GameData.graphics_quality())
	_build_terrain()
	_weather = Weather.new()
	add_child(_weather)
	_weather.set_kind(_first_map().get("weather", "ash"))


## Carte du chargement : la 1re de la partie, ou le cimetière à l'écran titre.
func _first_map() -> Dictionary:
	if get_node_or_null("/root/Main"):
		return GameData.run_map(1)
	return GameData.Maps.MAPS[0]


## Sol en relief (voir terrain.gd) : maillage et collisions suivent la même hauteur.
## Le relief lui-même est réglé par ruins.gd (configure), avant la pose du décor.
func _build_terrain() -> void:
	var ground: StaticBody3D = $Ground
	ground.position = Vector3.ZERO
	var mi: MeshInstance3D = $Ground/MeshInstance3D
	if mi.material_override == null and mi.mesh:
		mi.material_override = mi.mesh.surface_get_material(0)
	mi.mesh = _terrain_mesh()
	_build_collision()


## Collisions du sol : une seule carte de hauteur (sans raccords, qui créaient des bords
## invisibles). Elle est sur sa propre couche (5, "ground") que seuls le joueur et la
## caméra testent : les ennemis se posent sur le relief par calcul (enemy.gd, _slide).
var _ground_body: StaticBody3D


func _build_collision() -> void:
	$Ground/CollisionShape3D.disabled = true
	if _ground_body:
		_ground_body.queue_free()
	var n := COLLISION_HALF * 2 + 1
	var data := PackedFloat32Array()
	data.resize(n * n)
	for iz in n:
		for ix in n:
			data[iz * n + ix] = Terrain.height(ix - COLLISION_HALF, iz - COLLISION_HALF)
	var hm := HeightMapShape3D.new()
	hm.map_width = n
	hm.map_depth = n
	hm.map_data = data
	_ground_body = StaticBody3D.new()
	_ground_body.name = "TerrainCollision"
	_ground_body.collision_layer = 16
	_ground_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = hm
	_ground_body.add_child(cs)
	add_child(_ground_body)


func _terrain_mesh() -> ArrayMesh:
	var n := int(MESH_HALF * 2.0 / MESH_STEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in n:
		for ix in n:
			heights[iz * n + ix] = Terrain.height(-MESH_HALF + ix * MESH_STEP, -MESH_HALF + iz * MESH_STEP)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	verts.resize(n * n)
	normals.resize(n * n)
	for iz in n:
		for ix in n:
			var i := iz * n + ix
			verts[i] = Vector3(-MESH_HALF + ix * MESH_STEP, heights[i], -MESH_HALF + iz * MESH_STEP)
			var hl := heights[iz * n + maxi(ix - 1, 0)]
			var hr := heights[iz * n + mini(ix + 1, n - 1)]
			var hd := heights[maxi(iz - 1, 0) * n + ix]
			var hu := heights[mini(iz + 1, n - 1) * n + ix]
			normals[i] = Vector3(hl - hr, 2.0 * MESH_STEP, hd - hu).normalized()
	var idx := PackedInt32Array()
	idx.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for iz in n - 1:
		for ix in n - 1:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			idx[k] = a
			idx[k + 1] = b
			idx[k + 2] = c
			idx[k + 3] = b
			idx[k + 4] = d
			idx[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func apply_quality(q: int) -> void:
	var vp := get_viewport()
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q == 0 else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = q >= 2
	vp.positional_shadow_atlas_size = 4096 if q >= 2 else 2048
	vp.mesh_lod_threshold = 1.0 if q >= 2 else 2.0

	var shadow_quality: RenderingServer.ShadowQuality = [RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q]
	RenderingServer.directional_soft_shadow_filter_set_quality(shadow_quality)
	RenderingServer.positional_soft_shadow_filter_set_quality(shadow_quality)
	RenderingServer.directional_shadow_atlas_set_size(8192 if q >= 3 else 4096, true)
	_moon.directional_shadow_max_distance = [40.0, 50.0, 60.0, 80.0][q]

	_env.ssao_enabled = q >= 1
	_env.volumetric_fog_enabled = q >= 1
	_env.ssr_enabled = q >= 2
	_env.ssr_max_steps = 64 if q >= 3 else 40
	_env.ssr_fade_in = 0.15
	_env.ssr_fade_out = 2.0
	_env.ssil_enabled = q >= 2
	_env.ssil_intensity = 1.0
	_env.sdfgi_enabled = q >= 3
	_env.sdfgi_use_occlusion = true
	_env.sdfgi_energy = 2.2
	_env.sdfgi_bounce_feedback = 0.5
	_env.sdfgi_read_sky_light = true
	_env.sdfgi_min_cell_size = 0.2
	_env.sdfgi_cascades = 4
	# Rayons de lune dans le brouillard, plus marqués en haute qualité.
	_moon.light_volumetric_fog_energy = 0.6 if q < 2 else 1.0
	# La SDFGI remplace une partie de la lumière ambiante : on compense en Ultra.
	_env.tonemap_exposure = 1.8 if q >= 3 else 1.35
	_moon.light_energy = 1.5 if q >= 3 else 1.2


## Ambiance d'une zone (voir zone_manager.gd) : couleurs du brouillard, de la
## lune, de l'horizon et de la lumière ambiante ; le brouillard s'épaissit.
func apply_zone(def: Dictionary, zone: int) -> void:
	_env.fog_light_color = def.fog
	_env.volumetric_fog_albedo = def.albedo
	_env.ambient_light_color = def.ambient
	_env.fog_density = (0.02 + 0.003 * mini(zone - 1, 4)) * Braises.fog_mult(GameData.run_braises)
	_moon.light_color = def.moon
	# Sol de la carte.
	var ground := $Ground/MeshInstance3D.get_active_material(0) as ShaderMaterial
	if ground and def.has("ground"):
		if not ground.resource_local_to_scene and _map_id == "":
			ground = ground.duplicate()
			$Ground/MeshInstance3D.material_override = ground
		# Les clés de "ground" sont les réglages du shader du sol (ground.gdshader).
		var params: Dictionary = GROUND_DEFAULTS.duplicate()
		params.merge(def.ground, true)
		for key in params:
			ground.set_shader_parameter("puddle_amount" if key == "puddle" else key, params[key])
	# Décor : reconstruit seulement quand la carte change (le premier est fait au chargement).
	if def.has("id"):
		if _map_id != "" and _map_id != def.id:
			$Ruins.rebuild(def)
			_build_terrain()
			_weather.set_kind(def.get("weather", "ash"))
		_map_id = def.id
	var sky := _env.sky.sky_material as ProceduralSkyMaterial
	if sky:
		sky.sky_horizon_color = def.horizon
		sky.ground_horizon_color = def.horizon.darkened(0.55)
		sky.sky_top_color = def.get("sky_top", Color(0.06, 0.07, 0.09))
	_env.ambient_light_energy = def.get("ambient_energy", 1.3)
	_moon.light_energy = def.get("moon_energy", 1.0) * (1.5 if GameData.graphics_quality() >= 3 else 1.2)
