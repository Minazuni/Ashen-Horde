extends SceneTree
## Planche des créatures (assets/models/creatures, réglées dans scripts/creatures.gd) :
## chacune vue de face (caméra en +Z : elle doit nous regarder) et de profil, à la
## taille du jeu à côté d'un repère de 1,8 m. Sauvée dans user://creatures_preview.png.
##   & $godot --path . --script res://tools/creature_preview.gd   (pas en --headless)

const Creatures := preload("res://scripts/creatures.gd")


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var ids: Array = Creatures.MODELS.keys()
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.32, 0.33, 0.36)
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	root.add_child(sun)
	var spacing := 3.4
	for i in ids.size():
		var d: Dictionary = Creatures.data(ids[i])
		if d.is_empty():
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = d.albedo
		for row in 2:
			var mi := MeshInstance3D.new()
			mi.mesh = d.mesh
			mi.material_override = mat
			mi.position = Vector3(i * spacing + row * 1.6, 0, 0)
			# À droite : de profil (regarde vers +X).
			mi.rotation.y = 0.0 if row == 0 else PI * 0.5
			root.add_child(mi)
		var label := Label3D.new()
		label.text = ids[i]
		label.pixel_size = 0.006
		label.position = Vector3(i * spacing + 0.8, -0.3, 0.8)
		root.add_child(label)
	var ref := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 1.8, 0.1)
	ref.mesh = box
	ref.position = Vector3(-1.4, 0.9, 0)
	root.add_child(ref)
	var cam := Camera3D.new()
	var width := maxf(ids.size() * spacing, 5.0)
	var mid := (ids.size() - 1) * spacing * 0.5 + 0.8
	cam.position = Vector3(mid, 1.6, width * 0.62 + 1.0)
	root.add_child(cam)
	cam.look_at(Vector3(mid, 0.8, 0.0))
	get_root().size = Vector2i(1600, 900)
	for f in 6:
		await process_frame
	var path := ProjectSettings.globalize_path("user://creatures_preview.png")
	get_root().get_texture().get_image().save_png(path)
	print("PREVIEW ", path)
	quit()
