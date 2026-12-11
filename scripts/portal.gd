extends Node3D
## Portail laissé par un gardien vaincu : y entrer mène à la zone suivante.

signal entered

var color := Color(0.62, 0.8, 1.0)

var _player: Node3D
var _ring: Node3D
var _used := false
var _time := 0.0


func _ready() -> void:
	add_to_group("portal")
	_player = get_tree().get_first_node_in_group("player")

	var glow := StandardMaterial3D.new()
	glow.albedo_color = color
	glow.emission_enabled = true
	glow.emission = color
	glow.emission_energy_multiplier = 4.0

	var veil := StandardMaterial3D.new()
	veil.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	veil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	veil.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	veil.cull_mode = BaseMaterial3D.CULL_DISABLED
	veil.albedo_color = Color(color, 0.35)

	# Anneau vertical qui tourne sur lui-même.
	_ring = Node3D.new()
	_ring.position = Vector3(0, 1.9, 0)
	add_child(_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 1.45
	torus.outer_radius = 1.65
	_mesh(_ring, torus, glow, Vector3.ZERO, Vector3(PI / 2.0, 0, 0))
	var disc := CylinderMesh.new()
	disc.top_radius = 1.45
	disc.bottom_radius = 1.45
	disc.height = 0.02
	_mesh(_ring, disc, veil, Vector3.ZERO, Vector3(PI / 2.0, 0, 0))

	# Colonne de lumière visible de loin.
	var column := CylinderMesh.new()
	column.top_radius = 0.5
	column.bottom_radius = 1.2
	column.height = 30.0
	var column_mat := veil.duplicate() as StandardMaterial3D
	column_mat.albedo_color = Color(color, 0.08)
	_mesh(self, column, column_mat, Vector3(0, 15, 0), Vector3.ZERO)

	# Cercle au sol.
	var base := TorusMesh.new()
	base.inner_radius = 1.6
	base.outer_radius = 1.85
	_mesh(self, base, glow, Vector3(0, 0.03, 0), Vector3.ZERO)

	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 4.0
	light.omni_range = 9.0
	light.position = Vector3(0, 1.9, 0)
	add_child(light)

	var motes := CPUParticles3D.new()
	motes.amount = 18
	motes.lifetime = 2.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	motes.emission_ring_axis = Vector3.UP
	motes.emission_ring_radius = 1.7
	motes.emission_ring_inner_radius = 1.2
	motes.emission_ring_height = 0.1
	motes.direction = Vector3.UP
	motes.spread = 10.0
	motes.gravity = Vector3(0, 1.5, 0)
	motes.initial_velocity_min = 0.5
	motes.initial_velocity_max = 1.5
	var mote_mesh := SphereMesh.new()
	mote_mesh.radius = 0.04
	mote_mesh.height = 0.08
	mote_mesh.material = glow
	motes.mesh = mote_mesh
	add_child(motes)

	# Apparition : l'anneau grandit.
	_ring.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_ring, "scale", Vector3.ONE, 0.8) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"dangers", prof_t)


func _physics_step(delta: float) -> void:
	_time += delta
	_ring.rotation.y += 0.8 * delta
	_ring.position.y = 1.9 + sin(_time * 1.5) * 0.08
	if _used or not is_instance_valid(_player):
		return
	var d := _player.global_position - global_position
	if absf(d.y) < 3.0 and Vector2(d.x, d.z).length() < 1.8:
		_used = true
		entered.emit()


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
