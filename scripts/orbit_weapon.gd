extends Node3D
## Couronne de flammes (amélioration de diamant) : des orbes ardents tournent
## autour du joueur et brûlent les ennemis qu'ils traversent.

var weapon: Node3D
var color := Color(1.0, 0.55, 0.2)
var orb_count := 3
var radius := 2.6
var spin_speed := 3.2
var hit_radius := 1.0
## Délai avant qu'un même ennemi puisse être brûlé à nouveau.
var hit_cooldown := 0.4
var damage_mult := 2.0

var _orbs: Array[Node3D] = []
var _angle := 0.0
var _last_hit := {}
var _time := 0.0


func _ready() -> void:
	position = Vector3(0, 1.0, 0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 6.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.22
	mesh.height = 0.44
	for i in orb_count:
		var orb := MeshInstance3D.new()
		orb.mesh = mesh
		orb.material_override = mat
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(orb)
		_orbs.append(orb)
		var trail := CPUParticles3D.new()
		trail.amount = 5
		trail.lifetime = 0.35
		trail.local_coords = false
		trail.gravity = Vector3.ZERO
		trail.initial_velocity_min = 0.0
		trail.initial_velocity_max = 0.2
		trail.scale_amount_min = 0.5
		trail.scale_amount_max = 0.9
		var spark := SphereMesh.new()
		spark.radius = 0.09
		spark.height = 0.18
		spark.material = mat
		trail.mesh = spark
		orb.add_child(trail)
	# Une seule lumière au centre : bien moins coûteux qu'une par orbe.
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.5
	light.omni_range = radius + 2.0
	add_child(light)


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"armes", prof_t)


func _physics_step(delta: float) -> void:
	_time += delta
	_angle += spin_speed * delta
	for i in _orbs.size():
		var a := _angle + TAU * i / _orbs.size()
		_orbs[i].position = Vector3(cos(a) * radius, sin(_time * 4.0 + i) * 0.15, sin(a) * radius)

	var damage: float = (weapon.damage if is_instance_valid(weapon) else 1.0) * damage_mult
	var r2 := hit_radius * hit_radius
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(enemy):
			continue
		var id := enemy.get_instance_id()
		if _time - _last_hit.get(id, -99.0) < hit_cooldown:
			continue
		for orb in _orbs:
			var d: Vector3 = enemy.global_position + Vector3.UP * 0.7 - orb.global_position
			if d.length_squared() < r2:
				_last_hit[id] = _time
				var push: Vector3 = (enemy.global_position - global_position).normalized() * 5.0
				enemy.take_damage(damage, push)
				break
	# Ménage de temps en temps dans la mémoire des coups.
	if _last_hit.size() > 300:
		_last_hit.clear()
