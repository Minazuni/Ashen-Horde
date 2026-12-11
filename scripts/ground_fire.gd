extends Node3D
## Flaque de feu au sol (Légendaires Cœur de magma, Bottes du pendu).
## Un seul nœud gère jusqu'à MAX_POOLS flaques, dessinées par MultiMesh.

const Terrain := preload("res://scripts/terrain.gd")
const MAX_POOLS := 24
const TICK_INTERVAL := 0.25

var _positions: Array[Vector3] = []
var _radii: Array[float] = []
var _times: Array[float] = []
var _tick_damages: Array[float] = []
var _elements: Array[String] = []
var _visual_only: Array[bool] = []

var _mmi: MultiMeshInstance3D
var _time_accum := 0.0


static func get_for(main: Node) -> Node:
	var existing := main.get_node_or_null("GroundFire")
	if existing:
		return existing
	var gf: Node3D = load("res://scripts/ground_fire.gd").new()
	gf.name = "GroundFire"
	main.add_child(gf)
	return gf


func _ready() -> void:
	_mmi = MultiMeshInstance3D.new()
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.custom_aabb = AABB(Vector3(-1000, -10, -1000), Vector3(2000, 100, 2000))
	add_child(_mmi)

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.instance_count = MAX_POOLS
	multimesh.visible_instance_count = 0

	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.albedo_color = Color(1.0, 0.45, 0.1, 0.35)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.45, 0.1)
	material.emission_energy_multiplier = 2.0

	multimesh.mesh = quad
	_mmi.multimesh = multimesh
	add_to_group("ground_fire")


func add(pos: Vector3, radius: float, duration: float, tick_damage: float, element := "fire", visual_only := false) -> void:
	if not visual_only and Net.game:
		Net.game.send_fx("fire_pool", [pos, radius, duration])
	if _positions.size() >= MAX_POOLS:
		# Remplace la plus ancienne, à l'index 0.
		for i in range(_positions.size() - 1):
			_positions[i] = _positions[i + 1]
			_radii[i] = _radii[i + 1]
			_times[i] = _times[i + 1]
			_tick_damages[i] = _tick_damages[i + 1]
			_elements[i] = _elements[i + 1]
			_visual_only[i] = _visual_only[i + 1]
		_positions.resize(_positions.size() - 1)
		_radii.resize(_radii.size() - 1)
		_times.resize(_times.size() - 1)
		_tick_damages.resize(_tick_damages.size() - 1)
		_elements.resize(_elements.size() - 1)
		_visual_only.resize(_visual_only.size() - 1)
	_positions.append(pos)
	_radii.append(radius)
	_times.append(duration)
	_tick_damages.append(tick_damage)
	_elements.append(element)
	_visual_only.append(visual_only)


func pool_count() -> int:
	return _positions.size()


func _process(delta: float) -> void:
	var prof_t := Prof.t()
	_process_step(delta)
	Prof.add(&"dangers", prof_t)


func _process_step(delta: float) -> void:
	_time_accum += delta
	if _time_accum >= TICK_INTERVAL:
		_time_accum -= TICK_INTERVAL
		_tick_pools()
	_update_visuals()


func _tick_pools() -> void:
	for i in range(_times.size() - 1, -1, -1):
		_times[i] -= TICK_INTERVAL
		if _times[i] <= 0.0:
			_remove_index(i)
			continue
		if _visual_only[i]:
			continue
		var pos: Vector3 = _positions[i]
		var radius: float = _radii[i]
		var damage: float = _tick_damages[i]
		var element: String = _elements[i]
		var r2 := radius * radius
		for enemy in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(enemy) and enemy.health > 0.0 and enemy.global_position.distance_squared_to(pos) <= r2:
				enemy.take_damage(damage, Vector3.ZERO, element)


func _remove_index(i: int) -> void:
	var last := _positions.size() - 1
	_positions[i] = _positions[last]
	_radii[i] = _radii[last]
	_times[i] = _times[last]
	_tick_damages[i] = _tick_damages[last]
	_elements[i] = _elements[last]
	_visual_only[i] = _visual_only[last]
	_positions.resize(last)
	_radii.resize(last)
	_times.resize(last)
	_tick_damages.resize(last)
	_elements.resize(last)
	_visual_only.resize(last)


func _update_visuals() -> void:
	if _mmi.multimesh.instance_count < _positions.size():
		_mmi.multimesh.instance_count = _positions.size()
	for i in _positions.size():
		var t := _pool_transform(i)
		_mmi.multimesh.set_instance_transform(i, t)
	_mmi.multimesh.visible_instance_count = _positions.size()


func _pool_transform(i: int) -> Transform3D:
	var pos := Terrain.on_ground(_positions[i])
	var radius := _radii[i]
	var basis := Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(radius, radius, 1.0))
	return Transform3D(basis, pos)


## Vrai si une flaque de glace active couvre la position `pos`.
func has_ice_pool(pos: Vector3) -> bool:
	for i in _positions.size():
		if _visual_only[i]:
			continue
		if _elements[i] == "ice" and pos.distance_to(_positions[i]) <= _radii[i]:
			return true
	return false
