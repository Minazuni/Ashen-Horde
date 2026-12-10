extends SceneTree
## Arbre, taille (AABB) et matériaux des créatures générées (assets/models/creatures).
## & $godot --headless --path . --script res://tools/inspect_creatures.gd


func _init() -> void:
	var dir := DirAccess.open("res://assets/models/creatures")
	for f in dir.get_files():
		if not f.ends_with(".glb"):
			continue
		var scene: PackedScene = load("res://assets/models/creatures/" + f)
		var root := scene.instantiate()
		print("== ", f)
		_walk(root, Transform3D.IDENTITY, 1)
		root.free()
	quit()


func _walk(n: Node, parent: Transform3D, depth: int) -> void:
	var t := parent
	if n is Node3D:
		t = parent * n.transform
	var line := "  ".repeat(depth) + n.name + " (" + n.get_class() + ")"
	if n is MeshInstance3D:
		var m: Mesh = n.mesh
		var aabb := t * m.get_aabb()
		line += " surf=%d aabb=%s" % [m.get_surface_count(), aabb]
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			var arrays := m.surface_get_arrays(s)
			line += " | v=%d mat=%s" % [(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), mat]
			if mat is BaseMaterial3D:
				line += " tex=%s" % [mat.albedo_texture]
	print(line)
	for c in n.get_children():
		_walk(c, t, depth + 1)
