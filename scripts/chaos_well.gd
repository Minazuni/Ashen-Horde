extends Node3D
## Puits de chaos d'Étoile noire : attire les ennemis et les blesse par ticks.
## Créé par skills.gd après l'impact de Météore.

const TICK_INTERVAL := 0.25
const ATTRACT_SPEED := 3.0

var _radius := 5.0
var _duration := 3.0
var _tick_damage := 0.0
var _element := "chaos"
var _time_left := 0.0
var _tick_accum := 0.0

@onready var _mesh: MeshInstance3D = _build_visual()


func setup(center: Vector3, radius: float, duration: float, tick_damage: float, element: String) -> void:
	position = center
	_radius = radius
	_duration = duration
	_tick_damage = tick_damage
	_element = element
	_time_left = duration
	_tick_accum = 0.0


func _build_visual() -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = _radius
	mesh.bottom_radius = _radius
	mesh.height = 0.1
	mesh.radial_segments = 32
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.7, 0.45, 1.0, 0.35)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"dangers", prof_t)


func _physics_step(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		queue_free()
		return
	_tick_accum += delta
	if _tick_accum >= TICK_INTERVAL:
		_tick_accum -= TICK_INTERVAL
		_tick()
		_attract(TICK_INTERVAL)


func _tick() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.health > 0.0 and enemy.global_position.distance_to(global_position) <= _radius:
			enemy.take_damage(_tick_damage, Vector3.ZERO, _element)


func _attract(delta: float) -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(enemy) and enemy.health > 0.0 and not enemy.get("puppet"):
			var d = global_position - enemy.global_position
			d.y = 0.0
			var dist = d.length()
			if dist < 0.01 or dist > _radius:
				continue
			var force = d.normalized() * ATTRACT_SPEED * delta
			enemy.global_position += force
