extends Node3D
## Gemme d'XP : flotte au sol, puis file vers le joueur quand il est assez proche.

@export var value := 1
@export var magnet_speed := 18.0

var _player: Node3D
var _attracted := false
var _time := randf() * TAU

@onready var _mesh: Node3D = $Mesh


## Âme teintée (âmes dorées des événements) : matériau propre, seulement si `tinted`.
var tint_color := Color(0.75, 0.88, 1.0)
var tinted := false

func _ready() -> void:
	add_to_group("gems")
	_player = get_tree().get_first_node_in_group("player")
	if value > 1:
		_mesh.scale = Vector3.ONE * minf(1.0 + 0.15 * value, 2.0)
	if tinted:
		_apply_tint()


func _apply_tint() -> void:
	var core := get_node_or_null("Mesh/Core") as MeshInstance3D
	var halo := get_node_or_null("Mesh/Halo") as MeshInstance3D
	if core:
		var m := StandardMaterial3D.new()
		m.albedo_color = tint_color
		m.emission_enabled = true
		m.emission = tint_color
		m.emission_energy_multiplier = 5.0
		core.material_override = m
	if halo:
		var m2 := StandardMaterial3D.new()
		m2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m2.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m2.albedo_color = Color(tint_color.r, tint_color.g, tint_color.b, 0.35)
		halo.material_override = m2


func _physics_process(delta: float) -> void:
	var prof_t := Prof.t()
	_physics_step(delta)
	Prof.add(&"gemmes", prof_t)


func _physics_step(delta: float) -> void:
	_time += delta
	_mesh.rotation.y += 2.5 * delta
	_mesh.position.y = 0.4 + sin(_time * 3.0) * 0.1
	if not is_instance_valid(_player):
		return

	var target := _player.global_position + Vector3.UP * 0.8
	if not _attracted and global_position.distance_to(target) < _player.pickup_radius:
		_attracted = true
	if _attracted:
		magnet_speed += 25.0 * delta
		global_position = global_position.move_toward(target, magnet_speed * delta)
		if global_position.distance_to(target) < 0.6:
			_player.add_xp(value)
			if _player.get("soul_lantern"):
				_player.heal(0.2)
			_check_drowned_lantern()
			Sound.play("gem")
			queue_free()


## Aimant : la gemme file vers le joueur où qu'elle soit.
func attract() -> void:
	_attracted = true


## Lanterne des noyés : chaque âme ramassée charge la lanterne du joueur.
func _check_drowned_lantern() -> void:
	var main: Node = get_tree().current_scene
	if main.get("drowned_lantern"):
		main.lantern_charge += 1
		if main.lantern_charge >= 60:
			main.lantern_charge = 0
			var weapon: Node = main._weapon
			var saved_element: String = weapon.element
			weapon.element = "chaos"
			var dirs := PackedVector3Array()
			for i in 12:
				dirs.append(Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 12.0))
			weapon.fire_volley(dirs)
			weapon.element = saved_element
			if main.get("mythic_trace"):
				main.mythic_fired_once("drowned_lantern")
