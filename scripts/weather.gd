extends Node3D
## Météo de la carte : particules qui suivent la caméra (cendres, neige, braises,
## lueurs, spores, poussière). Particules GPU, sans lumière : très peu coûteuses.
## Leur nombre dépend de la qualité graphique (Basse → Ultra).

const PRESETS := {
	# Cendres grises qui tombent lentement (cimetière).
	"ash": {"amount": [120, 260, 420, 600], "life": 9.0, "size": 0.07, "color": Color(0.62, 0.6, 0.6, 0.75),
		"dir": Vector3(0.3, -1, 0.1), "speed": [0.4, 0.9], "gravity": Vector3(0.15, -0.35, 0.0), "add": false},
	# Flocons de neige (col enneigé).
	"snow": {"amount": [350, 800, 1400, 2000], "life": 8.0, "size": 0.09, "color": Color(0.95, 0.97, 1.0, 0.9),
		"dir": Vector3(0.4, -1, 0.2), "speed": [0.8, 1.6], "gravity": Vector3(0.35, -0.9, 0.1), "add": false},
	# Braises qui montent du sol (bastion).
	"embers": {"amount": [90, 180, 300, 420], "life": 5.0, "size": 0.06, "color": Color(1.0, 0.45, 0.12, 1.0),
		"dir": Vector3(0, 1, 0), "speed": [0.6, 1.8], "gravity": Vector3(0.2, 0.5, 0.0), "add": true, "low": true},
	# Lueurs turquoise qui flottent au-dessus de l'eau (crypte).
	"motes": {"amount": [60, 130, 220, 300], "life": 7.0, "size": 0.08, "color": Color(0.35, 0.95, 0.9, 1.0),
		"dir": Vector3(0, 1, 0), "speed": [0.05, 0.35], "gravity": Vector3(0.0, 0.05, 0.0), "add": true, "low": true},
	# Spores violettes qui s'élèvent (abîme).
	"spores": {"amount": [90, 180, 300, 420], "life": 8.0, "size": 0.1, "color": Color(0.75, 0.4, 1.0, 1.0),
		"dir": Vector3(0, 1, 0), "speed": [0.2, 0.6], "gravity": Vector3(0.0, 0.25, 0.0), "add": true, "low": true},
	# Poussière d'os soufflée par le vent (ossuaire).
	"dust": {"amount": [160, 340, 560, 800], "life": 6.0, "size": 0.16, "color": Color(0.85, 0.75, 0.55, 0.35),
		"dir": Vector3(1, 0.05, 0.3), "speed": [2.5, 4.5], "gravity": Vector3(0.4, -0.05, 0.1), "add": false, "low": true},
}

var _particles: GPUParticles3D
var _kind := ""
static var _soft: GradientTexture2D


func set_kind(kind: String) -> void:
	if kind == _kind:
		return
	_kind = kind
	if _particles:
		_particles.queue_free()
		_particles = null
	if not PRESETS.has(kind):
		return
	var c: Dictionary = PRESETS[kind]
	var q := GameData.graphics_quality()
	_particles = GPUParticles3D.new()
	_particles.amount = c.amount[q]
	_particles.lifetime = c.life
	_particles.preprocess = c.life
	_particles.local_coords = false
	_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particles.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 40, 80))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var low: bool = c.get("low", false)
	pm.emission_box_extents = Vector3(26.0, 3.0 if low else 7.0, 26.0)
	pm.direction = c.dir
	pm.spread = 25.0
	pm.initial_velocity_min = c.speed[0]
	pm.initial_velocity_max = c.speed[1]
	pm.gravity = c.gravity
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	pm.color = c.color
	_particles.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(c.size, c.size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_texture()
	if c.add:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	quad.material = mat
	_particles.draw_pass_1 = quad
	add_child(_particles)
	# Les particules « basses » naissent près du sol, les autres tombent d'en haut.
	_particles.position = Vector3(0, 1.5 if low else 7.0, 0)


func _process(_delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(_delta)
	Prof.add(&"decor", prof_t)


func _process_step(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	# Centré un peu devant la caméra : là où l'on regarde.
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	var p := cam.global_position + fwd.normalized() * 10.0
	global_position = Vector3(p.x, cam.global_position.y - 6.0, p.z)


static func _soft_texture() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.width = 32
		_soft.height = 32
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
	return _soft
