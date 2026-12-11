extends Node3D
## Écran titre : menu principal, choix de la classe et liste des défis.
## Le décor de l'arène tourne lentement en fond.

const UI := preload("res://scripts/ui_style.gd")
const SettingsMenu := preload("res://scripts/settings_menu.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Contracts := preload("res://scripts/contracts.gd")
const Braises := preload("res://scripts/braises.gd")
const Gear := preload("res://scripts/gear.gd")
const Mythics := preload("res://scripts/mythics.gd")
const Mastery := preload("res://scripts/mastery.gd")
const TavernHub := preload("res://scripts/tavern_hub.gd")
var _settings: Control
const NpcUI := preload("res://scripts/npc_ui.gd")
const HoverCard := preload("res://scripts/hover_card.gd")
const Maps := preload("res://scripts/maps.gd")
const GAME_SCENE := "res://scenes/main.tscn"
const CharacterModel := preload("res://scripts/character_model.gd")
const ModelStyle := preload("res://scripts/model_style.gd")
const Terrain := preload("res://scripts/terrain.gd")
const SKELETON_MODEL := "res://assets/models/kaykit/skeletons/%s.glb"
const PROP_MODEL := "res://assets/models/kaykit/halloween/%s.gltf"
## Horde du menu d'accueil, autour du héros (placé en 0, 0) : modèle, x, z, échelle.
const HORDE := [
	["Skeleton_Warrior", 1.6, -1.8, 0.8], ["Skeleton_Minion", 2.4, -0.4, 0.72],
	["Skeleton_Mage", 3.0, -3.0, 0.74], ["Skeleton_Rogue", -1.6, -2.4, 0.72],
	["Skeleton_Minion", -2.7, -4.0, 0.72], ["Skeleton_Warrior", 0.6, -4.8, 0.8],
	["Skeleton_Minion", 4.0, -5.2, 0.72], ["Skeleton_Rogue", -0.8, -6.8, 0.72],
	["Skeleton_Minion", 2.3, -7.6, 0.72], ["Skeleton_Mage", -3.6, -7.0, 0.74],
]
const HORDE_EYES := Color(1.0, 0.42, 0.12)

var _orbit := 0.6
var _time := 0.0
## 1 = plan fixe du menu d'accueil, 0 = caméra qui tourne autour du héros.
var _menu_blend := 1.0
var _horde: Node3D
var _lantern: OmniLight3D
var _main_view: Control
var _class_view: Control
var _challenge_view: Control
var _codex_view: Control
var _guide_view: Control
var _mp_view: Control
var _braises_view: Control
var _tavern_view: Control
var _inspect_box: VBoxContainer
var _inspected := ""
var _footer_box: VBoxContainer
var _class_group := ButtonGroup.new()
## Classe fixée par un clic ("" = aucune : le survol change la fiche).
var _locked_class := ""
var _pins := {}
var _class_hint: Label
var _tavern_balance: Label
var _tavern_prompt: Label
## Taverne 3D (créée à la première visite) ; vraie tant qu'on y est, écrans d'échoppe compris.
var _hub: Node3D
var _in_tavern := false
var _hub_class := ""
var _tavern_total: Label
var _relic_view: Control
var _forge_ashes: Label
var _relic_scroll: ScrollContainer
var _relic_content: VBoxContainer
var _relic_balance: Label
var _contracts_view: Control
var _contracts_content: VBoxContainer
## Vue de choix d'un objet porté (appelée depuis la fiche de classe).
var _gear_picker_view: Control
var _gear_picker_content: VBoxContainer
var _gear_pick_index := 0
## Vue Forge (taverne).
var _forge_view: Control
var _forge_content: VBoxContainer
var _salvage_confirm_uid := -1

@onready var _camera: Camera3D = $Camera3D
@onready var _knight: Node3D = $Knight
@onready var _ui: CanvasLayer = $UI


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Sound.music("menu")
	_build_horde()
	_main_view = _build_main_view()
	_class_view = _build_class_view()
	_challenge_view = _build_challenge_view()
	_codex_view = _build_codex_view()
	_guide_view = _build_guide_view()
	_tavern_view = _build_tavern_view()
	_relic_view = _build_relic_view()
	_contracts_view = _build_contracts_view()
	_braises_view = _build_braises_view()
	_gear_picker_view = _build_gear_picker_view()
	_forge_view = _build_forge_view()
	_mp_view = _build_mp_view()
	_settings = SettingsMenu.new()
	_ui.add_child(_settings)
	_settings.closed.connect(func() -> void:
		var b := _main_view.find_child("Settings", true, false) as Button
		if b and _main_view.visible:
			b.grab_focus())
	var hover_card := HoverCard.new()
	_ui.add_child(hover_card)
	hover_card.hide_card()
	HoverCard.current = hover_card
	_show(_mp_view if Net.active or Net.last_error != "" else _main_view)
	_update_knight_look(GameData.selected_class)
	if "--smoke-test" in OS.get_cmdline_user_args():
		_run_smoke_test()
	if "--tavern-test" in OS.get_cmdline_user_args():
		_run_tavern_test()
	if "--mp-host" in OS.get_cmdline_user_args():
		_mp_test_lobby(true)
	elif "--mp-join" in OS.get_cmdline_user_args():
		_mp_test_lobby(false)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mp-bench="):
			_mp_bench_lobby(int(a.substr(11)))
		elif a == "--mp-bench-join":
			_mp_bench_lobby(0)


func _process(delta: float) -> void:
	_orbit += delta * 0.06
	_time += delta
	var orbit_pos := Vector3(sin(_orbit) * 9.0, 3.2, cos(_orbit) * 9.0)
	var orbit_target := Vector3(0, 1.4, 0)
	# Menu d'accueil : plan fixe, bas et proche, le héros à droite face à la horde
	# (le menu occupe la gauche). Léger balancement pour garder la scène vivante.
	var ground := Terrain.height(0.0, 0.0)
	var menu_pos := Vector3(-0.9 + sin(_time * 0.25) * 0.12, ground + 1.2 + sin(_time * 0.18) * 0.04, 6.6)
	var menu_target := Vector3(-1.9, ground + 1.05, -1.0)
	var goal := 1.0 if _main_view.visible else 0.0
	_menu_blend = move_toward(_menu_blend, goal, delta * 1.6)
	var k := smoothstep(0.0, 1.0, _menu_blend)
	_camera.fov = lerpf(55.0, 40.0, k)
	_camera.look_at_from_position(orbit_pos.lerp(menu_pos, k), orbit_target.lerp(menu_target, k))
	if _horde:
		_horde.visible = k > 0.5
		if _lantern:
			_lantern.light_energy = 2.6 + sin(_time * 9.0) * 0.18 + sin(_time * 23.0) * 0.1


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and _tavern_view.visible:
		_leave_tavern()
	elif event.is_action_pressed("ui_cancel") and not _main_view.visible:
		_show(_mp_view if Net.active and _class_view.visible else _main_view)


func _show(view: Control) -> void:
	if HoverCard.current != null:
		HoverCard.current.hide_card()
	# Dans la Taverne, « retour au menu » ramène dans la salle ; on n'en sort que par Échap.
	if _in_tavern and view == _main_view:
		view = _tavern_view
	if view == _tavern_view and not _in_tavern:
		_enter_tavern()
	if _hub:
		_hub.set_active(_in_tavern, view == _tavern_view)
		if view == _tavern_view and _hub_class != GameData.selected_class:
			_hub_class = GameData.selected_class
			_hub.set_class(GameData.get_class_data(_hub_class))
	for v in [_main_view, _class_view, _challenge_view, _codex_view, _guide_view, _tavern_view, _relic_view, _mp_view, _braises_view, _contracts_view, _gear_picker_view, _forge_view]:
		v.visible = v == view
	if view == _guide_view:
		_guide_view.setup()
	if view == _class_view:
		# Ouvre sur la dernière classe jouée (et met son bouton en focus).
		_inspected = ""
		_locked_class = ""
		_inspect(GameData.selected_class)
		_update_class_lock()
		return
	if view == _mp_view:
		_refresh_mp()
	if view == _tavern_view:
		_refresh_tavern()
	if view == _relic_view:
		_refresh_relic_content()
	if view == _contracts_view:
		_refresh_contracts_view()
	if view == _braises_view:
		_refresh_braises_view()
	if view == _gear_picker_view:
		_refresh_gear_picker_view()
	if view == _forge_view:
		_refresh_forge_view()
	var first := _first_button(view)
	if first:
		first.grab_focus()


func _first_button(node: Node) -> Button:
	for child in node.get_children():
		if child is Button and not child.disabled:
			return child
		var found := _first_button(child)
		if found:
			return found
	return null


func _start_game(class_id: String) -> void:
	GameData.selected_class = class_id
	GameData.prepare_solo_run()
	GameData.reset_run_maps()
	get_tree().change_scene_to_file(GAME_SCENE)


func _update_knight_look(class_id: String) -> void:
	var c := GameData.get_class_data(class_id)
	_knight.apply_class(c)
	_knight.get_node("Visual/Model").process_mode = Node.PROCESS_MODE_ALWAYS


func _full_rect() -> Control:
	var root := Control.new()
	_ui.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


# ---------- menu principal ----------

## Horde de squelettes aux yeux de braise autour du héros, une lanterne et des
## bougies : le tableau du menu d'accueil (caché quand la caméra tourne).
func _build_horde() -> void:
	_horde = Node3D.new()
	_horde.name = "Horde"
	add_child(_horde)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for h in HORDE:
		var sk: Node3D = CharacterModel.new()
		_horde.add_child(sk)
		sk.setup(SKELETON_MODEL % h[0], h[3], "undead")
		sk.position = Vector3(h[1], Terrain.height(h[1], h[2]), h[2])
		# Tournés vers le héros, avec un léger écart pour casser l'alignement.
		sk.look_at(Vector3(0, sk.position.y, 0) + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(0.5, 2.0)))
		for mi in sk.model.find_children("*_Eyes", "MeshInstance3D", true, false):
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, ModelStyle.eye_material(HORDE_EYES))
		sk.play("Idle", 0.0, rng.randf_range(0.8, 1.1))
		if sk.anim:
			sk.anim.seek(rng.randf_range(0.0, 2.0), true)
	for p in [["candle_triple", -0.9, 0.9, 0.0, 0.55], ["gravestone", -2.4, -1.2, 20.0, 1.0]]:
		var prop: Node3D = (load(PROP_MODEL % p[0]) as PackedScene).instantiate()
		_horde.add_child(prop)
		prop.position = Vector3(p[1], Terrain.height(p[1], p[2]), p[2])
		prop.rotation_degrees.y = p[3]
		prop.scale = Vector3.ONE * p[4]
		ModelStyle.apply(prop, "prop")
	# Lumière chaude des bougies sur le héros, contre la lune froide.
	_lantern = OmniLight3D.new()
	_lantern.light_color = Color(1.0, 0.55, 0.22)
	_lantern.omni_range = 6.0
	_lantern.shadow_enabled = true
	_lantern.position = Vector3(-0.9, Terrain.height(-0.9, 1.0) + 1.1, 1.4)
	_horde.add_child(_lantern)


func _build_main_view() -> Control:
	var root := _full_rect()
	var frame := NinePatchRect.new()
	frame.texture = preload("res://assets/ui/cathedrale/screen_frame.svg")
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw_center = false
	frame.patch_margin_left = 36
	frame.patch_margin_top = 36
	frame.patch_margin_right = 36
	frame.patch_margin_bottom = 36
	root.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 12
	frame.offset_top = 12
	frame.offset_right = -12
	frame.offset_bottom = -12
	# Voiles sombres : à gauche sous le menu, en bas sous les statistiques.
	var left := UI.scrim(PackedFloat32Array([0.0, 0.3, 0.55, 0.72]), PackedFloat32Array([0.95, 0.85, 0.25, 0.0]))
	root.add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bottom := UI.scrim(PackedFloat32Array([0.0, 1.0]), PackedFloat32Array([0.92, 0.0]), true)
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -170
	# Braises sur la moitié droite, autour du héros.
	var ember_zone := Control.new()
	ember_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ember_zone)
	ember_zone.anchor_left = 0.45
	ember_zone.anchor_right = 1.0
	ember_zone.anchor_bottom = 1.0
	UI.attach_embers(ember_zone)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	box.offset_left = 96
	box.offset_top = -280
	box.offset_bottom = 250
	box.alignment = BoxContainer.ALIGNMENT_CENTER

	box.add_child(UI.serif_label("SURVIVOR ROGUELITE", 14, UI.BONE_DIM, 600, 7))
	var title := UI.serif_label("ASHEN\nHORDE", 80, UI.GOLD, 900, 3)
	title.add_theme_constant_override("line_spacing", -18)
	title.add_theme_color_override("font_shadow_color", Color(UI.EMBER, 0.35))
	title.add_theme_constant_override("shadow_outline_size", 18)
	box.add_child(title)
	var tag_row := HBoxContainer.new()
	tag_row.add_theme_constant_override("separation", 14)
	box.add_child(tag_row)
	var rule := ColorRect.new()
	rule.color = UI.BRONZE
	rule.custom_minimum_size = Vector2(52, 1)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_row.add_child(rule)
	tag_row.add_child(UI.serif_label("Survis à la nuit sans fin", 23, UI.BONE, 400, 0, true))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	box.add_child(spacer)
	# Entrées à largeur fixe : elles ne s'étirent pas vers le héros.
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 2)
	menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(menu)

	var play := UI.menu_item("Commencer")
	play.tooltip_text = "Choisis une classe, ses compétences et son équipement avant de partir."
	play.pressed.connect(func(): _show(_class_view))
	menu.add_child(play)
	var multi := UI.menu_item("Multijoueur")
	multi.tooltip_text = "Héberge ou rejoins une expédition en coopération, jusqu'à six joueurs."
	multi.pressed.connect(func(): _show(_mp_view))
	menu.add_child(multi)
	var challenges := UI.menu_item("Défis")
	challenges.tooltip_text = "Consulte les objectifs qui débloquent les objets actifs."
	challenges.pressed.connect(func(): _show(_challenge_view))
	menu.add_child(challenges)
	var tavern := UI.menu_item("Taverne")
	tavern.tooltip_text = "Dépense tes Cendres, prépare tes objets et consulte les contrats auprès des PNJ."
	tavern.pressed.connect(func(): _show(_tavern_view))
	menu.add_child(tavern)
	var codex := UI.menu_item("Bénédictions")
	codex.tooltip_text = "Compare les améliorations de niveau, leurs raretés et leurs rangs maximum."
	codex.pressed.connect(func(): _show(_codex_view))
	menu.add_child(codex)
	var guide := UI.menu_item("Livre du survivant")
	guide.name = "GameGuide"
	guide.tooltip_text = "Comprendre le jeu et choisir ses premières priorités de progression."
	guide.pressed.connect(func(): _show(_guide_view))
	menu.add_child(guide)
	# Graphismes, attaque, volumes, souris et touches (settings_menu.gd).
	var settings := UI.menu_item("Paramètres")
	settings.name = "Settings"
	settings.pressed.connect(func(): _settings.open())
	menu.add_child(settings)
	var quit := UI.menu_item("Quitter", UI.BONE_DIM)
	quit.pressed.connect(func(): get_tree().quit())
	menu.add_child(quit)
	# Garder les huit entrées au-dessus des statistiques, même en 1280 × 720.
	for entry in menu.get_children():
		(entry as Button).custom_minimum_size.y = 40.0

	# Statistiques en colonnes, en bas à gauche.
	var d := GameData.data
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 38)
	root.add_child(stats)
	stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	stats.offset_left = 96
	stats.offset_top = -78
	stats.offset_bottom = -30
	stats.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for pair in [["Parties", str(int(d.runs))], ["Meilleur temps", GameData.format_time(d.best_time)],
			["Niveau max", str(int(d.best_level))], ["Zone max", str(int(d.best_zone))], ["Abattus", str(int(d.total_kills))]]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		col.add_child(UI.serif_label(pair[0].to_upper(), 12, UI.BONE_DIM, 600, 3))
		col.add_child(UI.serif_label(pair[1], 24, UI.BONE, 500))
		stats.add_child(col)

	# Rappel des touches, en bas à droite.
	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 10)
	root.add_child(keys)
	keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	keys.offset_right = -96
	keys.offset_bottom = -34
	keys.offset_top = -66
	keys.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	keys.grow_vertical = Control.GROW_DIRECTION_BEGIN
	for pair in [["Entrée", "Choisir"], ["Échap", "Retour"]]:
		var key := PanelContainer.new()
		var ks := UI.box_style(Color(0.05, 0.045, 0.04, 0.6), UI.BRONZE)
		ks.content_margin_left = 8
		ks.content_margin_right = 8
		ks.content_margin_top = 3
		ks.content_margin_bottom = 3
		key.add_theme_stylebox_override("panel", ks)
		key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		key.add_child(UI.serif_label(pair[0].to_upper(), 12, UI.GOLD, 600, 2))
		keys.add_child(key)
		var what := UI.serif_label(pair[1].to_upper(), 13, UI.BONE_DIM, 600, 3)
		what.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		keys.add_child(what)
		if pair[0] == "Entrée":
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(14, 0)
			keys.add_child(gap)
	return root


# ---------- choix de la classe ----------

## Écran en trois parties : la liste des classes à gauche, le personnage en 3D au
## centre, et la fiche détaillée de la classe inspectée à droite (stats, arme,
## compétences, condition de déblocage).
func _build_class_view() -> Control:
	var root := _full_rect()

	var left := PanelContainer.new()
	left.add_theme_stylebox_override("panel", UI.panel_style(0.88))
	root.add_child(left)
	left.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	left.offset_left = 36
	left.offset_right = 356
	left.offset_top = 36
	left.offset_bottom = -36
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	left.add_child(list)
	list.add_child(UI.label("CLASSES", 28, UI.GOLD))
	_class_hint = UI.label("", 13, UI.BONE_DIM)
	_class_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(_class_hint)
	_class_group.allow_unpress = true
	for c in GameData.CLASSES:
		list.add_child(_class_entry(c))
	_update_class_lock()
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(filler)
	var back := UI.button("Retour", Vector2(0, 44))
	back.pressed.connect(func(): _show(_mp_view if Net.active else _main_view))
	list.add_child(back)

	var right := PanelContainer.new()
	right.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	root.add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	right.offset_left = -500
	right.offset_right = -36
	right.offset_top = 36
	right.offset_bottom = -36
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	right.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	# Marge à droite : la barre de défilement ne recouvre pas les valeurs.
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_right", 16)
	scroll.add_child(margin)
	_inspect_box = VBoxContainer.new()
	_inspect_box.add_theme_constant_override("separation", 10)
	margin.add_child(_inspect_box)
	# Bas de la fiche, toujours visible : bouton Jouer ou défi à relever.
	_footer_box = VBoxContainer.new()
	_footer_box.add_theme_constant_override("separation", 6)
	column.add_child(_footer_box)
	_inspect(GameData.selected_class)
	return root


## Ligne de la liste : couleurs de la classe, nom, arme, cadenas si verrouillée.
func _class_entry(c: Dictionary) -> Button:
	var unlocked := GameData.is_unlocked(c.id)
	var b := UI.button("", Vector2(0, 54))
	b.toggle_mode = true
	b.button_group = _class_group
	b.set_meta("class_id", c.id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	var stripe := VBoxContainer.new()
	stripe.add_theme_constant_override("separation", 2)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for col in [c.armor, c.cape, c.ember]:
		var r := ColorRect.new()
		r.color = col if unlocked else col.darkened(0.7)
		r.custom_minimum_size = Vector2(6, 0)
		r.size_flags_vertical = Control.SIZE_EXPAND_FILL
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.add_child(r)
	stripe.custom_minimum_size = Vector2(6, 0)
	row.add_child(stripe)
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(texts)
	var name_label := UI.label(c.name, 17, UI.GOLD if unlocked else UI.LOCKED)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(name_label)
	var sub := UI.label(WEAPON_INFO.get(c.get("weapon", "orb"), {}).get("name", "") if unlocked else "Verrouillée",
			13, UI.BONE_DIM if unlocked else UI.BLOOD)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(sub)
	# Marque « fixée » : visible quand la classe est verrouillée par un clic.
	var pin := UI.label("◆ FIXÉE", 12, UI.GOLD)
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin.visible = false
	row.add_child(pin)
	_pins[c.id] = pin
	b.pressed.connect(_toggle_class_lock.bind(c.id))
	b.mouse_entered.connect(_hover_class.bind(c.id))
	b.focus_entered.connect(_hover_class.bind(c.id))
	if c.id == GameData.selected_class:
		b.button_pressed = true
	return b


## Survol ou focus : inspecte la classe, sauf si une autre est fixée.
func _hover_class(class_id: String) -> void:
	if _locked_class == "":
		_inspect(class_id)


## Clic : fixe la classe (le survol des autres ne change plus la fiche) ;
## un second clic sur la classe fixée la libère.
func _toggle_class_lock(class_id: String) -> void:
	_locked_class = "" if _locked_class == class_id else class_id
	_inspect(class_id)
	Sound.play("click", 0.0, 1.3 if _locked_class != "" else 0.8)
	_update_class_lock()


func _update_class_lock() -> void:
	for id in _pins:
		_pins[id].visible = id == _locked_class
	for b in _class_group.get_buttons():
		b.set_pressed_no_signal(b.get_meta("class_id") == _inspected)
	if _class_hint:
		if _locked_class == "":
			_class_hint.text = "Survole une classe pour l'inspecter, clique pour la fixer"
			_class_hint.add_theme_color_override("font_color", UI.BONE_DIM)
		else:
			_class_hint.text = "%s fixée : clique à nouveau dessus pour la libérer" % GameData.get_class_data(_locked_class).name
			_class_hint.add_theme_color_override("font_color", UI.GOLD)


## Arme de chaque style : nom affiché et explication.
const WEAPON_INFO := {
	"sword": {"name": "Épée", "desc": "Fauche en arc de 150° tous les ennemis à portée. Aucune magie."},
	"crossbow": {"name": "Arbalète", "desc": "Carreaux très rapides tirés sur l'ennemi le plus proche."},
	"orb": {"name": "Braises (magie)", "desc": "Son bâton lance des braises sur les ennemis proches."},
	"axe": {"name": "Haches de lancer", "desc": "Haches qui tournoient et transpercent les rangs."},
	"knives": {"name": "Couteaux de lancer", "desc": "Lames rapides qui traversent plusieurs ennemis."},
	"greatsword": {"name": "Espadon", "desc": "Épée à deux mains : balaie un arc de 230° et repousse fort. Lent mais dévastateur."},
	"soul": {"name": "Âmes (magie)", "desc": "Des âmes lentes jaillissent de son bâton et poursuivent les ennemis."},
}


## Remplit la fiche de droite avec la classe `class_id` et habille le personnage 3D.
func _inspect(class_id: String) -> void:
	if _inspected == class_id and _inspect_box.get_child_count() > 0:
		return
	_inspected = class_id
	var c := GameData.get_class_data(class_id)
	var unlocked := GameData.is_unlocked(class_id)
	_update_knight_look(class_id)
	for child in _inspect_box.get_children() + _footer_box.get_children():
		child.queue_free()
	# Une seule classe en surbrillance : la case inspectée prend aussi le focus.
	for b in _class_group.get_buttons():
		b.set_pressed_no_signal(b.get_meta("class_id") == class_id)
		if b.get_meta("class_id") == class_id:
			if b.is_inside_tree() and not b.has_focus():
				b.grab_focus()

	_inspect_box.add_child(UI.label(c.name.to_upper(), 26, UI.GOLD if unlocked else UI.LOCKED))
	_inspect_box.add_child(_wrapped(c.desc, 15, UI.BONE))

	# Compétences : deux variantes par emplacement, au choix (gardé pour la partie).
	_inspect_box.add_child(_section("Compétences"))
	_inspect_box.add_child(_wrapped("Choisis une variante pour chaque touche : clique sur une carte.", 13, UI.BONE_DIM))
	var keys := ["E", "R"]
	var slots: Array = preload("res://scripts/skills.gd").DEFS.get(class_id, [])
	var choice := GameData.skill_choice(class_id)
	for i in slots.size():
		var variants: Array = slots[i]
		var cards := []
		for v in variants.size():
			var s: Dictionary = variants[v]
			var card := _choice_card("[%s]  %s" % [keys[i], s.name], "recharge %d s" % s.cooldown, s.desc, not unlocked)
			cards.append(card)
			_inspect_box.add_child(card)
		for v in cards.size():
			var slot := i
			var variant := v
			_pick_on_click(cards[v], func() -> void:
				GameData.set_skill_choice(class_id, slot, variant)
				for k in cards.size():
					_style_choice(cards[k], k == variant, not unlocked))
			_style_choice(cards[v], v == choice[i], not unlocked)

	# Statistiques, comparées à la meilleure classe dans chaque domaine.
	_inspect_box.add_child(_section("Caractéristiques"))
	var dps := func(k: Dictionary) -> float: return k.damage * k.projectile_count / k.fire_interval
	var best := {"hp": 0.0, "speed": 0.0, "dps": 0.0, "range": 0.0}
	for k in GameData.CLASSES:
		best.hp = maxf(best.hp, k.max_health)
		best.speed = maxf(best.speed, k.move_speed)
		best.dps = maxf(best.dps, dps.call(k))
		best.range = maxf(best.range, k.attack_range)
	_stat_row("Vie", c.max_health, best.hp, "%d PV" % c.max_health, UI.BLOOD.lightened(0.2))
	_stat_row("Vitesse", c.move_speed, best.speed, "%.1f m/s" % c.move_speed, UI.SOUL)
	_stat_row("Puissance", dps.call(c), best.dps, "%.1f dégâts/s" % dps.call(c), UI.GOLD)
	var reach := "corps à corps (%.1f m)" % c.attack_range if c.get("weapon", "") in ["sword", "greatsword"] else "%d m" % c.attack_range
	_stat_row("Portée", c.attack_range, best.range, reach, UI.BONE_DIM)
	if c.regen > 0.0:
		_inspect_box.add_child(_wrapped("Régénère %.1f PV par seconde." % c.regen, 13, UI.BONE_DIM))

	# Arme.
	var w: Dictionary = WEAPON_INFO.get(c.get("weapon", "orb"), {})
	_inspect_box.add_child(_section("Arme : %s" % w.get("name", "")))
	_inspect_box.add_child(_wrapped(w.get("desc", ""), 14, UI.BONE))
	var detail := "Un coup toutes les %.2f s  ·  %s dégâts  ·  arc de %d°" % [c.fire_interval, str(c.damage), 230 if c.weapon == "greatsword" else 150]
	if not c.get("weapon", "") in ["sword", "greatsword"]:
		detail = "Un tir toutes les %.2f s  ·  %s dégâts  ·  %d projectile(s)  ·  traverse %d ennemi(s)" % [
			c.fire_interval, str(c.damage), c.projectile_count, c.pierce]
	_inspect_box.add_child(_wrapped(detail, 13, UI.BONE_DIM))


	# Équipement rechargeable (commun à toutes les classes).
	_inspect_box.add_child(_section("Objet  [F]"))
	_inspect_box.add_child(_wrapped("Un objet à recharge, utilisable avec F. Les défis en débloquent d'autres.", 13, UI.BONE_DIM))
	var items := []
	var chosen_item := GameData.selected_equipment()
	for it in GameData.Equipment.ITEMS:
		var item_ok := GameData.is_item_unlocked(it.id)
		var desc: String = it.desc
		if not item_ok:
			var ch := GameData.get_challenge(it.challenge)
			desc = "Verrouillé — défi « %s » : %s" % [ch.name, ch.desc]
		var card := _choice_card(it.name, "recharge %d s" % it.cooldown, desc, not item_ok)
		items.append(card)
		_inspect_box.add_child(card)
	for k in items.size():
		var it: Dictionary = GameData.Equipment.ITEMS[k]
		var item_ok := GameData.is_item_unlocked(it.id)
		_style_choice(items[k], it.id == chosen_item, not item_ok)
		if item_ok:
			var index := k
			_pick_on_click(items[k], func() -> void:
				GameData.set_equipment(it.id)
				for j in items.size():
					var other: Dictionary = GameData.Equipment.ITEMS[j]
					_style_choice(items[j], j == index, not GameData.is_item_unlocked(other.id)))

	# Maîtrise de la classe.
	_inspect_box.add_child(_section("Maîtrise"))
	var tier := GameData.mastery_tier(class_id)
	var xp := GameData.mastery_xp(class_id)
	var next_xp: int = Mastery.next_threshold(tier)
	var progress_text := "Palier %d / 5 · %d / %d Cendres" % [tier, xp, next_xp if next_xp > 0 else 0]
	if next_xp <= 0:
		progress_text = "Palier %d / 5 · %d Cendres · maximum" % [tier, xp]
	_inspect_box.add_child(_wrapped(progress_text, 14, UI.BONE))
	var mastery_bar := UI.progress_bar(xp, next_xp if next_xp > 0 else maxi(xp, 1), UI.GOLD)
	mastery_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mastery_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_inspect_box.add_child(mastery_bar)
	_inspect_box.add_child(_wrapped(Mastery.rewards_text(class_id, tier), 13, UI.BONE_DIM))
	# Choix de skin.
	var skin_row := HBoxContainer.new()
	skin_row.add_theme_constant_override("separation", 8)
	_inspect_box.add_child(skin_row)
	var base_btn := UI.button("Base", Vector2(0, 32))
	base_btn.pressed.connect(func() -> void:
		GameData.set_skin(class_id, -1)
		_inspected = ""
		_inspect(class_id))
	skin_row.add_child(base_btn)
	var skin_data: Dictionary = GameData.data.get("skin", {})
	var current_skin: int = int(skin_data.get(class_id, -1))
	var skins: Array = Mastery.SKINS.get(class_id, [])
	for si in skins.size():
		var skin_name: String = skins[si].get("name", "")
		var skin_btn := UI.button(skin_name, Vector2(0, 32))
		var required_tier := 1 if si == 0 else 3
		var skin_unlocked := tier >= required_tier
		skin_btn.disabled = not skin_unlocked
		if current_skin == si:
			skin_btn.add_theme_font_size_override("font_size", 18)
			skin_btn.add_theme_color_override("font_color", UI.GOLD)
		skin_btn.pressed.connect(func() -> void:
			GameData.set_skin(class_id, si)
			_inspected = ""
			_inspect(class_id))
		skin_row.add_child(skin_btn)

	# Objets portés : une pièce par famille.
	_inspect_box.add_child(_section("Objets portés"))
	_inspect_box.add_child(_wrapped("Arme, casque, armure, deux anneaux et talisman : jamais deux fois la même pièce.", 13, UI.BONE_DIM))
	var gear_equipped := GameData.gear_equipped(class_id)
	var gear_grid := GridContainer.new()
	gear_grid.columns = 2
	gear_grid.add_theme_constant_override("h_separation", 6)
	gear_grid.add_theme_constant_override("v_separation", 6)
	for slot_index in range(GameData.GEAR_SLOT_COUNT):
		var piece: Dictionary = gear_equipped[slot_index]
		var fam: String = Gear.EQUIP_SLOTS[slot_index]
		var label_text := "%s : %s" % [Gear.SLOT_NAMES[fam], "—" if piece.is_empty() else str(piece.get("name", ""))]
		var slot_btn := UI.button(label_text, Vector2(0, 34))
		slot_btn.add_theme_font_size_override("font_size", 15)
		slot_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot_btn.clip_text = true
		if not piece.is_empty():
			slot_btn.tooltip_text = Gear.display_name(piece) + "
" + Gear.piece_description(piece)
		slot_btn.pressed.connect(func() -> void:
			_gear_pick_index = slot_index
			_show(_gear_picker_view))
		gear_grid.add_child(slot_btn)
	_footer_box.add_child(gear_grid)

	# Choix des Braises en solo (au-dessus du bouton Jouer).
	if not Net.active:
		var braises_btn := UI.button("Braises : %s" % _braises_summary_short(), Vector2(0, 44))
		braises_btn.pressed.connect(func(): _show(_braises_view))
		_footer_box.add_child(braises_btn)

	# Bas de la fiche : jouer, ou défi à relever.
	if unlocked:
		var choose := UI.button(("Choisir : %s" if Net.active else "Jouer : %s") % c.name, Vector2(0, 50))
		if Net.active:
			# Salon multijoueur : on choisit sa classe puis on revient au salon.
			choose.pressed.connect(func() -> void:
				Net.set_class(class_id)
				_update_knight_look(class_id)
				_show(_mp_view))
		else:
			choose.pressed.connect(_start_game.bind(class_id))
		_footer_box.add_child(choose)
	else:
		var ch := GameData.get_challenge(c.challenge)
		_footer_box.add_child(UI.label("VERROUILLÉE", 15, UI.BLOOD))
		_footer_box.add_child(_wrapped("Défi « %s » : %s" % [ch.name, ch.desc], 14, UI.BONE))
		var value := GameData.challenge_progress(ch)
		var progress := HBoxContainer.new()
		progress.add_theme_constant_override("separation", 10)
		var bar := UI.progress_bar(value, ch.target, UI.BRONZE)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		progress.add_child(bar)
		progress.add_child(UI.label(GameData.format_progress(ch, value), 13, UI.BONE_DIM))
		_footer_box.add_child(progress)


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := UI.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(380, 0)
	return l


## Titre de section avec un filet doré.
func _section(text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	box.add_child(spacer)
	box.add_child(UI.label(text.to_upper(), 15, UI.GOLD))
	var line := ColorRect.new()
	line.color = Color(UI.BRONZE, 0.7)
	line.custom_minimum_size = Vector2(0, 1)
	box.add_child(line)
	return box


## Ligne de statistique : nom, jauge comparée au meilleur, valeur.
func _stat_row(label: String, value: float, best: float, text: String, color: Color) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var name_label := UI.label(label, 14, UI.BONE)
	name_label.custom_minimum_size = Vector2(90, 0)
	row.add_child(name_label)
	var bar := UI.progress_bar(value, best, color)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size = Vector2(0, 10)
	row.add_child(bar)
	var value_label := UI.label(text, 13, UI.BONE_DIM)
	value_label.custom_minimum_size = Vector2(150, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	_inspect_box.add_child(row)


# ---------- défis ----------

func _build_challenge_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var title := UI.label("DÉFIS", 32, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := UI.label("Toutes les classes sont jouables ; certains défis débloquent un équipement.", 15, UI.BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(660, 500)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)
	for ch in GameData.CHALLENGES:
		var done := GameData.is_completed(ch.id)
		var value := GameData.challenge_progress(ch)
		var row := PanelContainer.new()
		row.custom_minimum_size = Vector2(620, 0)
		row.add_theme_stylebox_override("panel", UI.box_style(Color(0.07, 0.065, 0.06, 0.95),
				UI.GOLD if done else Color(0.25, 0.2, 0.14)))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 6)
		row.add_child(col)
		var head := HBoxContainer.new()
		col.add_child(head)
		var name_label := UI.label(ch.name, 20, UI.GOLD if done else UI.BONE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		head.add_child(UI.label("ACCOMPLI" if done else GameData.format_progress(ch, value), 15,
				UI.GOLD if done else UI.BONE_DIM))
		col.add_child(UI.label(ch.desc, 15, UI.BONE_DIM))
		col.add_child(UI.progress_bar(value, ch.target, UI.GOLD if done else UI.BRONZE))
		var reward := GameData.reward_text(ch)
		if reward != "":
			col.add_child(UI.label("Récompense — %s" % reward, 13, UI.SOUL if done else UI.BONE_DIM))
		list.add_child(row)

	var back := UI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_main_view))
	box.add_child(back)
	return root


# ---------- taverne ----------

## La Taverne en 3D (scripts/tavern_hub.gd) : le héros s'y promène et ouvre les
## échoppes ([E]). Cette vue n'est que le bandeau posé sur la scène : solde de
## Cendres, invite de l'échoppe proche et rappel des touches.
func _build_tavern_view() -> Control:
	var root := _full_rect()
	var top := VBoxContainer.new()
	top.position = Vector2(28, 22)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	top.add_child(UI.label("LA TAVERNE", 30, UI.GOLD))
	_tavern_balance = UI.label("", 24, UI.GOLD)
	top.add_child(_tavern_balance)
	_tavern_total = UI.label("", 14, UI.BONE_DIM)
	top.add_child(_tavern_total)

	var bottom := VBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.offset_bottom = -28
	bottom.alignment = BoxContainer.ALIGNMENT_END
	_tavern_prompt = UI.label("", 26, UI.GOLD)
	_tavern_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_tavern_prompt)
	var keys := UI.label("ZQSD : se déplacer   ·   Maj : courir   ·   souris : caméra   ·   molette : zoom   ·   E : parler, utiliser   ·   Échap : menu", 14, UI.BONE_DIM)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(keys)
	return root


## Écran ouvert par chaque échoppe de la Taverne 3D.
func _open_station(view: String) -> void:
	var views := {"contracts": _contracts_view, "challenges": _challenge_view, "codex": _codex_view,
			"guide": _guide_view,
			"multiplayer": _mp_view, "class": _class_view, "forge": _forge_view,
			"relic": _relic_view, "braises": _braises_view}
	if views.has(view):
		Sound.play("click")
		_show(views[view])


## Entre dans la Taverne : la scène 3D remplace le décor du menu d'accueil.
func _enter_tavern() -> void:
	if _hub == null:
		_hub = TavernHub.new()
		_hub.name = "TavernHub"
		add_child(_hub)
		_hub.station_used.connect(_open_station)
		_hub.prompt_changed.connect(func(label: String) -> void:
			_tavern_prompt.text = "" if label == "" else "[E]  " + label)
	_in_tavern = true
	for n in [$Arena, _knight, _horde]:
		if n:
			n.visible = false


## Quitte la Taverne pour le menu d'accueil.
func _leave_tavern() -> void:
	_in_tavern = false
	if _hub:
		_hub.set_active(false)
	for n in [$Arena, _knight, _horde]:
		if n:
			n.visible = true
	_camera.make_current()
	_show(_main_view)


## Met à jour le solde affiché (appelé à chaque ouverture de la Taverne).
func _refresh_tavern() -> void:
	if _tavern_balance == null:
		return
	_tavern_balance.text = "%d Cendres" % int(GameData.data.get("ashes", 0))
	_tavern_total.text = "Gagnées en tout : %d" % int(GameData.data.get("ashes_total", 0))


# ---------- reliquaire ----------

func _build_relic_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", NpcUI.panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(NpcUI.banner("RELIQUAIRE"))

	var balance_row := HBoxContainer.new()
	balance_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(balance_row)
	balance_row.add_child(UI.label("Cendres :", 18, UI.BONE_DIM))
	_relic_balance = UI.label("", 26, UI.GOLD)
	balance_row.add_child(_relic_balance)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(1080, 470)
	box.add_child(scroll)
	_relic_scroll = scroll

	_relic_content = VBoxContainer.new()
	_relic_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_relic_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_relic_content)

	var back := NpcUI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_tavern_view))
	box.add_child(back)

	_refresh_relic_content()
	return root


func _refresh_relic_content() -> void:
	if _relic_content == null:
		return
	for child in _relic_content.get_children():
		child.queue_free()
	var ashes := int(GameData.data.get("ashes", 0))
	if _relic_balance:
		_relic_balance.text = "%d" % ashes

	_relic_content.add_child(_section("Outils"))
	var tools_box := VBoxContainer.new()
	tools_box.add_theme_constant_override("separation", 6)
	_relic_content.add_child(tools_box)
	tools_box.add_child(_relic_tool_row("Relances de départ", int(GameData.relic()["rerolls"]), 2, GameData.reroll_cost(), func() -> bool: return GameData.buy_reroll()))
	tools_box.add_child(_relic_tool_row("Bannir", int(GameData.relic()["banish"]), 3, GameData.banish_cost(), func() -> bool: return GameData.buy_banish()))
	tools_box.add_child(_relic_tool_row("Penchant de rareté", int(GameData.relic()["rarity"]), 3, GameData.rarity_cost(), func() -> bool: return GameData.buy_rarity()))
	var rank_rarity := mini(int(GameData.relic()["rarity"]), Upgrades.RARITY_BIAS.size() - 1)
	var weights: Array = Upgrades.RARITY_BIAS[rank_rarity]
	var rarity_text: String = "Bronze %d %% · Argent %d %% · Or %d %%" % [int(weights[0]), int(weights[1]), int(weights[2])]
	var rarity_label := UI.label(rarity_text, 13, UI.BONE_DIM)
	tools_box.add_child(rarity_label)

	_relic_content.add_child(_section("Diamants"))
	var diamond_grid := GridContainer.new()
	diamond_grid.columns = 4
	diamond_grid.add_theme_constant_override("h_separation", 10)
	diamond_grid.add_theme_constant_override("v_separation", 10)
	_relic_content.add_child(diamond_grid)
	for d in Upgrades.DIAMONDS:
		diamond_grid.add_child(_relic_diamond_card(d))

	_relic_content.add_child(_section("Fusions"))
	var fusion_grid := GridContainer.new()
	fusion_grid.columns = 3
	fusion_grid.add_theme_constant_override("h_separation", 10)
	fusion_grid.add_theme_constant_override("v_separation", 10)
	_relic_content.add_child(fusion_grid)
	for f in Upgrades.FUSIONS:
		fusion_grid.add_child(_relic_fusion_card(f))

	_relic_content.add_child(_section("Bénédictions"))
	var by_category := {}
	for u in Upgrades.LIST:
		var cat: String = Upgrades.category(u.id)
		if not by_category.has(cat):
			by_category[cat] = []
		by_category[cat].append(u)
	var cat_order := ["weapon", "survival", "mobility", "utility", "skill"]
	for cat in cat_order:
		if by_category.has(cat):
			var cat_def: Dictionary = Upgrades.CATEGORIES[cat]
			_relic_content.add_child(_relic_subsection(cat_def.name))
			var cat_grid := GridContainer.new()
			cat_grid.columns = 4
			cat_grid.add_theme_constant_override("h_separation", 10)
			cat_grid.add_theme_constant_override("v_separation", 10)
			_relic_content.add_child(cat_grid)
			for u in by_category[cat]:
				cat_grid.add_child(_relic_augment_row(u))


func _relic_refresh_keep_scroll() -> void:
	if _relic_scroll:
		var scroll_val := _relic_scroll.scroll_vertical
		_refresh_relic_content()
		_relic_scroll.call_deferred("set_scroll_vertical", scroll_val)
	else:
		_refresh_relic_content()


func _relic_bronze_value(up: Dictionary, rank: int) -> float:
	var amount: float = up.value * 1.0
	if up.kind == "pct" or up.kind == "flat":
		amount *= 1.0 + 0.1 * rank
	if up.kind == "int":
		amount = maxf(1.0, floorf(amount))
	return amount


func _fmt_relic_amount(amount: float, kind: String) -> String:
	var text := ("%d" % roundi(amount)) if is_equal_approx(amount, roundf(amount)) else ("%.1f" % amount).replace(".", ",")
	return text + " %" if kind == "pct" else text


func _relic_affinity_dots(rank: int) -> String:
	var dots := ""
	for i in 3:
		dots += "●" if i < rank else "○"
	return dots


func _relic_tool_row(title: String, rank: int, max_rank: int, cost: int, buy_func: Callable) -> Control:
	var tile := NpcUI.tile(UI.BRONZE)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	tile.add_child(h)
	var name_label := UI.label(title, 16, UI.BONE)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name_label)
	h.add_child(UI.label("%d/%d" % [rank, max_rank], 15, UI.BONE_DIM))
	var b := NpcUI.button("", Vector2(0, 30))
	if cost < 0:
		b.text = "Complet"
		b.disabled = true
	else:
		b.text = "Acheter %d" % cost
		b.disabled = int(GameData.data.get("ashes", 0)) < cost
		b.pressed.connect(func() -> void:
			if buy_func.call():
				Sound.play("click")
				_relic_refresh_keep_scroll()
		)
	h.add_child(b)
	# Hover.
	var build_info := func() -> Dictionary:
		var lines: Array = []
		match title:
			"Relances de départ":
				lines.append("Relances de choix d'augment au début de chaque partie.")
			"Bannir":
				lines.append("Retirer définitivement un augment des tirages d'une partie.")
			"Penchant de rareté":
				var cur_rank := mini(int(GameData.relic()["rarity"]), Upgrades.RARITY_BIAS.size() - 1)
				var cur_weights: Array = Upgrades.RARITY_BIAS[cur_rank]
				var next_rank := mini(cur_rank + 1, Upgrades.RARITY_BIAS.size() - 1)
				var next_weights: Array = Upgrades.RARITY_BIAS[next_rank]
				lines.append("Chances actuelles : Bronze %d%%, Argent %d%%, Or %d%%" % [int(cur_weights[0]), int(cur_weights[1]), int(cur_weights[2])])
				if next_rank != cur_rank:
					lines.append("Rang suivant : Bronze %d%%, Argent %d%%, Or %d%%" % [int(next_weights[0]), int(next_weights[1]), int(next_weights[2])])
				else:
					lines.append("Rang maximal atteint.")
		return {"title": title, "color": UI.BRONZE, "lines": lines}
	HoverCard.attach(tile, build_info)
	return tile


func _relic_diamond_card(d: Dictionary) -> Control:
	var accent := UI.GOLD
	var tile := NpcUI.tile(accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	tile.add_child(box)
	var name_label := UI.label(str(d.get("name", "")), 16, accent)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_label)
	var id: String = str(d.get("id", ""))
	if id in GameData.DIAMOND_START:
		box.add_child(UI.label("Disponible", 14, UI.SOUL))
	elif GameData.is_diamond_unlocked(id):
		box.add_child(UI.label("Débloqué", 14, UI.GOLD))
	else:
		var cost := GameData.diamond_cost(id)
		if cost >= 0:
			var btn := NpcUI.button("Débloquer %d" % cost, Vector2(0, 30))
			btn.disabled = int(GameData.data.get("ashes", 0)) < cost
			btn.pressed.connect(func() -> void:
				if GameData.buy_diamond(id):
					Sound.play("click")
					_relic_refresh_keep_scroll()
			)
			box.add_child(btn)
			var boss: String = GameData.DIAMOND_BOSS.get(id, "")
			if boss != "":
				box.add_child(UI.label("ou vaincre %s" % boss, 13, UI.BONE_DIM))
		else:
			box.add_child(UI.label("Débloqué", 14, UI.GOLD))
	# Hover.
	var build_info := func() -> Dictionary:
		var lines: Array = [str(d.get("desc", ""))]
		if id in GameData.DIAMOND_BOSS:
			lines.append("ou vaincre %s" % GameData.DIAMOND_BOSS[id])
		return {"title": str(d.get("name", "")), "color": accent, "lines": lines}
	HoverCard.attach(tile, build_info)
	return tile


func _relic_augment_row(u: Dictionary) -> Control:
	var accent := UI.GOLD
	var tile := NpcUI.tile(accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	tile.add_child(box)
	var name_label := UI.label(str(u.get("name", "")), 15, accent)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_label)
	if u.kind != "int":
		var rank := int(GameData.relic()["affinity"].get(u.id, 0))
		box.add_child(UI.label(_relic_affinity_dots(rank), 13, UI.BONE_DIM))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	box.add_child(buttons)
	var affinity_cost := GameData.affinity_cost(u.id)
	if affinity_cost >= 0:
		var aff_btn := NpcUI.button("Affinité %d" % affinity_cost, Vector2(0, 28))
		aff_btn.disabled = int(GameData.data.get("ashes", 0)) < affinity_cost
		aff_btn.pressed.connect(func() -> void:
			if GameData.buy_affinity(u.id):
				Sound.play("click")
				_relic_refresh_keep_scroll()
		)
		buttons.add_child(aff_btn)
	var max_cost := GameData.max_cost(u.id)
	if max_cost >= 0:
		var base_max := int(u.max)
		var max_btn := NpcUI.button("Max %d→%d %d" % [base_max, base_max + 1, max_cost], Vector2(0, 28))
		max_btn.disabled = int(GameData.data.get("ashes", 0)) < max_cost
		max_btn.pressed.connect(func() -> void:
			if GameData.buy_max(u.id):
				Sound.play("click")
				_relic_refresh_keep_scroll()
		)
		buttons.add_child(max_btn)
	else:
		var max_label := UI.label("Max +1 acquis", 13, UI.GOLD)
		buttons.add_child(max_label)
	# Hover.
	var build_info := func() -> Dictionary:
		var lines: Array = []
		var desc_template: String = str(u.get("desc", ""))
		var current_val := _relic_bronze_value(u, int(GameData.relic()["affinity"].get(u.id, 0)))
		var cur_text := _fmt_relic_amount(current_val, u.kind)
		var desc_filled := desc_template % cur_text
		lines.append(desc_filled)
		if u.kind != "int":
			var rank := int(GameData.relic()["affinity"].get(u.id, 0))
			lines.append("Affinité %d/3 : %s" % [rank, _relic_affinity_dots(rank)])
			if rank < 3:
				var next_val := _relic_bronze_value(u, rank + 1)
				lines.append("Rang suivant : %s → %s" % [cur_text, _fmt_relic_amount(next_val, u.kind)])
		var base_max := int(u.max)
		var max_bonus := 1 if u.id in GameData.relic()["max_bonus"] else 0
		var mythic_bonus := int(Upgrades.mythic_bonus.get(u.id, 0))
		lines.append("Rang max de base : %d" % base_max)
		if max_bonus > 0 or mythic_bonus > 0:
			lines.append("Rang max acheté : %d" % (base_max + max_bonus + mythic_bonus))
		var aff_cost := GameData.affinity_cost(u.id)
		if aff_cost >= 0:
			lines.append("Affinité : %d Cendres" % aff_cost)
		var mx_cost := GameData.max_cost(u.id)
		if mx_cost >= 0:
			lines.append("Max +1 : %d Cendres" % mx_cost)
		return {"title": str(u.get("name", "")), "color": accent, "lines": lines}
	HoverCard.attach(tile, build_info)
	return tile


func _relic_subsection(text: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(UI.label(text.to_upper(), 15, UI.BRONZE))
	var line := ColorRect.new()
	line.color = Color(UI.BRONZE, 0.7)
	line.custom_minimum_size = Vector2(0, 1)
	box.add_child(line)
	return box


## Vue de choix d'un objet porté. Affiche la collection filtrée (familles
	## permises, légendaires de la classe) et un bouton « Aucun ».
func _build_gear_picker_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var title := UI.label("CHOISIR UN OBJET PORTÉ", 28, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := UI.label("Une pièce par emplacement : arme, casque, armure, deux anneaux, talisman.", 15, UI.BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(700, 420)
	box.add_child(scroll)
	_gear_picker_content = VBoxContainer.new()
	_gear_picker_content.add_theme_constant_override("separation", 10)
	_gear_picker_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_gear_picker_content)

	var back := UI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_class_view))
	box.add_child(back)

	_refresh_gear_picker_view()
	return root


func _refresh_gear_picker_view() -> void:
	if _gear_picker_content == null:
		return
	for child in _gear_picker_content.get_children():
		child.queue_free()
	var class_id := _inspected
	var equipped := GameData.gear_equipped(class_id)
	var equipped_uids := []
	for p in equipped:
		equipped_uids.append(int(p.get("uid", 0)))
	var pick_family: String = Gear.EQUIP_SLOTS[_gear_pick_index]

	# Option Aucun.
	var none_btn := UI.button("Aucun", Vector2(0, 40))
	none_btn.pressed.connect(func() -> void:
		GameData.set_gear_equipped(class_id, _gear_pick_index, 0)
		_inspected = ""
		_inspect(class_id)
		_show(_class_view))
	_gear_picker_content.add_child(none_btn)

	for piece in GameData.gear_collection():
		# Exclut les légendaires d'une autre classe.
		if piece.get("rarity", "") == "legendary":
			var cls: String = piece.get("cls", "")
			if cls != "" and cls != class_id:
				continue
		# Exclut les mythiques non équipables : classe réservée ou base déjà portée.
		if piece.get("rarity", "") == "mythic":
			var mdef: Dictionary = Mythics.get_def(str(piece.get("base", "")))
			if not mdef.is_empty():
				if str(mdef.get("cls", "")) != "" and str(mdef.get("cls", "")) != class_id:
					continue
				var duplicate_mythic := false
				for other in equipped:
					if not other.is_empty() and other.get("rarity", "") == "mythic" and other.get("base", "") == piece.get("base", "") and int(other.get("uid", 0)) != int(piece.get("uid", 0)):
						duplicate_mythic = true
						break
				if duplicate_mythic:
					continue
		# Seulement la famille de l'emplacement, sans la pièce portée ailleurs (2e anneau).
		if piece.get("slot", "") != pick_family:
			continue
		var puid := int(piece.get("uid", 0))
		if puid in equipped_uids and puid != equipped_uids[_gear_pick_index]:
			continue
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UI.box_style(Color(0.07, 0.065, 0.06, 0.95), Color(0.25, 0.2, 0.14)))
		var card_box := VBoxContainer.new()
		card_box.add_theme_constant_override("separation", 4)
		card.add_child(card_box)
		var title_color: Color = Color(1.0, 0.45, 0.15) if piece.get("rarity", "") == "mythic" else UI.GOLD
		card_box.add_child(UI.label(Gear.display_name(piece), 16, title_color))
		var desc := Gear.piece_description(piece)
		var desc_label := _wrapped(desc, 13, UI.BONE_DIM)
		card_box.add_child(desc_label)
		var select_btn := UI.button("Équiper", Vector2(0, 32))
		select_btn.pressed.connect(func() -> void:
			GameData.set_gear_equipped(class_id, _gear_pick_index, int(piece.get("uid", 0)))
			_inspected = ""
			_inspect(class_id)
			_show(_class_view))
		card_box.add_child(select_btn)
		_gear_picker_content.add_child(card)


## Vue Forge : collection groupée par famille, avec Tremper, Retailler, Récupérer.
func _build_forge_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", NpcUI.panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(NpcUI.banner("LA FORGE"))
	var resources_label := UI.label("", 18, UI.GOLD)
	_forge_ashes = resources_label
	resources_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(resources_label)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(1080, 470)
	box.add_child(scroll)
	_forge_content = VBoxContainer.new()
	_forge_content.add_theme_constant_override("separation", 12)
	_forge_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_forge_content)

	var back := NpcUI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_tavern_view))
	box.add_child(back)

	_refresh_forge_view()
	return root


func _refresh_forge_view() -> void:
	if _forge_content == null:
		return
	for child in _forge_content.get_children():
		child.queue_free()
	var resources: Dictionary = GameData.data.get("resources", {})
	# Met à jour le solde de Cendres.
	if _forge_ashes:
		_forge_ashes.text = "Cendres : %d" % int(GameData.data.get("ashes", 0))
	# Recettes mythiques.
	_forge_content.add_child(_section("Recettes mythiques"))
	var mythic_grid := GridContainer.new()
	mythic_grid.columns = 4
	mythic_grid.add_theme_constant_override("h_separation", 10)
	mythic_grid.add_theme_constant_override("v_separation", 10)
	_forge_content.add_child(mythic_grid)
	var mythic_defs: Array = Mythics.LIST.filter(func(d) -> bool: return Mythics.can_craft(d, resources))
	mythic_defs.append_array(Mythics.LIST.filter(func(d) -> bool: return not Mythics.can_craft(d, resources)))
	for def in mythic_defs:
		mythic_grid.add_child(_mythic_card(def))
	# Ressources rares.
	_forge_content.add_child(_section("Ressources rares"))
	var res_grid := GridContainer.new()
	res_grid.columns = 5
	res_grid.add_theme_constant_override("h_separation", 8)
	res_grid.add_theme_constant_override("v_separation", 8)
	_forge_content.add_child(res_grid)
	for res in Gear.RESOURCES:
		var res_id: String = str(res.get("id", ""))
		var count: int = int(resources.get(res_id, 0))
		var res_tile := NpcUI.tile(UI.BRONZE if count > 0 else UI.LOCKED, Vector2(180, 40))
		var res_label_inner := UI.label("%s ×%d" % [str(res.get("name", res_id)), count], 14, UI.BONE if count > 0 else UI.LOCKED)
		res_label_inner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		res_tile.add_child(res_label_inner)
		res_grid.add_child(res_tile)
		var prov: String = _resource_provenance(res)
		var users: Array = []
		for m in Mythics.LIST:
			if res_id in m.get("recipe", {}):
				users.append(str(m.get("name", "")))
		var build_info := func() -> Dictionary:
			var lines: Array = [prov]
			if not users.is_empty():
				lines.append("Utilisée par : " + ", ".join(users))
			return {"title": str(res.get("name", res_id)), "color": UI.BRONZE, "lines": lines}
		HoverCard.attach(res_tile, build_info)
	# Sections par famille d'objets.
	for slot in Gear.SLOTS:
		var pieces: Array = GameData.gear_collection().filter(func(p): return p.get("slot", "") == slot)
		if pieces.is_empty():
			continue
		_forge_content.add_child(_section(_slot_display_name(slot)))
		var piece_grid := GridContainer.new()
		piece_grid.columns = 3
		piece_grid.add_theme_constant_override("h_separation", 10)
		piece_grid.add_theme_constant_override("v_separation", 10)
		_forge_content.add_child(piece_grid)
		for piece in pieces:
			piece_grid.add_child(_forge_piece_card(piece))


func _slot_display_name(slot: String) -> String:
	return Gear.SLOT_PLURALS.get(slot, "")


func _forge_piece_card(piece: Dictionary) -> Control:
	var rarity: String = str(piece.get("rarity", "common"))
	var accent: Color
	match rarity:
		"common": accent = UI.BRONZE
		"rare": accent = Color(0.6, 0.75, 0.95)
		"legendary": accent = UI.GOLD
		"mythic": accent = Color(1.0, 0.45, 0.15)
		_: accent = UI.BRONZE
	var tile := NpcUI.tile(accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	tile.add_child(box)
	box.add_child(UI.label(Gear.display_name(piece), 15, accent))
	box.add_child(UI.label("Niveau %d" % int(piece.get("level", 1)), 13, UI.BONE_DIM))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 4)
	box.add_child(buttons)
	var uid: int = int(piece.get("uid", 0))
	# Tremper.
	if int(piece.get("level", 1)) < 5:
		var cost := 40 * int(piece.get("level", 1))
		var temper_btn := NpcUI.button("Tremper %d" % cost, Vector2(0, 30))
		temper_btn.tooltip_text = "Augmente le niveau de la pièce de 1, jusqu'au niveau 5. Coûte %d Cendres." % cost
		temper_btn.disabled = int(GameData.data.get("ashes", 0)) < cost
		temper_btn.pressed.connect(func() -> void:
			if GameData.forge_temper(uid):
				Sound.play("click")
				_refresh_forge_view())
		buttons.add_child(temper_btn)
	# Retailler.
	var affixes: Array = piece.get("affixes", [])
	if not affixes.is_empty():
		var reforge_index := int(piece.get("reforged", -1))
		var can_reforge: bool = GameData.data.get("resources", {}).size() > 0 and int(GameData.data.get("ashes", 0)) >= 60
		if reforge_index >= 0:
			var target_affix: Dictionary = affixes[reforge_index]
			if target_affix.get("id", "") != "aug_boost":
				var reforge_btn := NpcUI.button("Retailler %d" % (reforge_index + 1), Vector2(0, 30))
				reforge_btn.tooltip_text = "Relance la valeur de cet affixe pour 60 Cendres et 1 ressource. Le résultat peut être moins bon."
				reforge_btn.disabled = not can_reforge
				reforge_btn.pressed.connect(func() -> void:
					if GameData.forge_reforge(uid, reforge_index):
						Sound.play("click")
						_refresh_forge_view())
				buttons.add_child(reforge_btn)
		else:
			for i in affixes.size():
				var affix: Dictionary = affixes[i]
				if affix.get("id", "") == "aug_boost":
					continue
				var reforge_btn := NpcUI.button("Retailler %d" % (i + 1), Vector2(0, 30))
				reforge_btn.tooltip_text = "Relance sa valeur pour 60 Cendres et 1 ressource. Ensuite, seul cet affixe pourra être retaillé sur cette pièce."
				reforge_btn.disabled = not can_reforge
				reforge_btn.pressed.connect(func() -> void:
					if GameData.forge_reforge(uid, i):
						Sound.play("click")
						_refresh_forge_view())
				buttons.add_child(reforge_btn)
	# Récupérer (double confirmation).
	var salvage_btn := NpcUI.button("Récupérer" if _salvage_confirm_uid != uid else "Confirmer", Vector2(0, 30))
	salvage_btn.tooltip_text = "Détruit la pièce contre des Cendres ; un affixe majeur rend aussi une ressource. Clique une seconde fois pour confirmer."
	salvage_btn.pressed.connect(func() -> void:
		if _salvage_confirm_uid == uid:
			if GameData.forge_salvage(uid):
				_salvage_confirm_uid = -1
				Sound.play("click")
				_refresh_forge_view()
		else:
			_salvage_confirm_uid = uid
			salvage_btn.text = "Confirmer")
	buttons.add_child(salvage_btn)
	# Hover.
	var build_info := func() -> Dictionary:
		var lines: Array = Array(Gear.piece_description(piece).split("\n"))
		var costs: Array = []
		if int(piece.get("level", 1)) < 5:
			costs.append("Tremper : %d Cendres" % (40 * int(piece.get("level", 1))))
		if not affixes.is_empty():
			costs.append("Retailler : 60 Cendres + 1 ressource rare")
		costs.append("Récupérer : détruit la pièce contre des Cendres ; un affixe majeur rend aussi une ressource")
		return {"title": Gear.display_name(piece), "color": accent, "subtitle": "Niveau %d" % int(piece.get("level", 1)), "lines": lines, "footer": " ; ".join(costs)}
	HoverCard.attach(tile, build_info)
	return tile


## Carte d'un mythique à la forge : présentation, recette et bouton Forger.
func _mythic_card(def: Dictionary) -> Control:
	var accent := Color(1.0, 0.45, 0.15)
	var tile := NpcUI.tile(accent, Vector2(250, 0))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	tile.add_child(box)
	var name_label := UI.label(str(def.get("name", "")), 16, accent)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_label)
	var cls: String = str(def.get("cls", ""))
	var cls_text: String = "Universel" if cls == "" else str(GameData.get_class_data(cls).get("name", cls))
	var cls_label := UI.label(cls_text, 12, UI.BONE_DIM)
	box.add_child(cls_label)
	var recipe: Dictionary = def.get("recipe", {})
	var owned_res: Dictionary = GameData.data.get("resources", {})
	var total_required: int = 0
	var total_owned: int = 0
	for res_id in recipe:
		var required: int = int(recipe[res_id])
		var owned: int = int(owned_res.get(res_id, 0))
		total_required += required
		total_owned += mini(owned, required)
	var bar := UI.progress_bar(total_owned, total_required, accent)
	bar.custom_minimum_size = Vector2(0, 6)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(bar)
	box.add_child(UI.label("%d/%d ingrédients" % [total_owned, total_required], 12, UI.BONE_DIM))
	var can_craft: bool = Mythics.can_craft(def, owned_res)
	if can_craft:
		var craft_btn := NpcUI.button("Forger", Vector2(0, 30))
		craft_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		craft_btn.pressed.connect(func() -> void:
			var msg := GameData.craft_mythic(str(def.get("id", "")))
			if msg != "":
				Sound.play("click")
				_refresh_forge_view()
		)
		box.add_child(craft_btn)
	var build_info := func() -> Dictionary:
		var info: Dictionary = {"title": str(def.get("name", "")), "color": accent, "subtitle": cls_text}
		var sections: Array = []
		var aug_parts: Array[String] = []
		var augments: Dictionary = def.get("augments", {})
		for aug_id in augments:
			var aug_name: String = Upgrades.base_def(aug_id).get("name", aug_id)
			aug_parts.append("%s +%d" % [aug_name, int(augments[aug_id])])
		if not aug_parts.is_empty():
			sections.append({"header": "Augments de départ", "lines": [", ".join(aug_parts) + " (plafond relevé d'autant)"]})
		sections.append({"header": "Effet", "lines": [str(def.get("rule", ""))]})
		var recipe_lines: Array = []
		for res_id in recipe:
			var required: int = int(recipe[res_id])
			var owned: int = int(owned_res.get(res_id, 0))
			var res_name: String = str(res_id)
			var prov: String = ""
			for r in Gear.RESOURCES:
				if r.id == res_id:
					res_name = r.name
					prov = _resource_provenance(r)
					break
			recipe_lines.append(["%s  %d/%d  ·  %s" % [res_name, owned, required, prov], Color(0.55, 0.85, 0.45) if owned >= required else Color(0.9, 0.45, 0.4)])
		sections.append({"header": "Recette", "lines": recipe_lines})
		info["sections"] = sections
		info["footer"] = "2 mythiques portés au plus ; chacun ajoute une Braise de corruption."
		return info
	HoverCard.attach(tile, build_info)
	return tile


## Carte d'une fusion au Reliquaire : apprendre la recette ou renforcer.
func _relic_fusion_card(f: Dictionary) -> Control:
	var accent := UI.GOLD
	var tile := NpcUI.tile(accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	tile.add_child(box)
	var name_label := UI.label(str(f.get("name", "")), 16, accent)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_label)
	var a_name: String = Upgrades.base_def(f.a).get("name", "???")
	var b_name: String = Upgrades.base_def(f.b).get("name", "???")
	box.add_child(UI.label("%s + %s" % [a_name, b_name], 12, UI.BONE_DIM))
	var id: String = str(f.get("id", ""))
	if not GameData.fusion_known(id):
		var learn_cost := GameData.fusion_learn_cost(id)
		if learn_cost >= 0:
			var btn := NpcUI.button("Apprendre %d" % learn_cost, Vector2(0, 28))
			btn.disabled = int(GameData.data.get("ashes", 0)) < learn_cost
			btn.pressed.connect(func() -> void:
				if GameData.buy_fusion(id):
					Sound.play("click")
					_relic_refresh_keep_scroll()
			)
			box.add_child(btn)
		else:
			box.add_child(UI.label("Débloqué", 14, UI.GOLD))
	else:
		var rank := GameData.fusion_rank(id)
		box.add_child(UI.label("Rang %d" % rank, 14, UI.BONE_DIM))
		var upgrade_cost := GameData.fusion_upgrade_cost(id)
		if upgrade_cost >= 0:
			var btn := NpcUI.button("Renforcer %d" % upgrade_cost, Vector2(0, 28))
			btn.disabled = int(GameData.data.get("ashes", 0)) < upgrade_cost
			btn.pressed.connect(func() -> void:
				if GameData.upgrade_fusion(id):
					Sound.play("click")
					_relic_refresh_keep_scroll()
			)
			box.add_child(btn)
		else:
			box.add_child(UI.label("Rang maximal", 13, UI.GOLD))
	# Hover.
	var build_info := func() -> Dictionary:
		var lines: Array = [str(f.get("desc", ""))]
		var bonus: Array = f.get("bonus", [])
		if not bonus.is_empty():
			lines.append("Bonus par rang : " + ", ".join(bonus.map(func(b): return str(b))))
		lines.append("Fusion : %s + %s" % [a_name, b_name])
		var learn_cost := GameData.fusion_learn_cost(id)
		if learn_cost >= 0:
			lines.append("Apprendre : %d Cendres" % learn_cost)
		else:
			var rank := GameData.fusion_rank(id)
			lines.append("Rang actuel : %d" % rank)
			var up_cost := GameData.fusion_upgrade_cost(id)
			if up_cost >= 0:
				lines.append("Renforcer : %d Cendres" % up_cost)
		return {"title": str(f.get("name", "")), "color": accent, "lines": lines}
	HoverCard.attach(tile, build_info)
	return tile


# ---------- tableau des contrats ----------

func _build_contracts_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", NpcUI.panel_style())
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	box.add_child(NpcUI.banner("CONTRATS"))
	var sub := UI.label("Accomplis un contrat pour gagner des Cendres. Un nouveau le remplace aussitôt.", 15, UI.BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(780, 440)
	box.add_child(scroll)
	_contracts_content = VBoxContainer.new()
	_contracts_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_contracts_content.add_theme_constant_override("separation", 12)
	scroll.add_child(_contracts_content)

	var back := NpcUI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_tavern_view))
	box.add_child(back)

	_refresh_contracts_view()
	return root


func _refresh_contracts_view() -> void:
	if _contracts_content == null:
		return
	for child in _contracts_content.get_children():
		child.queue_free()
	var list: Array = GameData.contracts()
	for i in list.size():
		_contracts_content.add_child(_contract_card(list[i], i))
	var can_reject: bool = GameData.can_reject_contract()
	var info_label := UI.label("Un rejet par jour" if can_reject else "Rejet déjà utilisé aujourd'hui", 13, UI.BONE_DIM)
	_contracts_content.add_child(info_label)


func _contract_card(c: Dictionary, index: int) -> Control:
	var accent := UI.BRONZE
	var tile := NpcUI.tile(accent)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	tile.add_child(box)
	var name_label := UI.label(str(c.get("name", "")), 18, UI.GOLD)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(name_label)
	box.add_child(UI.label("Récompense : %d Cendres" % int(c.get("reward", 0)), 14, UI.BONE))
	var progress_value := Contracts.progress(c, {})
	var bar := UI.progress_bar(progress_value, int(c.get("target", 1)), accent)
	box.add_child(bar)
	box.add_child(UI.label(Contracts.describe_progress(c, progress_value), 13, UI.BONE_DIM))
	if GameData.can_reject_contract():
		var reject_btn := NpcUI.button("Rejeter", Vector2(0, 28))
		reject_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		reject_btn.pressed.connect(func() -> void:
			if GameData.reject_contract(index):
				Sound.play("click")
				_refresh_contracts_view()
		)
		box.add_child(reject_btn)
	# Hover.
	var build_info := func() -> Dictionary:
		return {"title": str(c.get("name", "")), "color": UI.BRONZE, "lines": ["Récompense : %d Cendres" % int(c.get("reward", 0)), Contracts.describe_progress(c, Contracts.progress(c, {}))]}
	HoverCard.attach(tile, build_info)
	return tile

# ---------- provenance des ressources ----------

## Retourne la provenance d'une ressource rare (pour les infos au survol).
func _resource_provenance(res: Dictionary) -> String:
	var map_id: String = str(res.get("map", ""))
	if map_id == "":
		return "Récupération d'objets"
	var map_name: String = map_id
	var boss_name: String = ""
	for map_def in Maps.MAPS:
		if str(map_def.get("id", "")) == map_id:
			map_name = str(map_def.get("name", map_id))
			boss_name = str(map_def.get("boss", {}).get("name", ""))
			break
	if bool(res.get("boss", false)):
		return "Gardien : %s de %s" % [boss_name, map_name]
	return "Carte : %s" % map_name


# ---------- test automatique ----------

## Résumé court pour les boutons : « 2 allumée(s), +45 % de Cendres ».
func _braises_summary_short() -> String:
	var active: Array = GameData.data.get("braises", [])
	var count := active.size()
	var mult := Braises.ash_mult(active, GameData.corruption_level())
	var pct := int(round((mult - 1.0) * 100))
	return "%d allumée(s), +%d %% de Cendres" % [count, pct]


## Vue de sélection des Braises (difficulté).
func _build_braises_view() -> Control:
	var root := _full_rect()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)

	var title := UI.label("LES BRAISES", 32, UI.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := UI.label("Allume des Braises pour rendre la partie plus dure. Chaque Braise augmente les Cendres gagnées.", 15, UI.BONE_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(sub)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(700, 420)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.name = "BraisesList"

	var corruption := GameData.corruption_level()
	var corruption_label := UI.label("Corruption : %d · portez un mythique pour l'allumer" % corruption, 14, UI.BONE_DIM)
	corruption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(corruption_label)

	var total_label := UI.label(("Cendres x%.2f" % Braises.ash_mult(GameData.data.get("braises", []), corruption)).replace(".", ","), 20, UI.GOLD)
	total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(total_label)

	var back := UI.button("Retour", Vector2(200, 44))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): _show(_mp_view if Net.active else _class_view))
	box.add_child(back)

	_refresh_braises_view()
	return root


## Reconstruit la liste des Braises et le total.
func _refresh_braises_view() -> void:
	if _braises_view == null:
		return
	var list: VBoxContainer = _braises_view.find_child("BraisesList", true, false) as VBoxContainer
	if list == null:
		return
	for child in list.get_children():
		child.queue_free()
	var active: Array = GameData.data.get("braises", [])
	for b in Braises.LIST:
		var id: String = b.id
		var chosen := id in active
		var card := _choice_card(b.name, "+%d %% de Cendres" % int(b.bonus * 100), b.desc, false)
		_style_choice(card, chosen, false)
		_pick_on_click(card, func() -> void:
			GameData.toggle_braise(id)
			_refresh_braises_view())
		list.add_child(card)
	# Mise à jour du texte de corruption et du total.
	var corruption := GameData.corruption_level()
	var labels := _braises_view.find_children("*", "Label", true, false)
	for l in labels:
		if l.text.begins_with("Corruption :"):
			l.text = "Corruption : %d · portez un mythique pour l'allumer" % corruption
		elif l.text.begins_with("Cendres x"):
			l.text = ("Cendres x%.2f" % Braises.ash_mult(active, corruption)).replace(".", ",")
	var back: Button = _braises_view.find_child("Retour", true, false) as Button
	if back and Net.active:
		back.text = "Retour au salon"


func _run_smoke_test() -> void:
	await get_tree().create_timer(1.5).timeout
	_save_screenshot("smoke_title.png")
	var book_button := _main_view.find_child("GameGuide", true, false) as Button
	var quit_button := book_button.get_parent().get_child(-1) as Button
	assert(quit_button.get_global_rect().end.y < get_viewport().get_visible_rect().size.y - 78,
			"Le menu doit rester au-dessus des statistiques")
	book_button.pressed.emit()
	await get_tree().create_timer(0.3).timeout
	assert(_guide_view.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	_save_screenshot("smoke_guide.png")
	for chapter in _guide_view.CHAPTERS.size():
		_guide_view.open_chapter(chapter)
		await get_tree().process_frame
	_guide_view.open_chapter(1)
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_guide_commands.png")
	var close_guide := InputEventKey.new()
	close_guide.keycode = KEY_ESCAPE
	close_guide.physical_keycode = KEY_ESCAPE
	close_guide.pressed = true
	Input.parse_input_event(close_guide)
	await get_tree().create_timer(0.2).timeout
	assert(_main_view.visible and not _guide_view.visible, "Échap doit fermer le livre vers l'accueil")
	print("SMOKE guide chapters=%d closed=true" % _guide_view.CHAPTERS.size())
	_show(_class_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_classes.png")
	_inspect("pyro")
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_classes_pyro.png")
	_inspect("wraith")
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_classes_locked.png")
	# Fixer une classe : le survol d'une autre ne change plus la fiche.
	_toggle_class_lock("pyro")
	_hover_class("ranger")
	var held := _inspected
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_classes_pinned.png")
	_toggle_class_lock("pyro")
	_hover_class("ranger")
	print("SMOKE class_lock held=%s after_unlock=%s" % [held, _inspected])
	_show(_braises_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_braises.png")
	_show(_challenge_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_challenges.png")
	_show(_tavern_view)
	await get_tree().create_timer(0.4).timeout
	_save_screenshot("smoke_tavern.png")
	print("SMOKE tavern ashes=%d" % int(GameData.data.get("ashes", 0)))
	_show(_contracts_view)
	await get_tree().create_timer(0.4).timeout
	_save_screenshot("smoke_contracts.png")
	print("SMOKE contracts %s" % [GameData.contracts().map(func(c): return c.get("name", ""))])
	_show(_tavern_view)
	_show(_relic_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_relic.png")
	# Forge avec quelques pièces factices.
	var saved_gear: Array = GameData.data.get("gear", []).duplicate(true)
	var saved_next_uid: int = int(GameData.data.get("gear_next_uid", 1))
	GameData.data["gear"] = []
	for i in 3:
		var slot = Gear.SLOTS[i % Gear.SLOTS.size()]
		var piece := Gear.generate_piece("rare" if i % 2 == 1 else "common", slot, 1, "", 0)
		GameData.add_gear(piece)
	_show(_tavern_view)
	_show(_forge_view)
	await get_tree().create_timer(0.5).timeout
	_save_screenshot("smoke_forge.png")
	GameData.data["gear"] = saved_gear
	GameData.data["gear_next_uid"] = saved_next_uid
	_show(_tavern_view)
	_show(_mp_view)
	await get_tree().create_timer(0.3).timeout
	_save_screenshot("smoke_multi.png")
	_start_game("knight")


## Test de la Taverne 3D : entrer, marcher, ouvrir la forge et le Reliquaire, ressortir.
## Captures user://tavern_*.png ; lignes « TAVERN ... » dans la console.
func _run_tavern_test() -> void:
	await get_tree().create_timer(0.5).timeout
	_show(_tavern_view)
	await get_tree().create_timer(1.0).timeout
	_save_screenshot("tavern_entree.png")
	assert(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "La souris doit piloter la caméra sans clic droit")
	var inside_distance: float = _hub.camera.position.distance_to(_hub._camera_focus)
	var yaw_before: float = _hub._yaw
	var camera_before: Vector3 = _hub.camera.position
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(100, 25)
	motion.screen_relative = motion.relative
	Input.parse_input_event(motion)
	await get_tree().create_timer(0.35).timeout
	var mouse_ok: bool = absf(angle_difference(yaw_before, _hub._yaw)) > 0.1 \
			and _hub.camera.position.distance_to(camera_before) > 0.5
	print("TAVERN mouse_orbit=%s" % mouse_ok)
	assert(mouse_ok, "La caméra doit tourner avec la souris seule")
	_hub._yaw = 0.0
	_hub._pitch = deg_to_rad(TavernHub.PITCH)
	await get_tree().create_timer(0.5).timeout
	var start: Vector3 = _hub.hero.position
	Input.action_press("move_forward")
	await get_tree().create_timer(1.2).timeout
	Input.action_release("move_forward")
	print("TAVERN walk %s -> %s" % [start, _hub.hero.position])
	# Sortir dans la cour par la porte (mur sud en z = 0), puis rejoindre le forgeron.
	_hub.hero.position = Vector3(0, 0, -2.0)
	Input.action_press("move_back")
	await get_tree().create_timer(1.2).timeout
	Input.action_release("move_back")
	print("TAVERN courtyard z=%.2f ok=%s" % [_hub.hero.position.z, _hub.hero.position.z > 2.0])
	Input.action_press("move_back")
	await get_tree().create_timer(1.6).timeout
	Input.action_release("move_back")
	await get_tree().create_timer(0.2).timeout
	print("TAVERN portal z=%.2f prompt '%s'" % [_hub.hero.position.z, _tavern_prompt.text])
	await get_tree().create_timer(1.0).timeout
	var outside_distance: float = _hub.camera.position.distance_to(_hub._camera_focus)
	print("TAVERN camera_distance inside=%.2f outside=%.2f" % [inside_distance, outside_distance])
	assert(outside_distance > inside_distance + 5.0, "La caméra doit reculer automatiquement dans la cour")
	_save_screenshot("tavern_exterieur.png")
	print("TAVERN fps=%d draw_calls=%d" % [Engine.get_frames_per_second(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	_hub.hero.position = Vector3(-4.6, 0, 6.6)
	await get_tree().create_timer(0.6).timeout
	print("TAVERN prompt '%s'" % _tavern_prompt.text)
	_save_screenshot("tavern_forgeron.png")
	var e := InputEventKey.new()
	e.physical_keycode = KEY_E
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().create_timer(0.6).timeout
	print("TAVERN forge_open=%s" % _forge_view.visible)
	assert(_forge_view.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
			"La forge doit libérer le curseur")
	_save_screenshot("tavern_forge.png")
	# Carte au survol d'une recette mythique.
	var grid := _forge_content.get_child(1) as GridContainer
	if grid and grid.get_child_count() > 0:
		var tile := grid.get_child(0) as Control
		get_viewport().warp_mouse(tile.get_global_rect().get_center())
		tile.mouse_entered.emit()
		await get_tree().create_timer(0.3).timeout
		print("TAVERN hover_card=%s" % HoverCard.current.visible)
		_save_screenshot("tavern_forge_carte.png")
		tile.mouse_exited.emit()
	_show(_relic_view)
	await get_tree().create_timer(0.4).timeout
	_save_screenshot("tavern_reliquaire_ecran.png")
	_show(_contracts_view)
	await get_tree().create_timer(0.4).timeout
	_save_screenshot("tavern_contrats.png")
	_show(_tavern_view)
	assert(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Fermer un écran doit rendre la souris à la caméra")
	_hub.hero.position = Vector3(6.8, 0, 4.6)
	await get_tree().create_timer(0.6).timeout
	print("TAVERN prompt '%s'" % _tavern_prompt.text)
	_save_screenshot("tavern_reliquaire.png")
	# Le pupitre ouvre le livre, puis Échap rend les commandes et la caméra au héros.
	_hub.hero.position = Vector3(6.3, 0, -7.2)
	await get_tree().create_timer(0.6).timeout
	Input.parse_input_event(e)
	await get_tree().create_timer(0.4).timeout
	assert(_guide_view.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
			"Le pupitre doit ouvrir le livre et libérer le curseur")
	_save_screenshot("tavern_guide.png")
	var close_book := InputEventKey.new()
	close_book.keycode = KEY_ESCAPE
	close_book.physical_keycode = KEY_ESCAPE
	close_book.pressed = true
	Input.parse_input_event(close_book)
	await get_tree().create_timer(0.3).timeout
	assert(_tavern_view.visible and not _guide_view.visible and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED,
			"Échap doit fermer le livre sans quitter la Taverne")
	print("TAVERN guide closed_to_tavern=true")
	# Un mur ne se traverse pas : pousser vers le nord depuis le comptoir.
	_hub.hero.position = Vector3(-6.0, 0, -9.0)
	Input.action_press("move_forward")
	await get_tree().create_timer(1.5).timeout
	Input.action_release("move_forward")
	print("TAVERN wall_stop z=%.2f (mur nord en -12)" % _hub.hero.position.z)
	assert(_hub._camera_dist < inside_distance + 0.5, "La caméra doit se rapprocher en rentrant")
	_leave_tavern()
	await get_tree().create_timer(0.4).timeout
	print("TAVERN left main=%s" % _main_view.visible)
	assert(_main_view.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,
			"Le menu doit garder un curseur libre")
	get_tree().quit()


func _save_screenshot(file_name: String) -> void:
	var path := ProjectSettings.globalize_path("user://" + file_name)
	get_viewport().get_texture().get_image().save_png(path)
	print("SMOKE screenshot=", path)


# ---------- grimoire des bénédictions ----------

## Livre général du jeu : distinct du grimoire qui détaille les bénédictions.
func _build_guide_view() -> Control:
	var guide := preload("res://scripts/game_guide.gd").new()
	_ui.add_child(guide)
	guide.setup()
	# Terminer l'événement de fermeture avant de recapturer la souris.
	guide.closed.connect(func(): _show.call_deferred(_main_view))
	return guide


func _build_codex_view() -> Control:
	var codex := preload("res://scripts/upgrade_codex.gd").new()
	_ui.add_child(codex)
	codex.setup({}, "", false)
	codex.closed.connect(func(): _show(_main_view))
	return codex


## Carte de choix (variante de compétence, équipement) : titre, info à droite, texte.
func _choice_card(title: String, info: String, desc: String, locked: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(head)
	var name_label := UI.label(title, 16, UI.LOCKED if locked else UI.GOLD)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(name_label)
	var mark := UI.label("", 13, UI.SOUL)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(mark)
	var info_label := UI.label("   " + info, 13, UI.BONE_DIM)
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(info_label)
	var text := _wrapped(desc, 14, UI.LOCKED if locked else UI.BONE)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(text)
	card.set_meta("mark", mark)
	return card


## Met en avant la carte choisie (bord doré, « choisie »), estompe les autres.
func _style_choice(card: PanelContainer, chosen: bool, locked: bool) -> void:
	var border: Color = UI.GOLD if chosen else (Color(0.2, 0.19, 0.18) if locked else Color(0.35, 0.28, 0.2))
	var style := UI.box_style(Color(0.1, 0.085, 0.06, 0.97) if chosen else Color(0.06, 0.055, 0.05, 0.92), border)
	style.set_border_width_all(2 if chosen else 1)
	card.add_theme_stylebox_override("panel", style)
	card.modulate = Color.WHITE if chosen else Color(1, 1, 1, 0.72)
	(card.get_meta("mark") as Label).text = "✓ choisie" if chosen else ""


func _pick_on_click(card: Control, callback: Callable) -> void:
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			callback.call())


# ---------- multijoueur ----------

var _mp_connect_box: VBoxContainer
var _mp_lobby_box: VBoxContainer
var _mp_players: VBoxContainer
var _mp_info: Label
var _mp_status: Label
var _mp_start: Button
var _mp_braises_label: Label
var _mp_braises_button: Button
var _mp_address: LineEdit
var _mp_port: LineEdit


## Écran multijoueur : pseudo, héberger ou rejoindre, puis salon (joueurs, classes,
## adresse à partager, lancement par l'hôte).
func _build_mp_view() -> Control:
	var root := _full_rect()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UI.panel_style(0.9))
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	panel.offset_left = 36
	panel.offset_right = 616
	panel.offset_top = 36
	panel.offset_bottom = -36
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)

	box.add_child(UI.label("MULTIJOUEUR", 28, UI.GOLD))
	box.add_child(_wrapped("Coopération de 2 à %d joueurs. Un joueur héberge la partie, ses amis la rejoignent avec son adresse. Chacun garde sa classe, ses âmes et ses bénédictions ; un allié à terre se relève si on reste près de lui." % Net.MAX_PLAYERS, 14, UI.BONE_DIM))

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	box.add_child(name_row)
	var name_label := UI.label("Pseudo", 16, UI.BONE)
	name_label.custom_minimum_size = Vector2(90, 0)
	name_row.add_child(name_label)
	var name_edit := _line_edit(str(GameData.data.get("player_name", "")), "Ton nom en jeu")
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_changed.connect(func(t: String) -> void:
		GameData.data["player_name"] = t.strip_edges()
		GameData.save_data())
	name_edit.text_submitted.connect(func(_t: String) -> void:
		if Net.active:
			Net.set_class(GameData.selected_class))
	name_row.add_child(name_edit)

	# Connexion : héberger ou rejoindre.
	_mp_connect_box = VBoxContainer.new()
	_mp_connect_box.add_theme_constant_override("separation", 8)
	box.add_child(_mp_connect_box)
	_mp_connect_box.add_child(_section("Héberger"))
	_mp_connect_box.add_child(_wrapped("Tes amis te rejoindront avec ton adresse. Le port est ouvert automatiquement si ta box le permet (UPnP).", 13, UI.BONE_DIM))
	var host_row := HBoxContainer.new()
	host_row.add_theme_constant_override("separation", 8)
	_mp_connect_box.add_child(host_row)
	_mp_port = _line_edit(str(GameData.data.get("mp_port", Net.DEFAULT_PORT)), "Port")
	_mp_port.custom_minimum_size = Vector2(110, 44)
	host_row.add_child(_mp_port)
	var host_btn := UI.button("Héberger une partie", Vector2(0, 44))
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_mp_host)
	host_row.add_child(host_btn)

	_mp_connect_box.add_child(_section("Rejoindre"))
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_mp_connect_box.add_child(join_row)
	_mp_address = _line_edit(str(GameData.data.get("mp_address", "")), "Adresse de l'hôte (ex. 26.12.34.56)")
	_mp_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mp_address.text_submitted.connect(func(_t: String) -> void: _mp_join())
	join_row.add_child(_mp_address)
	var join_btn := UI.button("Rejoindre", Vector2(150, 44))
	join_btn.pressed.connect(_mp_join)
	join_row.add_child(join_btn)

	# Salon.
	_mp_lobby_box = VBoxContainer.new()
	_mp_lobby_box.add_theme_constant_override("separation", 8)
	box.add_child(_mp_lobby_box)
	_mp_lobby_box.add_child(_section("Salon"))
	_mp_players = VBoxContainer.new()
	_mp_players.add_theme_constant_override("separation", 4)
	_mp_lobby_box.add_child(_mp_players)
	var braises_row := HBoxContainer.new()
	braises_row.add_theme_constant_override("separation", 10)
	_mp_lobby_box.add_child(braises_row)
	_mp_braises_label = _wrapped("", 13, UI.BONE_DIM)
	_mp_braises_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	braises_row.add_child(_mp_braises_label)
	_mp_braises_button = UI.button("Braises…", Vector2(0, 36))
	_mp_braises_button.visible = false
	_mp_braises_button.pressed.connect(func(): _show(_braises_view))
	braises_row.add_child(_mp_braises_button)
	_mp_info = _wrapped("", 13, UI.BONE_DIM)
	_mp_lobby_box.add_child(_mp_info)
	var copy := UI.button("Copier mon adresse", Vector2(0, 40))
	copy.name = "Copy"
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_mp_share_address())
		if Net.public_ip == "":
			_mp_set_status("Adresse locale copiée : %s — elle ne marche que sur le même réseau ou via un VPN (Radmin)." % _mp_share_address(), UI.BLOOD)
		else:
			_mp_set_status("Adresse copiée : %s" % _mp_share_address(), UI.GOLD))
	_mp_lobby_box.add_child(copy)
	var class_btn := UI.button("Changer de classe", Vector2(0, 44))
	class_btn.pressed.connect(func(): _show(_class_view))
	_mp_lobby_box.add_child(class_btn)
	_mp_start = UI.button("Lancer la partie", Vector2(0, 50))
	_mp_start.pressed.connect(func() -> void: Net.start_game())
	_mp_lobby_box.add_child(_mp_start)
	var leave := UI.button("Quitter le salon", Vector2(0, 44))
	leave.pressed.connect(func() -> void:
		Net.leave()
		_mp_set_status("Salon quitté.", UI.BONE_DIM))
	_mp_lobby_box.add_child(leave)

	_mp_status = _wrapped("", 14, UI.BONE_DIM)
	box.add_child(_mp_status)
	var back := UI.button("Retour", Vector2(0, 44))
	back.pressed.connect(func(): _show(_main_view))
	box.add_child(back)

	Net.lobby_changed.connect(_refresh_mp)
	Net.status_changed.connect(func(t: String) -> void: _mp_set_status(t, UI.BONE_DIM))
	Net.disconnected.connect(func(reason: String) -> void: _mp_set_status(reason, UI.BLOOD))
	if Net.last_error != "":
		_mp_set_status(Net.last_error, UI.BLOOD)
		Net.last_error = ""
	_refresh_mp()
	return root


func _line_edit(text: String, placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.custom_minimum_size = Vector2(0, 44)
	e.add_theme_font_size_override("font_size", 16)
	e.add_theme_color_override("font_color", UI.BONE)
	e.add_theme_color_override("font_placeholder_color", Color(UI.BONE_DIM, 0.6))
	e.add_theme_color_override("caret_color", UI.GOLD)
	var normal := UI.box_style(Color(0.07, 0.06, 0.05, 0.95), Color(0.3, 0.24, 0.16))
	normal.content_margin_left = 12
	normal.content_margin_right = 12
	var focus := UI.box_style(Color(0.07, 0.06, 0.05, 0.95), UI.GOLD)
	focus.content_margin_left = 12
	focus.content_margin_right = 12
	e.add_theme_stylebox_override("normal", normal)
	e.add_theme_stylebox_override("focus", focus)
	return e


func _mp_port_value() -> int:
	var p := _mp_port.text.strip_edges().to_int()
	return p if p > 1024 and p < 65536 else Net.DEFAULT_PORT


func _mp_host() -> void:
	var p := _mp_port_value()
	GameData.data["mp_port"] = p
	GameData.save_data()
	var err := Net.host(p)
	if err != OK:
		_mp_set_status("Impossible d'héberger sur le port %d (déjà utilisé ?)." % p, UI.BLOOD)
	else:
		_mp_set_status("Salon ouvert. Partage ton adresse à tes amis, puis lance la partie.", UI.GOLD)


func _mp_join() -> void:
	var address := _mp_address.text.strip_edges()
	if address == "":
		_mp_set_status("Entre l'adresse de l'hôte.", UI.BLOOD)
		return
	var p := _mp_port_value()
	# « adresse:port » accepté aussi.
	if address.count(":") == 1:
		p = address.get_slice(":", 1).to_int()
		address = address.get_slice(":", 0)
	GameData.data["mp_address"] = _mp_address.text.strip_edges()
	GameData.save_data()
	if Net.join(address, p) != OK:
		_mp_set_status("Adresse invalide.", UI.BLOOD)


## Adresse à donner aux amis : publique si l'UPnP l'a trouvée, sinon la première locale.
func _mp_share_address() -> String:
	var ip := Net.public_ip
	if ip == "":
		var locals := Net.local_addresses()
		ip = locals[0] if not locals.is_empty() else "127.0.0.1"
	return ip if Net.port == Net.DEFAULT_PORT else "%s:%d" % [ip, Net.port]


func _mp_set_status(text: String, color: Color) -> void:
	_mp_status.text = text
	_mp_status.add_theme_color_override("font_color", color)


func _refresh_mp() -> void:
	if _mp_connect_box == null:
		return
	_mp_connect_box.visible = not Net.active
	_mp_lobby_box.visible = Net.active
	for child in _mp_players.get_children():
		child.queue_free()
	if not Net.active:
		return
	var ids := Net.players.keys()
	ids.sort()
	if ids.is_empty():
		_mp_players.add_child(UI.label("Connexion en cours…", 15, UI.BONE_DIM))
	for id in ids:
		var p: Dictionary = Net.players[id]
		var c := GameData.get_class_data(p.get("class", "knight"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var swatch := ColorRect.new()
		swatch.color = c.ember
		swatch.custom_minimum_size = Vector2(6, 28)
		row.add_child(swatch)
		var who: String = p.get("name", "Joueur")
		if id == 1:
			who += "  (hôte)"
		if id == Net.my_id():
			who += "  · toi"
		var name_label := UI.label(who, 17, UI.GOLD if id == Net.my_id() else UI.BONE)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		row.add_child(UI.label(c.name, 15, c.ember.lerp(UI.BONE, 0.4)))
		_mp_players.add_child(row)
	_mp_start.visible = Net.is_host
	var copy: Button = _mp_lobby_box.get_node("Copy")
	copy.visible = Net.is_host
	# Tant que la box n'a pas répondu, on n'a que l'adresse locale (inutile hors de
	# la maison) : le bouton attend l'adresse Internet.
	copy.disabled = Net.upnp_pending
	copy.text = "Recherche de ton adresse Internet…" if Net.upnp_pending else "Copier mon adresse"
	if Net.is_host:
		_mp_braises_button.visible = true
		_mp_braises_label.text = "Braises : %s" % _braises_summary_short()
	else:
		_mp_braises_button.visible = false
		_mp_braises_label.text = "L'hôte choisit les Braises"
	if Net.group_corruption() > 0:
		_mp_braises_label.text += " · Corruption %d" % Net.group_corruption()
	if Net.is_host:
		var lines := ["Joueurs : %d / %d" % [ids.size(), Net.MAX_PLAYERS], ""]
		if Net.public_ip != "":
			lines.append("Adresse Internet : %s   (port %d)" % [Net.public_ip, Net.port])
		lines.append("Adresses locales / VPN : %s" % ", ".join(Net.local_addresses()))
		lines.append(Net.upnp_status)
		lines.append("Sans UPnP : ouvre le port %d en UDP sur ta box, ou utilisez tous un VPN de jeu gratuit (Radmin VPN, ZeroTier, Tailscale) et donne l'adresse VPN (Radmin : 26.x.x.x)." % Net.port)
		_mp_info.text = "\n".join(lines)
	else:
		_mp_info.text = "En attente du lancement par l'hôte…" if not ids.is_empty() else ""


## Test multijoueur (voir README) : une fenêtre héberge, l'autre rejoint
## 127.0.0.1, et l'hôte lance la partie dès que l'invité est là.
func _mp_test_lobby(as_host: bool) -> void:
	Net.set_meta("test_saved_name", GameData.data.get("player_name", ""))
	GameData.data["player_name"] = "Hote" if as_host else "Invite"
	GameData.selected_class = "knight" if as_host else "pyro"
	if as_host:
		Net.host(_test_port())
		for i in 200:
			await get_tree().create_timer(0.1).timeout
			if Net.players.size() >= 2:
				break
		print("MP lobby players=%d" % Net.players.size())
		await get_tree().create_timer(0.5).timeout
		Net.start_game()
	else:
		await get_tree().create_timer(1.0).timeout
		Net.join("127.0.0.1", _test_port())
		for i in 100:
			await get_tree().create_timer(0.1).timeout
			if Net.players.size() >= 2:
				break
		print("MP joined players=%d class=%s" % [Net.players.size(), Net.players.get(Net.my_id(), {}).get("class", "?")])


## Port des tests multijoueur : --test-port=<n> (choisi par tools/lancer_test.ps1 pour
## que deux tests lancés en même temps ne se rejoignent pas), sinon DEFAULT_PORT + 7.
func _test_port() -> int:
	var v := int(preload("res://scripts/bench.gd").arg_value("test-port", "0"))
	return v if v > 0 else Net.DEFAULT_PORT + 7


## Banc d'essai multijoueur (voir bench.gd) : l'hôte attend `players - 1` invités sur
## 127.0.0.1, puis lance la partie. `players` = 0 : on rejoint. Le pseudo n'est pas
## enregistré. Classe : --class=<id> (sinon une classe différente par joueur).
func _mp_bench_lobby(players: int) -> void:
	var as_host := players > 0
	GameData.data["player_name"] = "Hote" if as_host else "Invite%d" % (OS.get_process_id() % 100)
	var ranged := ["pyro", "ranger", "warden", "wraith", "necro"]
	GameData.selected_class = preload("res://scripts/bench.gd").arg_value("class", ranged[OS.get_process_id() % ranged.size()])
	if as_host:
		Net.host(_test_port())
		for i in 600:
			await get_tree().create_timer(0.1).timeout
			if Net.players.size() >= players:
				break
		print("BENCH lobby players=%d" % Net.players.size())
		await get_tree().create_timer(0.5).timeout
		Net.start_game()
	else:
		await get_tree().create_timer(1.0).timeout
		Net.join("127.0.0.1", _test_port())
