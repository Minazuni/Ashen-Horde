extends Node3D
## Objet ramassable posé au sol (cœur, aimant, bombe, bottes, arc).
## Construit en code : `Pickup.new()`, régler `kind`, puis l'ajouter à la scène.
## Le joueur le ramasse en passant dessus ; il disparaît au bout de 30 s.

const KINDS := {
	"heart": {"name": "Cœur", "color": Color(1.0, 0.22, 0.2), "weight": 30},
	"magnet": {"name": "Aimant", "color": Color(0.5, 0.75, 1.0), "weight": 15},
	"bomb": {"name": "Bombe", "color": Color(1.0, 0.5, 0.15), "weight": 20},
	"boots": {"name": "Bottes", "color": Color(0.45, 1.0, 0.5), "weight": 17},
	"bow": {"name": "Arc", "color": Color(1.0, 0.8, 0.35), "weight": 18},
	"gear_chest": {"name": "Coffre", "color": Color(1.0, 0.85, 0.3), "weight": 0},
}
const LIFETIME := 30.0
const PICKUP_DISTANCE := 1.4

var kind := "heart"

var _player: Node3D
var _time := randf() * TAU
var _age := 0.0
var _model: Node3D


static func random_kind() -> String:
	var total := 0
	for k in KINDS:
		total += KINDS[k].weight
	var roll := randi() % total
	for k in KINDS:
		roll -= KINDS[k].weight
		if roll < 0:
			return k
	return "heart"


func _ready() -> void:
	add_to_group("pickups")
	_player = get_tree().get_first_node_in_group("player")
	var color: Color = KINDS[kind].color
	_model = Node3D.new()
	add_child(_model)
	match kind:
		"heart": _build_heart(color)
		"magnet": _build_magnet(color)
		"bomb": _build_bomb(color)
		"boots": _build_boots(color)
		"bow": _build_bow(color)
		"gear_chest": _build_gear_chest(color)

	# Anneau lumineux au sol pour repérer l'objet de loin.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.55
	ring.outer_radius = 0.68
	_add_mesh(self, ring, _glow_mat(color, 2.5), Vector3(0, 0.03, 0))
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.6
	light.omni_range = 3.5
	light.position = Vector3(0, 0.8, 0)
	add_child(light)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"gemmes", prof_t)


func _physics_step(delta: float) -> void:
	_time += delta
	_age += delta
	_model.rotation.y += 1.8 * delta
	_model.position.y = 0.75 + sin(_time * 2.6) * 0.12
	# Clignote pendant les 5 dernières secondes.
	if _age > LIFETIME - 5.0:
		visible = fmod(_age * 6.0, 1.0) < 0.6
	if _age > LIFETIME:
		queue_free()
		return
	if not is_instance_valid(_player):
		return
	var d := _player.global_position - global_position
	if absf(d.y) < 2.0 and Vector2(d.x, d.z).length() < PICKUP_DISTANCE:
		var scene := get_tree().current_scene
		if scene.has_method("apply_pickup"):
			scene.apply_pickup(kind)
		Sound.play("pickup")
		queue_free()


# ---------- modèles ----------

func _build_heart(color: Color) -> void:
	var mat := _glow_mat(color, 1.6)
	var lobe := SphereMesh.new()
	lobe.radius = 0.17
	lobe.height = 0.34
	_add_mesh(_model, lobe, mat, Vector3(-0.12, 0.1, 0))
	_add_mesh(_model, lobe, mat, Vector3(0.12, 0.1, 0))
	var point := BoxMesh.new()
	point.size = Vector3(0.3, 0.3, 0.26)
	var m := _add_mesh(_model, point, mat, Vector3(0, -0.05, 0))
	m.rotation.z = PI / 4.0


func _build_magnet(color: Color) -> void:
	var red := _solid_mat(Color(0.7, 0.1, 0.08), 0.3)
	var tip := _glow_mat(color, 2.0)
	var arm := BoxMesh.new()
	arm.size = Vector3(0.12, 0.36, 0.12)
	_add_mesh(_model, arm, red, Vector3(-0.16, 0.06, 0))
	_add_mesh(_model, arm, red, Vector3(0.16, 0.06, 0))
	var bottom := BoxMesh.new()
	bottom.size = Vector3(0.44, 0.12, 0.12)
	_add_mesh(_model, bottom, red, Vector3(0, -0.16, 0))
	var cap := BoxMesh.new()
	cap.size = Vector3(0.13, 0.1, 0.13)
	_add_mesh(_model, cap, tip, Vector3(-0.16, 0.28, 0))
	_add_mesh(_model, cap, tip, Vector3(0.16, 0.28, 0))


func _build_bomb(color: Color) -> void:
	var body := SphereMesh.new()
	body.radius = 0.26
	body.height = 0.52
	_add_mesh(_model, body, _solid_mat(Color(0.08, 0.08, 0.09), 0.4), Vector3.ZERO)
	var fuse := CylinderMesh.new()
	fuse.top_radius = 0.03
	fuse.bottom_radius = 0.04
	fuse.height = 0.18
	_add_mesh(_model, fuse, _solid_mat(Color(0.45, 0.35, 0.2), 0.9), Vector3(0, 0.3, 0))
	var spark := SphereMesh.new()
	spark.radius = 0.06
	spark.height = 0.12
	_add_mesh(_model, spark, _glow_mat(color, 5.0), Vector3(0, 0.41, 0))


func _build_boots(color: Color) -> void:
	var leather := _solid_mat(Color(0.32, 0.2, 0.12), 0.8)
	var trim := _glow_mat(color, 1.5)
	for side in [-1.0, 1.0]:
		var leg := BoxMesh.new()
		leg.size = Vector3(0.14, 0.32, 0.16)
		_add_mesh(_model, leg, leather, Vector3(side * 0.12, 0.06, 0))
		var foot := BoxMesh.new()
		foot.size = Vector3(0.14, 0.1, 0.3)
		_add_mesh(_model, foot, leather, Vector3(side * 0.12, -0.14, 0.07))
		var band := BoxMesh.new()
		band.size = Vector3(0.16, 0.05, 0.18)
		_add_mesh(_model, band, trim, Vector3(side * 0.12, 0.2, 0))


func _build_gear_chest(color: Color) -> void:
	var base := BoxMesh.new()
	base.size = Vector3(0.5, 0.3, 0.4)
	_add_mesh(_model, base, _solid_mat(Color(0.5, 0.4, 0.25), 0.6), Vector3(0, -0.1, 0))
	var lid := BoxMesh.new()
	lid.size = Vector3(0.54, 0.15, 0.44)
	_add_mesh(_model, lid, _glow_mat(color, 1.5), Vector3(0, 0.12, 0))
	var band := BoxMesh.new()
	band.size = Vector3(0.56, 0.06, 0.46)
	_add_mesh(_model, band, _glow_mat(color, 3.0), Vector3(0, 0.0, 0))


func _build_bow(color: Color) -> void:
	var wood := _solid_mat(Color(0.42, 0.28, 0.14), 0.7)
	# Arc de cercle en petits segments.
	var steps := 7
	for i in steps:
		var a := lerpf(-1.1, 1.1, float(i) / float(steps - 1))
		var seg := BoxMesh.new()
		seg.size = Vector3(0.07, 0.14, 0.07)
		var m := _add_mesh(_model, seg, wood, Vector3(-cos(a) * 0.32 + 0.16, sin(a) * 0.32, 0))
		m.rotation.z = a
	var string := BoxMesh.new()
	string.size = Vector3(0.015, 0.6, 0.015)
	_add_mesh(_model, string, _glow_mat(color, 2.5), Vector3(0.12, 0, 0))
	var arrow := BoxMesh.new()
	arrow.size = Vector3(0.46, 0.02, 0.02)
	_add_mesh(_model, arrow, _glow_mat(color, 2.5), Vector3(-0.05, 0, 0))


# ---------- utilitaires ----------

func _add_mesh(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _glow_mat(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _solid_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m
