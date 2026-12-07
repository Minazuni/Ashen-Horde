extends CPUParticles3D
## Effet de particules qui joue une fois puis se supprime.
## Au-delà de MAX_ALIVE effets en même temps, les nouveaux sont ignorés (performances).

const MAX_ALIVE := 25


func _ready() -> void:
	if get_tree().get_node_count_in_group("one_shot_fx") >= MAX_ALIVE:
		queue_free()
		return
	add_to_group("one_shot_fx")
	emitting = true
	finished.connect(queue_free)
