extends SceneTree
## Outil : taille (AABB) et maillages de chaque modèle KayKit.

func _init() -> void:
	var files := []
	for dir in ["adventurers", "skeletons", "halloween"]:
		for f in DirAccess.get_files_at("res://assets/models/kaykit/" + dir):
			if f.ends_with(".glb") or f.ends_with(".gltf"):
				files.append("res://assets/models/kaykit/%s/%s" % [dir, f])
	for path in files:
		var root: Node3D = load(path).instantiate()
		var box := AABB()
		var first := true
		var meshes := []
		for m in root.find_children("*", "MeshInstance3D", true, false):
			var t := _global(m)
			var b: AABB = t * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
			meshes.append(m.name)
		print("%s size=%s min_y=%.2f meshes=%s" % [path.get_file(), box.size.snapped(Vector3.ONE * 0.01), box.position.y, meshes if path.ends_with(".glb") else meshes.size()])
		root.free()
	quit()


func _global(n: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var c := n
	while c is Node3D:
		t = c.transform * t
		c = c.get_parent()
	return t
