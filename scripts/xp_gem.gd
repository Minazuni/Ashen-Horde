extends Node3D
## Gemme d'XP : flotte au sol, puis file vers le joueur quand il est assez proche.

@export var value := 1
@export var magnet_speed := 18.0

var _player: Node3D
var _attracted := false
var _time := randf() * TAU

@onready var _mesh: Node3D = $Mesh


func _ready() -> void:
	add_to_group("gems")
	_player = get_tree().get_first_node_in_group("player")
	if value > 1:
		_mesh.scale = Vector3.ONE * minf(1.0 + 0.15 * value, 2.0)


func _physics_process(delta: float) -> void:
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
			Sound.play("gem")
			queue_free()


## Aimant : la gemme file vers le joueur où qu'elle soit.
func attract() -> void:
	_attracted = true
