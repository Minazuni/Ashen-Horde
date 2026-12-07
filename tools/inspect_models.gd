extends SceneTree
## Outil : affiche l'arbre et les animations des modèles (godot --headless -s tools/inspect_models.gd).

func _init() -> void:
	for path in ["res://assets/models/kaykit/adventurers/Knight.glb", "res://assets/models/kaykit/skeletons/Skeleton_Warrior.glb"]:
		var scene: PackedScene = load(path)
		var root := scene.instantiate()
		print("== ", path)
		_dump(root, 0)
		var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
		if ap:
			print("ANIMS ", ap.get_animation_list())
		var sk: Skeleton3D = root.find_child("*", true, false) as Skeleton3D
		for s in root.find_children("*", "Skeleton3D", true, false):
			var names := []
			for i in s.get_bone_count():
				names.append(s.get_bone_name(i))
			print("BONES ", names)
		root.free()
	quit()


func _dump(n: Node, depth: int) -> void:
	if depth > 4:
		return
	var extra := ""
	if n is MeshInstance3D:
		var aabb: AABB = n.get_aabb()
		extra = " aabb=%s" % aabb.size
	print("  ".repeat(depth), n.name, " (", n.get_class(), ")", extra)
	for c in n.get_children():
		_dump(c, depth + 1)
