extends SceneTree
## Outil : dans quel sens regardent les modèles ? (orteils devant les pieds)

func _init() -> void:
	for path in ["res://assets/models/kaykit/adventurers/Knight.glb", "res://assets/models/kaykit/skeletons/Skeleton_Minion.glb"]:
		var root: Node3D = load(path).instantiate()
		var sk: Skeleton3D = root.find_child("Skeleton3D", true, false)
		var foot := sk.get_bone_global_rest(sk.find_bone("foot.l")).origin
		var toe := sk.get_bone_global_rest(sk.find_bone("toes.l")).origin
		print("%s toe-foot=%s" % [path.get_file(), (toe - foot).snapped(Vector3.ONE * 0.01)])
		root.free()
	quit()
