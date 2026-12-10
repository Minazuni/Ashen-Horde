extends Node3D
## Écran de chargement du lancement : une petite scène 3D (sanctuaire aux bougies,
## voleuse encapuchonnée, squelettes dans l'ombre) pendant que l'écran titre se
## charge en arrière-plan. Passe à l'écran titre une fois la barre pleine.

const UI := preload("res://scripts/ui_style.gd")
const CharacterModel := preload("res://scripts/character_model.gd")
const ModelStyle := preload("res://scripts/model_style.gd")
const TITLE_SCENE := "res://scenes/title.tscn"
const ADV := "res://assets/models/kaykit/adventurers/%s.glb"
const SK := "res://assets/models/kaykit/skeletons/%s.glb"
const HW := "res://assets/models/kaykit/halloween/%s.gltf"
## Durée minimale d'affichage (s) : l'écran ne fait pas que clignoter.
const MIN_TIME := 2.8
const EYES := Color(1.0, 0.42, 0.12)
const TIPS := [
	"Les morts-vivants lâchent des âmes. Ramasse-les pour monter de niveau, puis choisis une bénédiction parmi trois.",
	"Ton arme frappe toute seule : concentre-toi sur tes déplacements et ne te laisse pas encercler.",
	"Maintiens la touche d'une compétence pour choisir sa zone ou sa direction, relâche pour la lancer.",
	"Le grimoire des bénédictions récapitule toutes les améliorations et leur rang maximum.",
	"Relève les défis : ils débloquent de nouveaux équipements à emporter.",
	"Jusqu'à six survivants peuvent affronter la horde ensemble en multijoueur.",
]

var _time := 0.0
var _shown := 0.0
var _min_time := MIN_TIME
var _switching := false
var _bar: ProgressBar
var _status: Label
var _rune: TextureRect
var _candle_lights: Array[OmniLight3D] = []


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if "--smoke-test" in OS.get_cmdline_user_args() or "--mp-host" in OS.get_cmdline_user_args() \
			or "--mp-join" in OS.get_cmdline_user_args():
		_min_time = 0.3
	Sound.music("menu")
	_build_scene()
	_build_ui()
	ResourceLoader.load_threaded_request(TITLE_SCENE)


func _process(delta: float) -> void:
	_time += delta
	# Flammes qui vacillent.
	for i in _candle_lights.size():
		var l := _candle_lights[i]
		l.light_energy = l.get_meta("base") + sin(_time * (8.0 + i * 3.0)) * 0.25 + sin(_time * 21.0 + i) * 0.12
	_rune.rotation = _time * 2.2
	_status.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(_time * 2.6))
	if _switching:
		return
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(TITLE_SCENE, progress)
	var real: float = 1.0 if status == ResourceLoader.THREAD_LOAD_LOADED else (progress[0] if progress.size() > 0 else 0.0)
	# La barre suit le chargement réel, sans aller plus vite que la durée minimale.
	var target := minf(real, _time / _min_time)
	_shown = move_toward(_shown, target, delta * 1.5)
	_bar.value = _shown
	if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_switching = true
		get_tree().change_scene_to_file(TITLE_SCENE)
	elif status == ResourceLoader.THREAD_LOAD_LOADED and _shown >= 1.0:
		_switching = true
		_status.text = "LE BROUILLARD SE LÈVE…"
		# Une image de plus pour afficher le texte avant la mise en place de l'écran titre.
		await get_tree().process_frame
		await get_tree().process_frame
		if "--smoke-test" in OS.get_cmdline_user_args():
			var path := ProjectSettings.globalize_path("user://smoke_boot.png")
			get_viewport().get_texture().get_image().save_png(path)
			print("SMOKE screenshot=", path)
		get_tree().change_scene_to_packed(ResourceLoader.load_threaded_get(TITLE_SCENE))


# ---------- scène 3D ----------

func _build_scene() -> void:
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.035, 0.035, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.32, 0.36, 0.48)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 1.1
	e.fog_enabled = true
	e.fog_light_color = Color(0.11, 0.12, 0.16)
	e.fog_density = 0.035
	e.fog_sky_affect = 1.0
	e.glow_enabled = true
	e.glow_intensity = 0.9
	e.glow_bloom = 0.08
	we.environment = e
	add_child(we)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.09, 0.085, 0.08)
	gm.roughness = 1.0
	ground.material_override = gm
	add_child(ground)

	_prop("shrine_candles", Vector3(0, 0, -2.0), 0.0, 1.4)
	_prop("tree_dead_large_decorated", Vector3(-4.5, 0, -4.0), 20.0, 1.0, "wood")
	_prop("pillar", Vector3(2.6, 0, -2.4), 0.0)
	_prop("pillar", Vector3(-2.6, 0, -2.4), 0.0)
	_prop("candle_triple", Vector3(1.2, 0, -0.8), 0.0)
	_prop("candle_melted", Vector3(-1.4, 0, -0.4), 0.0)
	_prop("gravestone", Vector3(3.8, 0, -1.0), -20.0)
	_prop("grave_B", Vector3(-3.4, 0, 0.4), 25.0)
	_prop("fence_seperate_broken", Vector3(4.5, 0, -6.0), 0.0)

	var hero: Node3D = CharacterModel.new()
	add_child(hero)
	hero.setup(ADV % "Rogue_Hooded", 1.0, "hero", {}, ["Knife_Offhand", "1H_Crossbow", "Knife", "Throwable"])
	hero.position = Vector3(-0.6, 0, 0.6)
	# Le modèle regarde vers -Z : on le tourne vers la caméra, de trois quarts.
	hero.rotation.y = deg_to_rad(25.0) + PI
	hero.play("Idle", 0.0)
	for s in [["Skeleton_Warrior", Vector3(2.0, 0, -3.6), -15.0], ["Skeleton_Minion", Vector3(-6.0, 0, -9.0), 10.0],
			["Skeleton_Minion", Vector3(5.5, 0, -10.0), -20.0], ["Skeleton_Mage", Vector3(1.0, 0, -12.0), 5.0]]:
		var sk: Node3D = CharacterModel.new()
		add_child(sk)
		sk.setup(SK % s[0], 1.0, "undead")
		sk.position = s[1]
		sk.rotation.y = deg_to_rad(s[2]) + PI
		for mi in sk.model.find_children("*_Eyes", "MeshInstance3D", true, false):
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, ModelStyle.eye_material(EYES))
		sk.play("Idle", 0.0, randf_range(0.8, 1.1))
		if sk.anim:
			sk.anim.seek(randf() * 2.0, true)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.5, 0.6, 1.0)
	moon.light_energy = 0.8
	moon.rotation_degrees = Vector3(-30, 170, 0)
	moon.shadow_enabled = true
	add_child(moon)
	_candle(Vector3(0, 1.6, -1.4), 4.5, 6.0)
	_candle(Vector3(0.6, 1.0, 1.4), 2.2, 4.0)

	var cam := Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.look_at_from_position(Vector3(0.4, 1.0, 5.6), Vector3(-0.2, 1.6, -1.5))
	cam.current = true


func _prop(name: String, pos: Vector3, rot_y: float, scale := 1.0, style := "prop") -> void:
	var p: Node3D = (load(HW % name) as PackedScene).instantiate()
	add_child(p)
	p.position = pos
	p.rotation_degrees.y = rot_y
	p.scale = Vector3.ONE * scale
	ModelStyle.apply(p, style)


func _candle(pos: Vector3, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.55, 0.2)
	l.light_energy = energy
	l.omni_range = rng
	l.position = pos
	l.shadow_enabled = true
	l.set_meta("base", energy)
	add_child(l)
	_candle_lights.append(l)


# ---------- interface ----------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var bottom := UI.scrim(PackedFloat32Array([0.0, 0.35, 1.0]), PackedFloat32Array([0.97, 0.9, 0.0]), true)
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -300
	var top := UI.scrim(PackedFloat32Array([0.0, 1.0]), PackedFloat32Array([0.0, 0.8]), true)
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_bottom = 150
	UI.attach_embers(root, 24)

	var logo := VBoxContainer.new()
	logo.add_theme_constant_override("separation", 2)
	root.add_child(logo)
	logo.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	logo.offset_left = 72
	logo.offset_top = 48
	logo.add_child(UI.serif_label("ASHEN HORDE", 38, UI.GOLD, 900, 2))
	logo.add_child(UI.serif_label("Survis à la nuit sans fin", 18, UI.BONE_DIM, 400, 0, true))

	# Conseil, au-dessus de la barre.
	var tip := VBoxContainer.new()
	tip.add_theme_constant_override("separation", 8)
	root.add_child(tip)
	tip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	tip.offset_left = 72
	tip.offset_right = 860
	tip.offset_top = -210
	tip.offset_bottom = -118
	tip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tip.alignment = BoxContainer.ALIGNMENT_END
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	tip.add_child(head)
	var gem := TextureRect.new()
	gem.texture = UI.diamond_texture(10)
	gem.modulate = UI.SOUL
	gem.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	head.add_child(gem)
	head.add_child(UI.serif_label("CONSEIL", 13, UI.SOUL, 600, 5))
	var text := UI.serif_label(TIPS.pick_random(), 22, UI.BONE, 400)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(760, 0)
	tip.add_child(text)

	# Barre de chargement et son état.
	var bar_box := VBoxContainer.new()
	bar_box.add_theme_constant_override("separation", 12)
	root.add_child(bar_box)
	bar_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar_box.offset_left = 72
	bar_box.offset_right = -72
	bar_box.offset_top = -92
	bar_box.offset_bottom = -48
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	bar_box.add_child(row)
	_rune = TextureRect.new()
	_rune.texture = UI.diamond_texture(14)
	_rune.modulate = UI.GOLD
	_rune.custom_minimum_size = Vector2(14, 14)
	_rune.pivot_offset = Vector2(7, 7)
	_rune.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_rune)
	_status = UI.serif_label("LES MORTS SE RELÈVENT…", 15, UI.GOLD, 600, 4)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	var zone: String = GameData.Maps.MAPS[0].get("name", "")
	row.add_child(UI.serif_label(zone.to_upper(), 13, UI.BONE_DIM, 600, 3))
	_bar = UI.progress_bar(0.0, 1.0, UI.EMBER)
	_bar.custom_minimum_size = Vector2(0, 6)
	_bar.step = 0.0
	bar_box.add_child(_bar)
