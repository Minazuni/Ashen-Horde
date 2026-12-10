extends SceneTree
## Planche des créatures (assets/models/creatures, réglées dans scripts/creatures.gd) :
## chacune vue de face (caméra en +Z : elle doit nous regarder) et de profil, à la
## taille du jeu à côté d'un squelette du jeu (style et taille de référence). Sauvée dans user://creatures_preview.png.
##   & $godot --path . --script res://tools/creature_preview.gd   (pas en --headless)

const Creatures := preload("res://scripts/creatures.gd")


const PER_ROW := 6
const SPACING := 3.6
const ROW_GAP := 3.2


## Place de la créature n (la -1 est le squelette de référence, en tête).
func _slot(n: int) -> Vector3:
	var k := n + 1
	return Vector3((k % PER_ROW) * SPACING, 0, -(k / PER_ROW) * ROW_GAP)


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
			mi.position = _slot(i) + Vector3(row * 1.6, 0, 0)
			# À droite : de profil (regarde vers +X).
			mi.rotation.y = 0.0 if row == 0 else PI * 0.5
			root.add_child(mi)
		var label := Label3D.new()
		label.text = ids[i]
		label.pixel_size = 0.01
		label.position = _slot(i) + Vector3(0.8, -0.3, 0.9)
		root.add_child(label)
	# Repère de style et de taille : un squelette du jeu, à l'échelle des ennemis.
	var ref: Node3D = load("res://assets/models/kaykit/skeletons/Skeleton_Minion.glb").instantiate()
	ref.scale = Vector3.ONE * 0.72
	ref.position = _slot(-1) + Vector3(1.6, 0, 0)
	root.add_child(ref)
	var cam := Camera3D.new()
	var rows := ceili((ids.size() + 1) / float(PER_ROW))
	var mid := Vector3((PER_ROW - 1) * SPACING * 0.5 + 0.8, 0.8, -(rows - 1) * ROW_GAP * 0.5)
	cam.position = mid + Vector3(0, rows * 1.5 + 1.0, rows * 2.6 + 4.0)
	cam.fov = 50.0
	root.add_child(cam)
	cam.look_at(mid)
	get_root().size = Vector2i(1920, 1080)
	for f in 6:
		await process_frame
	var path := ProjectSettings.globalize_path("user://creatures_preview.png")
	get_root().get_texture().get_image().save_png(path)
	print("PREVIEW ", path)
	quit()
