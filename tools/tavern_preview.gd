extends SceneTree
## Captures des plans de la Taverne 3D (scripts/tavern_layouts.gd) et de son décor
## (scripts/tavern_props.gd), dans user://tavern/ :
##   plan_<id>.png  vue de dessus avec les zones de service
##   vue_<id>.png   vue 3/4 en coupe (murs avant abaissés)
##   jeu_<id>.png   à hauteur de caméra de jeu, derrière un héros à l'entrée
##   decor.png      planche du décor, avec un héros pour l'échelle
##   & $godot --path . --script res://tools/tavern_preview.gd [-- --only=A]   (pas en --headless)

const Layouts := preload("res://scripts/tavern_layouts.gd")
const P := preload("res://scripts/tavern_props.gd")
const ModelStyle := preload("res://scripts/model_style.gd")

const OUT := "user://tavern/"

## Où se tient le héros pour la vue de jeu (regard vers le nord).
## Plusieurs points de vue par plan : [position du héros, lacet de la caméra en degrés].
const HERO_AT := {"A": [[Vector3(0, 0, -1.0), 0.0], [Vector3(6, 0, -3.5), 60.0]],
		"B": [[Vector3(0, 0, 4.0), 0.0], [Vector3(-2, 0, -1), -70.0]],
		"C": [[Vector3(0, 0, -3.0), 0.0], [Vector3(0, 0, 6.0), 0.0]]}


func _init() -> void:
	_run.call_deferred()


func _env(parent: Node, bright: bool) -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.045, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.68, 0.62) if bright else Color(0.55, 0.48, 0.45)
	e.ambient_light_energy = 1.1 if bright else 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.6
	e.glow_bloom = 0.05
	e.ssao_enabled = true
	we.environment = e
	parent.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 35, 0)
	sun.light_color = Color(0.75, 0.8, 1.0)
	sun.light_energy = 0.9 if bright else 0.35
	sun.shadow_enabled = true
	parent.add_child(sun)


func _shot(name: String) -> void:
	for f in 8:
		await process_frame
	var path := ProjectSettings.globalize_path(OUT + name)
	get_root().get_texture().get_image().save_png(path)
	print("SHOT ", path)


func _clear() -> void:
	for c in get_root().get_children():
		if c.name.begins_with("Shot"):
			c.free()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	get_root().size = Vector2i(1920, 1080)
	seed(7)
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	for id in Layouts.LAYOUTS:
		if only != "" and only != id and only != "decor":
			continue
		if only == "decor" or only == "pnj":
			break
		var L: Dictionary = Layouts.LAYOUTS[id]
		var c: Vector3 = L.center
		var s: Vector2 = L.size
		# Plan.
		var scene := Node3D.new()
		scene.name = "ShotPlan"
		get_root().add_child(scene)
		_env(scene, true)
		scene.add_child(Layouts.build(id, false, true))
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = maxf(s.y, s.x * 1080.0 / 1920.0) + 1.0
		cam.far = 200
		scene.add_child(cam)
		cam.position = c + Vector3(0, 60, 0)
		cam.rotation_degrees = Vector3(-90, 0, 0)
		_title(scene, L.name)
		await _shot("plan_%s.png" % id)
		_clear()
		# Vue 3/4.
		scene = Node3D.new()
		scene.name = "ShotVue"
		get_root().add_child(scene)
		_env(scene, false)
		scene.add_child(Layouts.build(id, true, false))
		cam = Camera3D.new()
		cam.fov = 40
		cam.far = 300
		scene.add_child(cam)
		var span := maxf(s.x, s.y)
		cam.position = c + Vector3(-span * 0.12, span * 1.0, span * 0.95)
		cam.look_at(c + Vector3(0, 0, 0.5))
		await _shot("vue_%s.png" % id)
		_clear()
		# Vues de jeu : caméra du jeu (tangage 25°, bras de 7,5 m), murs avant abaissés.
		var k := 0
		for view in HERO_AT[id]:
			k += 1
			scene = Node3D.new()
			scene.name = "ShotJeu"
			get_root().add_child(scene)
			_env(scene, false)
			scene.add_child(Layouts.build(id, true, false))
			var hero := P.hero_stand("Knight")
			hero.get_child(0).visible = false  # pas de socle
			hero.get_child(hero.get_child_count() - 1).visible = false
			var hp: Vector3 = view[0]
			var yaw := deg_to_rad(view[1])
			hero.position = hp + Vector3(0, -0.3, 0)
			hero.rotation.y = PI + yaw
			scene.add_child(hero)
			cam = Camera3D.new()
			cam.fov = 68
			cam.far = 200
			scene.add_child(cam)
			var pitch := deg_to_rad(25.0)
			var back := Vector3(sin(yaw), 0, cos(yaw)) * 7.5 * cos(pitch)
			cam.position = hp + back + Vector3(0, 1.5 + 7.5 * sin(pitch), 0)
			cam.look_at(hp + Vector3(0, 1.5, 0))
			await _shot("jeu_%s%d.png" % [id, k])
			_clear()
	if only == "" or only == "decor":
		await _decor()
	if only == "" or only == "pnj":
		await _npcs()
	quit()


## Les PNJ de face et de profil, à côté d'un héros (échelle), puis à leur poste.
func _npcs() -> void:
	var scene := Node3D.new()
	scene.name = "ShotPnj"
	get_root().add_child(scene)
	_env(scene, false)
	scene.add_child(P.plank_floor(14, 8))
	var back := P.wall(14, 4.0)
	back.position = Vector3(0, 0, -3)
	scene.add_child(back)
	P.light(scene, Vector3(0, 3, 3), Color(1.0, 0.75, 0.5), 2.5, 12.0)
	var ids := ["tavern_keeper", "blacksmith", "relic_keeper"]
	var names := ["Le tavernier", "Le forgeron", "La gardienne du Reliquaire"]
	var h := P.hero_stand("Knight")
	h.get_child(0).visible = false
	h.get_child(h.get_child_count() - 1).visible = false
	h.position = Vector3(-5.2, -0.3, 0)
	scene.add_child(h)
	for i in ids.size():
		for side in 2:
			var n := P.npc(ids[i])
			n.position = Vector3(-3.0 + i * 3.4 + side * 1.4, 0, 0)
			n.rotation_degrees.y = 0.0 if side == 0 else 90.0
			scene.add_child(n)
		var lab := Label3D.new()
		lab.text = names[i]
		lab.font_size = 48
		lab.pixel_size = 0.006
		lab.outline_size = 12
		lab.no_depth_test = true
		lab.position = Vector3(-2.3 + i * 3.4, 0.1, 1.4)
		lab.rotation_degrees = Vector3(-30, 0, 0)
		scene.add_child(lab)
	var cam := Camera3D.new()
	cam.fov = 45
	scene.add_child(cam)
	cam.position = Vector3(0.3, 3.0, 9.0)
	cam.look_at(Vector3(0.3, 1.0, 0))
	await _shot("pnj.png")
	_clear()


func _title(scene: Node3D, text: String) -> void:
	var cl := CanvasLayer.new()
	scene.add_child(cl)
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_size_override("font_size", 40)
	lab.add_theme_color_override("font_outline_color", Color.BLACK)
	lab.add_theme_constant_override("outline_size", 10)
	lab.position = Vector2(30, 20)
	cl.add_child(lab)


## Planche du décor : deux rangées, un héros pour l'échelle.
func _decor() -> void:
	var scene := Node3D.new()
	scene.name = "ShotDecor"
	get_root().add_child(scene)
	_env(scene, true)
	var floor := P.stone_floor(36, 30, Color(0.3, 0.28, 0.27))
	floor.position = Vector3(10, 0, 8)
	scene.add_child(floor)
	var rows := [
		[["counter", "Comptoir"], ["contract_board", "Tableau des contrats"], ["fireplace", "Cheminée"], ["reliquary", "Reliquaire"]],
		[["forge", "Forge"], ["ash_portal", "Portail des Cendres"], ["braises_brazier", "Brasero des Braises"], ["codex_lectern", "Codex"]],
		[["gear_chest", "Coffre"], ["table_round", "Table"], ["long_table", "Table longue"], ["chandelier", "Lustre"], ["barrel", "Tonneau"], ["crate", "Caisse"], ["central_hearth", "Foyer central"]],
	]
	var widths := {"counter": 7.0, "contract_board": 3.6, "fireplace": 4.0, "reliquary": 4.2, "forge": 5.0,
			"ash_portal": 5.0, "braises_brazier": 2.0, "codex_lectern": 3.0, "central_hearth": 4.4,
			"gear_chest": 1.8, "table_round": 3.0, "long_table": 3.6, "chandelier": 2.2, "barrel": 1.0, "crate": 1.0}
	var z := 0.0
	for row in rows:
		var total := 0.0
		for it in row:
			total += widths[it[0]] + 1.0
		var x := 10.0 - total * 0.5
		for it in row:
			var w: float = widths[it[0]]
			var n: Node3D = P.make(it[0])
			n.position = Vector3(x + w * 0.5, 1.8 if it[0] == "chandelier" else 0.0, z)
			scene.add_child(n)
			var lab := Label3D.new()
			lab.text = it[1]
			lab.font_size = 56
			lab.pixel_size = 0.006
			lab.outline_size = 14
			lab.no_depth_test = true
			lab.rotation_degrees = Vector3(-45, 0, 0)
			lab.position = Vector3(x + w * 0.5, 0.05, z + 2.0)
			scene.add_child(lab)
			x += w + 1.0
		z += 8.5
	var hero := P.hero_stand("Knight")
	hero.position = Vector3(-3.5, 0, 0.8)
	scene.add_child(hero)
	var cam := Camera3D.new()
	cam.fov = 40
	scene.add_child(cam)
	cam.position = Vector3(10, 24, 35)
	cam.look_at(Vector3(10, 0.5, 8.0))
	await _shot("decor.png")
	_clear()
	# Gros plans : trois services.
	for item in [["reliquary", Vector3(0, 0, 0)], ["forge", Vector3(0, 0, 0)], ["counter", Vector3(0, 0, 0)]]:
		scene = Node3D.new()
		scene.name = "ShotProche"
		get_root().add_child(scene)
		_env(scene, false)
		var fl := P.plank_floor(12, 10)
		scene.add_child(fl)
		var back := P.wall(12, 4.0)
		back.position = Vector3(0, 0, -2.6)
		scene.add_child(back)
		var n: Node3D = P.make(item[0])
		scene.add_child(n)
		var h := P.hero_stand("Knight")
		h.get_child(0).visible = false
		h.get_child(h.get_child_count() - 1).visible = false
		h.position = Vector3(-2.6, -0.3, 2.0)
		h.rotation_degrees.y = 160
		scene.add_child(h)
		cam = Camera3D.new()
		cam.fov = 50
		scene.add_child(cam)
		cam.position = Vector3(1.5, 4.2, 7.5)
		cam.look_at(Vector3(0, 1.2, 0))
		await _shot("proche_%s.png" % item[0])
		_clear()
